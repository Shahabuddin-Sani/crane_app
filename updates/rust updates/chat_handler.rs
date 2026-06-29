// native/hub/src/inference/chat_handler.rs
//
// LLM chat pipeline — Qwen3 (or any causal-LM with the same layout) via candle.
//
// Model directory layout expected on disk:
//   <model_path>/
//     config.json          — Qwen3 config (vocab_size, hidden_size, …)
//     tokenizer.json       — HuggingFace fast tokenizer
//     *.safetensors        — one or more shards
//
// Build with `--features cuda` or `--features metal` for GPU.

use std::path::PathBuf;
use std::time::Instant;

use anyhow::{bail, Context, Result};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::generation::{LogitsProcessor, Sampling};
use candle_transformers::models::qwen3::{Config as Qwen3Config, ModelForCausalLM};
use tokenizers::Tokenizer;
use tracing::{error, info};

use crate::messages::{ChatChunk, ChatRequest, EngineStatus};

// ─── Public entry-point ──────────────────────────────────────────────────────

pub async fn handle(req: ChatRequest, status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req, &status_tx).await {
        error!("chat_handler error: {e:#}");
        let _ = status_tx.send(EngineStatus {
            device: detect_device(),
            vram_used_gb: 0.0,
            vram_total_gb: 0.0,
            tokens_per_sec: 0.0,
            time_to_first_token_ms: 0,
            context_tokens: 0,
            error_message: Some(format!("{e:#}")),
        });
        ChatChunk { delta: String::new(), is_done: true, tokens_per_sec: 0.0 }
            .send_signal_to_dart();
    }
}

// ─── Core generation logic ────────────────────────────────────────────────────

async fn run(
    req: ChatRequest,
    status_tx: &tokio::sync::watch::Sender<EngineStatus>,
) -> Result<()> {
    info!("chat: model={} prompt_len={}", req.model_path, req.prompt.len());

    // All heavy work happens on the blocking thread pool so we don't block Tokio.
    let result = tokio::task::spawn_blocking(move || {
        generate(&req.model_path, &req, status_tx.clone())
    })
    .await??;

    info!("chat: generation complete ({} tokens)", result);
    Ok(())
}

fn generate(
    model_path: &str,
    req: &ChatRequest,
    status_tx: tokio::sync::watch::Sender<EngineStatus>,
) -> Result<u32> {
    let dir = PathBuf::from(model_path);
    let device = best_device()?;

    // ── Load tokenizer ────────────────────────────────────────────────────────
    let tok_path = dir.join("tokenizer.json");
    let tokenizer = Tokenizer::from_file(&tok_path)
        .map_err(|e| anyhow::anyhow!("tokenizer load failed: {e}"))?;

    // ── Load config ───────────────────────────────────────────────────────────
    let cfg_path = dir.join("config.json");
    let config: Qwen3Config = serde_json::from_reader(
        std::fs::File::open(&cfg_path).with_context(|| format!("open {cfg_path:?}"))?,
    )?;

    // ── Load weights (all *.safetensors shards) ───────────────────────────────
    let safetensor_paths = collect_safetensors(&dir)?;
    let vb = unsafe {
        VarBuilder::from_mmaped_safetensors(&safetensor_paths, DType::BF16, &device)?
    };
    let mut model = ModelForCausalLM::new(&config, vb)?;

    // ── Encode the prompt ─────────────────────────────────────────────────────
    let full_prompt = build_prompt(req);
    let encoding = tokenizer
        .encode(full_prompt.as_str(), true)
        .map_err(|e| anyhow::anyhow!("encode failed: {e}"))?;
    let prompt_ids: Vec<u32> = encoding.get_ids().to_vec();
    let prompt_len = prompt_ids.len();

    let input = Tensor::new(prompt_ids.as_slice(), &device)?.unsqueeze(0)?;

    // Prefill
    let mut logits = model.forward(&input, 0)?;

    // ── Token streaming loop ──────────────────────────────────────────────────
    let mut logits_proc = LogitsProcessor::from_sampling(
        /* seed */ 42,
        Sampling::TopKThenTopP {
            k: 50,
            p: 0.9,
            temperature: req.temperature as f64,
        },
    );

    // Find EOS token id
    let eos_id = tokenizer
        .token_to_id("<|im_end|>")
        .or_else(|| tokenizer.token_to_id("</s>"))
        .unwrap_or(config.vocab_size as u32 - 1);

    let wall = Instant::now();
    let mut tokens_generated: u32 = 0;
    let mut time_to_first: Option<u32> = None;
    let max_new = req.max_new_tokens as usize;

    loop {
        if tokens_generated as usize >= max_new {
            break;
        }

        // Sample next token
        let next_token = {
            let logits_1d = logits.squeeze(0)?.squeeze(0)?;
            logits_proc.sample(&logits_1d)?
        };

        if next_token == eos_id {
            break;
        }

        // Decode to text
        let delta = tokenizer
            .decode(&[next_token], true)
            .map_err(|e| anyhow::anyhow!("decode failed: {e}"))?;

        tokens_generated += 1;
        if time_to_first.is_none() {
            time_to_first = Some(wall.elapsed().as_millis() as u32);
        }

        let elapsed = wall.elapsed().as_secs_f32().max(1e-6);
        let tps = tokens_generated as f32 / elapsed;

        ChatChunk { delta, is_done: false, tokens_per_sec: tps }.send_signal_to_dart();

        let _ = status_tx.send(EngineStatus {
            device: detect_device(),
            vram_used_gb: 0.0, // candle doesn't expose this via a stable API yet
            vram_total_gb: 0.0,
            tokens_per_sec: tps,
            time_to_first_token_ms: time_to_first.unwrap_or(0),
            context_tokens: prompt_len as u32 + tokens_generated,
            error_message: None,
        });

        // Feed next token
        let next_input = Tensor::new(&[next_token], &device)?.unsqueeze(0)?;
        logits = model.forward(&next_input, prompt_len + tokens_generated as usize - 1)?;
    }

    let elapsed = wall.elapsed().as_secs_f32().max(1e-6);
    ChatChunk {
        delta: String::new(),
        is_done: true,
        tokens_per_sec: tokens_generated as f32 / elapsed,
    }
    .send_signal_to_dart();

    info!(
        "chat: {} tokens in {:.2}s ({:.1} tok/s)",
        tokens_generated, elapsed, tokens_generated as f32 / elapsed
    );
    Ok(tokens_generated)
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

fn build_prompt(req: &ChatRequest) -> String {
    let mut out = String::new();
    // System prompt
    out.push_str("<|im_start|>system\nYou are a helpful assistant.<|im_end|>\n");
    for turn in &req.history {
        out.push_str(&format!(
            "<|im_start|>{}\n{}<|im_end|>\n",
            turn.role, turn.content
        ));
    }
    out.push_str(&format!(
        "<|im_start|>user\n{}<|im_end|>\n<|im_start|>assistant\n",
        req.prompt
    ));
    out
}

fn collect_safetensors(dir: &PathBuf) -> Result<Vec<PathBuf>> {
    let mut paths: Vec<PathBuf> = std::fs::read_dir(dir)?
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| p.extension().map_or(false, |e| e == "safetensors"))
        .collect();
    if paths.is_empty() {
        bail!("No .safetensors files found in {dir:?}");
    }
    paths.sort();
    Ok(paths)
}

fn best_device() -> Result<Device> {
    #[cfg(feature = "cuda")]
    return Ok(Device::cuda_if_available(0)?);
    #[cfg(feature = "metal")]
    return Ok(Device::new_metal(0)?);
    #[allow(unreachable_code)]
    Ok(Device::Cpu)
}

pub fn detect_device() -> String {
    #[cfg(feature = "cuda")]
    return "CUDA".to_string();
    #[cfg(feature = "metal")]
    return "Metal".to_string();
    #[allow(unreachable_code)]
    "CPU".to_string()
}
