// native/hub/src/inference/vlm_handler.rs
//
// Vision-language model pipeline.
// Crane supports Qwen3-VL out of the box once crane-core is wired in.

use std::time::Instant;
use anyhow::Result;
use tracing::{error, info};

use crate::messages::{VlmChunk, VlmRequest, EngineStatus};

pub async fn handle(req: VlmRequest, status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req, &status_tx).await {
        error!("vlm_handler error: {e}");
        VlmChunk { delta: String::new(), is_done: true }.send_signal_to_dart();
    }
}

async fn run(
    req: VlmRequest,
    _status_tx: &tokio::sync::watch::Sender<EngineStatus>,
) -> Result<()> {
    info!("vlm: model={} image={}", req.model_path, req.image_path);

    // ── When crane-core is available ───────────────────────────────────────
    // use crane_core::QwenVL;
    //
    // let model = QwenVL::load(&req.model_path, crane_core::DeviceConfig::auto()).await?;
    // let image  = crane_core::Image::load(&req.image_path)?;
    //
    // let mut stream = model
    //     .generate_stream(&image, &req.prompt, Default::default())
    //     .await?;
    //
    // while let Some(token) = stream.next().await? {
    //     VlmChunk { delta: token.text, is_done: false }.send_signal_to_dart();
    // }
    // ── end crane-core block ───────────────────────────────────────────────

    // STUB
    let stub = format!(
        "Image analysis stub — path: `{}`\n\nPrompt: \"{}\"\n\n\
         Replace this stub with real Qwen3-VL calls via crane-core.",
        req.image_path, req.prompt
    );

    for word in stub.split_whitespace() {
        tokio::time::sleep(tokio::time::Duration::from_millis(50)).await;
        VlmChunk { delta: format!("{word} "), is_done: false }.send_signal_to_dart();
    }

    VlmChunk { delta: String::new(), is_done: true }.send_signal_to_dart();
    Ok(())
}
