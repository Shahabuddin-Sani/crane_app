// native/hub/src/inference/chat_handler.rs
//
// LLM chat pipeline.
//
// The commented sections show exactly where Crane's API slots in.
// Replace the stub loop with real Crane calls once crane-core is on crates.io
// or you have a local path dependency.

use std::time::Instant;
use anyhow::Result;
use tracing::{error, info};

use crate::messages::{ChatChunk, ChatRequest, EngineStatus};

/// Entry-point called from lib.rs — runs for the lifetime of one chat request.
pub async fn handle(req: ChatRequest, status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req, &status_tx).await {
        error!("chat_handler error: {e}");
        // Send an error status back to Flutter
        let _ = status_tx.send(EngineStatus {
            device: detect_device(),
            vram_used_gb: 0.0,
            vram_total_gb: 0.0,
            tokens_per_sec: 0.0,
            time_to_first_token_ms: 0,
            context_tokens: 0,
            error_message: Some(format!("{e}")),
        });
        // Send a terminal chunk so Flutter stops the streaming indicator
        ChatChunk {
            delta: String::new(),
            is_done: true,
            tokens_per_sec: 0.0,
        }
        .send_signal_to_dart();
    }
}

async fn run(
    req: ChatRequest,
    status_tx: &tokio::sync::watch::Sender<EngineStatus>,
) -> Result<()> {
    info!("chat: model={} prompt_len={}", req.model_path, req.prompt.len());

    // ── 1. Load model ──────────────────────────────────────────────────────
    // When crane-core is available:
    //
    // let model = crane_core::QwenChat::load(
    //     &req.model_path,
    //     crane_core::DeviceConfig::auto(),   // picks CUDA / Metal / CPU
    // )
    // .await?;

    let start = Instant::now();

    // ── 2. Build the prompt from history ───────────────────────────────────
    let _full_prompt = build_prompt(&req);

    // ── 3. Stream tokens ───────────────────────────────────────────────────
    // When crane-core is available:
    //
    // let mut token_stream = model
    //     .generate_stream(
    //         &full_prompt,
    //         crane_core::GenerationConfig {
    //             temperature: req.temperature,
    //             max_new_tokens: req.max_new_tokens,
    //             ..Default::default()
    //         },
    //     )
    //     .await?;
    //
    // let mut tokens_generated: u32 = 0;
    // let mut time_to_first: Option<u32> = None;
    //
    // while let Some(token) = token_stream.next().await? {
    //     if time_to_first.is_none() {
    //         time_to_first = Some(start.elapsed().as_millis() as u32);
    //     }
    //     tokens_generated += 1;
    //     let elapsed = start.elapsed().as_secs_f32().max(1e-6);
    //     let tps = tokens_generated as f32 / elapsed;
    //
    //     ChatChunk {
    //         delta: token.text,
    //         is_done: false,
    //         tokens_per_sec: tps,
    //     }
    //     .send_signal_to_dart();
    //
    //     let _ = status_tx.send(EngineStatus {
    //         device: detect_device(),
    //         vram_used_gb: model.vram_used_gb(),
    //         vram_total_gb: model.vram_total_gb(),
    //         tokens_per_sec: tps,
    //         time_to_first_token_ms: time_to_first.unwrap_or(0),
    //         context_tokens: tokens_generated,
    //         error_message: None,
    //     });
    // }

    // ── STUB: simulates a short response so the UI is testable ─────────────
    let stub_words = [
        "Hello ", "from ", "Crane — ", "running ", "locally ", "on ", "your ",
        "hardware. ", "Swap ", "this ", "stub ", "for ", "real ", "Crane ", "calls ",
        "once ", "crane-core ", "is ", "wired ", "in.",
    ];
    let mut tokens_generated: u32 = 0;
    let mut time_to_first: Option<u32> = None;

    for word in stub_words {
        tokio::time::sleep(tokio::time::Duration::from_millis(60)).await;

        if time_to_first.is_none() {
            time_to_first = Some(start.elapsed().as_millis() as u32);
        }
        tokens_generated += 1;
        let elapsed = start.elapsed().as_secs_f32().max(1e-6);
        let tps = tokens_generated as f32 / elapsed;

        ChatChunk {
            delta: word.to_string(),
            is_done: false,
            tokens_per_sec: tps,
        }
        .send_signal_to_dart();

        let _ = status_tx.send(EngineStatus {
            device: detect_device(),
            vram_used_gb: 0.0,
            vram_total_gb: 0.0,
            tokens_per_sec: tps,
            time_to_first_token_ms: time_to_first.unwrap_or(0),
            context_tokens: tokens_generated,
            error_message: None,
        });
    }
    // ── end stub ───────────────────────────────────────────────────────────

    let elapsed = start.elapsed().as_secs_f32().max(1e-6);

    ChatChunk {
        delta: String::new(),
        is_done: true,
        tokens_per_sec: tokens_generated as f32 / elapsed,
    }
    .send_signal_to_dart();

    info!(
        "chat: done — {} tokens in {:.2}s ({:.1} tok/s)",
        tokens_generated,
        elapsed,
        tokens_generated as f32 / elapsed
    );

    Ok(())
}

/// Collapse history + current prompt into a single string for the model.
fn build_prompt(req: &ChatRequest) -> String {
    let mut out = String::new();
    for turn in &req.history {
        out.push_str(&format!("<|im_start|>{}\n{}<|im_end|>\n", turn.role, turn.content));
    }
    out.push_str(&format!("<|im_start|>user\n{}<|im_end|>\n<|im_start|>assistant\n", req.prompt));
    out
}

/// Detect the compute device available at runtime.
pub fn detect_device() -> String {
    // In production this reads from Candle's Device::cuda_if_available() etc.
    // For the stub, we just report CPU.
    #[cfg(feature = "cuda")]
    return "CUDA".to_string();
    #[cfg(feature = "metal")]
    return "Metal".to_string();
    #[allow(unreachable_code)]
    "CPU".to_string()
}
