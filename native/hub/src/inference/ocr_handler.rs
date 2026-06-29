// native/hub/src/inference/ocr_handler.rs
//
// OCR pipeline — PaddleOCR-VL via Crane.
// Returns a single OcrResult (not streamed).

use std::time::Instant;
use anyhow::Result;
use tracing::{error, info};

use crate::messages::{OcrRequest, OcrResult, EngineStatus};

pub async fn handle(req: OcrRequest, _status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req).await {
        error!("ocr_handler error: {e}");
        OcrResult { text: format!("Error: {e}"), confidence: 0.0 }.send_signal_to_dart();
    }
}

async fn run(req: OcrRequest) -> Result<()> {
    info!("ocr: model={} image={}", req.model_path, req.image_path);

    let start = Instant::now();

    // ── When crane-core is available ───────────────────────────────────────
    // use crane_core::PaddleOcr;
    //
    // let model = PaddleOcr::load(&req.model_path, crane_core::DeviceConfig::auto()).await?;
    // let result = model.extract(&req.image_path).await?;
    //
    // OcrResult {
    //     text: result.text,
    //     confidence: result.confidence,
    // }.send_signal_to_dart();
    // ── end crane-core block ───────────────────────────────────────────────

    // STUB: echo back the file path as extracted "text"
    tokio::time::sleep(tokio::time::Duration::from_millis(300)).await;

    OcrResult {
        text: format!(
            "[OCR stub]\nImage: {}\n\nReplace this stub with real PaddleOCR calls via crane-core.\n\
             Elapsed: {:.0}ms",
            req.image_path,
            start.elapsed().as_millis()
        ),
        confidence: 0.92,
    }
    .send_signal_to_dart();

    Ok(())
}
