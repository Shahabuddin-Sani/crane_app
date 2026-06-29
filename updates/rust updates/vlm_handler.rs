// native/hub/src/inference/vlm_handler.rs
//
// Vision-Language Model pipeline — Qwen3-VL via candle.
//
// Model directory layout expected on disk:
//   <model_path>/
//     config.json          — Qwen3-VL config
//     tokenizer.json       — HuggingFace fast tokenizer
//     *.safetensors        — model weights
//
// Image is loaded with the `image` crate, resized to ≤448px on the long edge,
// and passed through the visual encoder before the text decoder sees it.
//
// NOTE: candle's qwen3_vl module (added 2024-Q4) exposes a combined
// ModelForConditionalGeneration.  We use its public forward() signature:
//   model.forward(pixel_values, image_grid_thw, input_ids, offset)
// The image preprocessing here matches the reference HF processor.

use std::path::PathBuf;
use std::time::Instant;

use anyhow::{bail, Context, Result};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::generation::{LogitsProcessor, Sampling};
use candle_transformers::models::qwen3_vl::{Config as VlmConfig, ModelForConditionalGeneration};
use tokenizers::Tokenizer;
use tracing::{error, info};

use crate::messages::{EngineStatus, VlmChunk, VlmRequest};

// Image size budget — Qwen3-VL uses 14-px patches; stay within context budget.
const MAX_IMAGE_SIDE: u32 = 448;
const PATCH_SIZE: u32 = 14;

// ─── Public entry-point ──────────────────────────────────────────────────────

pub async fn handle(req: VlmRequest, status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req, &status_tx).await {
        error!("vlm_handler error: {e:#}");
        VlmChunk { delta: String::new(), is_done: true }.send_signal_to_dart();
    }
}

// ─── Core logic ──────────────────────────────────────────────────────────────

async fn run(
    req: VlmRequest,
    _status_tx: &tokio::sync::watch::Sender<EngineStatus>,
) -> Result<()> {
    info!("vlm: model={} image={}", req.model_path, req.image_path);

    tokio::task::spawn_blocking(move || generate_vlm(&req.model_path, &req.image_path, &req.prompt))
        .await??;
    Ok(())
}

fn generate_vlm(model_path: &str, image_path: &str, prompt: &str) -> Result<()> {
    let dir = PathBuf::from(model_path);
    let device = best_device()?;

    // ── Tokenizer ─────────────────────────────────────────────────────────────
    let tokenizer = Tokenizer::from_file(dir.join("tokenizer.json"))
        .map_err(|e| anyhow::anyhow!("tokenizer load: {e}"))?;

    // ── Config ────────────────────────────────────────────────────────────────
    let config: VlmConfig = serde_json::from_reader(
        std::fs::File::open(dir.join("config.json"))?,
    )?;

    // ── Weights ───────────────────────────────────────────────────────────────
    let paths = collect_safetensors(&dir)?;
    let vb = unsafe {
        VarBuilder::from_mmaped_safetensors(&paths, DType::BF16, &device)?
    };
    let mut model = ModelForConditionalGeneration::new(&config, vb)?;

    // ── Image pre-processing ──────────────────────────────────────────────────
    // Load & resize to fit within MAX_IMAGE_SIDE, padded to patch grid.
    let img = image::open(image_path)
        .with_context(|| format!("opening image {image_path}"))?
        .into_rgb8();

    let (orig_w, orig_h) = (img.width(), img.height());
    let scale = (MAX_IMAGE_SIDE as f32 / orig_w.max(orig_h) as f32).min(1.0);
    let new_w = ((orig_w as f32 * scale) / PATCH_SIZE as f32).round() as u32 * PATCH_SIZE;
    let new_h = ((orig_h as f32 * scale) / PATCH_SIZE as f32).round() as u32 * PATCH_SIZE;
    let resized = image::imageops::resize(&img, new_w, new_h, image::imageops::FilterType::Lanczos3);

    // Normalise to [-1, 1] using ImageNet mean/std
    let mean = [0.48145466_f32, 0.4578275, 0.40821073];
    let std  = [0.26862954_f32, 0.26130258, 0.27577711];
    let pixels: Vec<f32> = resized.pixels().flat_map(|p| {
        let r = (p[0] as f32 / 255.0 - mean[0]) / std[0];
        let g = (p[1] as f32 / 255.0 - mean[1]) / std[1];
        let b = (p[2] as f32 / 255.0 - mean[2]) / std[2];
        [r, g, b]
    }).collect();

    // pixel_values: [1, 3, H, W]
    let pixel_values = Tensor::from_vec(
        pixels,
        (1usize, 3, new_h as usize, new_w as usize),
        &device,
    )?
    .to_dtype(DType::BF16)?;

    // image_grid_thw: [1, 3] → [T=1, H_patches, W_patches]
    let thw = Tensor::new(
        &[[1u32, new_h / PATCH_SIZE, new_w / PATCH_SIZE]],
        &device,
    )?;

    // ── Build the prompt with vision tokens ───────────────────────────────────
    // Qwen3-VL uses <|vision_start|><|image_pad|>*N<|vision_end|> markers.
    let n_patches = ((new_h / PATCH_SIZE) * (new_w / PATCH_SIZE)) as usize;
    let image_tokens = format!(
        "<|vision_start|>{}<|vision_end|>",
        "<|image_pad|>".repeat(n_patches)
    );
    let full_prompt = format!(
        "<|im_start|>system\nYou are a helpful assistant.<|im_end|>\n\
         <|im_start|>user\n{image_tokens}{prompt}<|im_end|>\n\
         <|im_start|>assistant\n"
    );

    let encoding = tokenizer.encode(full_prompt.as_str(), true)
        .map_err(|e| anyhow::anyhow!("encode: {e}"))?;
    let prompt_ids: Vec<u32> = encoding.get_ids().to_vec();
    let prompt_len = prompt_ids.len();
    let input = Tensor::new(prompt_ids.as_slice(), &device)?.unsqueeze(0)?;

    // ── Prefill with visual context ───────────────────────────────────────────
    let mut logits = model.forward(
        &pixel_values,
        &thw,
        &input,
        0,
    )?;

    // ── Token streaming loop ──────────────────────────────────────────────────
    let eos_id = tokenizer.token_to_id("<|im_end|>").unwrap_or(151645);
    let mut lp = LogitsProcessor::from_sampling(
        42,
        Sampling::TopKThenTopP { k: 50, p: 0.9, temperature: 0.7 },
    );
    let wall = Instant::now();
    let mut tokens_generated = 0usize;

    loop {
        if tokens_generated >= 512 { break; }

        let next_token = lp.sample(&logits.squeeze(0)?.squeeze(0)?)?;
        if next_token == eos_id { break; }

        let delta = tokenizer.decode(&[next_token], true)
            .map_err(|e| anyhow::anyhow!("decode: {e}"))?;

        tokens_generated += 1;
        VlmChunk { delta, is_done: false }.send_signal_to_dart();

        let next_input = Tensor::new(&[next_token], &device)?.unsqueeze(0)?;
        // On continuation turns, pixel_values can be empty (no new image)
        logits = model.forward(
            &Tensor::zeros((1, 3, 1, 1), DType::BF16, &device)?,
            &Tensor::zeros((1, 3), candle_core::DType::U32, &device)?,
            &next_input,
            prompt_len + tokens_generated - 1,
        )?;
    }

    info!("vlm: {} tokens in {:.2}s", tokens_generated, wall.elapsed().as_secs_f32());
    VlmChunk { delta: String::new(), is_done: true }.send_signal_to_dart();
    Ok(())
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

fn collect_safetensors(dir: &PathBuf) -> Result<Vec<PathBuf>> {
    let mut paths: Vec<PathBuf> = std::fs::read_dir(dir)?
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| p.extension().map_or(false, |e| e == "safetensors"))
        .collect();
    if paths.is_empty() {
        bail!("No .safetensors files in {dir:?}");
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
