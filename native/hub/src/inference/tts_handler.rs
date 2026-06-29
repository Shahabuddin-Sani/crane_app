// native/hub/src/inference/tts_handler.rs
//
// TTS pipeline — Qwen3-TTS 1.7B via Crane.
// Streams 16 kHz mono f32 PCM chunks back to Flutter.

use std::time::Instant;
use anyhow::Result;
use tracing::{error, info};

use crate::messages::{TtsChunk, TtsRequest, EngineStatus};

// Chunk size: 0.25 seconds at 16 kHz
const CHUNK_SAMPLES: usize = 16_000 / 4;

pub async fn handle(req: TtsRequest, status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req, &status_tx).await {
        error!("tts_handler error: {e}");
        TtsChunk { pcm_samples: vec![], is_done: true, latency_ms: 0 }.send_signal_to_dart();
    }
}

async fn run(
    req: TtsRequest,
    _status_tx: &tokio::sync::watch::Sender<EngineStatus>,
) -> Result<()> {
    info!(
        "tts: model={} text_len={} ref={:?}",
        req.model_path,
        req.text.len(),
        req.reference_audio_path
    );

    let wall = Instant::now();

    // ── When crane-core is available ───────────────────────────────────────
    // use crane_core::QwenTts;
    //
    // let model = QwenTts::load(&req.model_path, crane_core::DeviceConfig::auto()).await?;
    //
    // let mut pcm_stream = model
    //     .synthesise_stream(
    //         &req.text,
    //         req.reference_audio_path.as_deref(),
    //     )
    //     .await?;
    //
    // let mut first_chunk = true;
    //
    // while let Some(chunk) = pcm_stream.next().await? {
    //     let latency_ms = if first_chunk {
    //         first_chunk = false;
    //         wall.elapsed().as_millis() as u32
    //     } else { 0 };
    //
    //     TtsChunk { pcm_samples: chunk, is_done: false, latency_ms }.send_signal_to_dart();
    // }
    // ── end crane-core block ───────────────────────────────────────────────

    // STUB: generate a 2-second 440 Hz sine wave so the waveform + player work.
    let sample_rate: f32 = 16_000.0;
    let freq: f32 = 440.0;
    let total_samples = 32_000usize; // 2 seconds
    let amplitude: f32 = 0.35;

    let mut sent = 0usize;
    let mut first = true;

    while sent < total_samples {
        let end = (sent + CHUNK_SAMPLES).min(total_samples);
        let chunk: Vec<f32> = (sent..end)
            .map(|i| amplitude * f32::sin(2.0 * std::f32::consts::PI * freq * i as f32 / sample_rate))
            .collect();

        let latency_ms = if first {
            first = false;
            wall.elapsed().as_millis() as u32
        } else {
            0
        };

        TtsChunk { pcm_samples: chunk, is_done: false, latency_ms }.send_signal_to_dart();
        sent = end;

        // Simulate real-time pacing so the UI receives progressive updates.
        tokio::time::sleep(tokio::time::Duration::from_millis(50)).await;
    }

    TtsChunk { pcm_samples: vec![], is_done: true, latency_ms: 0 }.send_signal_to_dart();
    info!("tts: done in {:.2}s", wall.elapsed().as_secs_f32());
    Ok(())
}
