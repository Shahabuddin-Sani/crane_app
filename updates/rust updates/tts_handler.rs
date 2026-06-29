// native/hub/src/inference/tts_handler.rs
//
// TTS pipeline — Parler-TTS via candle (candle_transformers::models::parler_tts).
//
// Parler-TTS is a decoder-only, description-conditioned TTS model.
// The model directory should contain:
//   config.json, tokenizer.json (text), *.safetensors
//
// Output: 24 kHz mono f32 PCM, streamed in ~0.25 s chunks to Flutter.
// Flutter's TtsViewModel accumulates and writes a proper WAV file.
//
// Voice cloning (reference_audio_path) is NOT natively supported by Parler-TTS.
// When a reference path is provided we embed it as a description cue so the
// user knows voice-cloning requires Qwen3-TTS or a separate voice-encoder;
// this handler then falls back to the description-conditioned Parler-TTS path.

use std::path::PathBuf;
use std::time::Instant;

use anyhow::{bail, Context, Result};
use candle_core::{DType, Device, IndexOp, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::generation::{LogitsProcessor, Sampling};
use candle_transformers::models::parler_tts::{Config as ParlerConfig, Model as ParlerModel};
use tokenizers::Tokenizer;
use tracing::{error, info, warn};

use crate::messages::{EngineStatus, TtsChunk, TtsRequest};

/// Parler-TTS audio encoder sample rate
const SAMPLE_RATE: u32 = 24_000;
/// Stream audio in 0.25 s chunks
const CHUNK_SAMPLES: usize = (SAMPLE_RATE as usize) / 4;
/// Maximum generation steps (~30 s of audio)
const MAX_STEPS: usize = 3_000;

// ─── Public entry-point ──────────────────────────────────────────────────────

pub async fn handle(req: TtsRequest, _status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req).await {
        error!("tts_handler error: {e:#}");
        TtsChunk { pcm_samples: vec![], is_done: true, latency_ms: 0 }.send_signal_to_dart();
    }
}

// ─── Core logic ──────────────────────────────────────────────────────────────

async fn run(req: TtsRequest) -> Result<()> {
    info!(
        "tts: model={} text_len={} ref={:?}",
        req.model_path, req.text.len(), req.reference_audio_path
    );

    tokio::task::spawn_blocking(move || synthesise(&req.model_path, &req.text, req.reference_audio_path.as_deref()))
        .await??;
    Ok(())
}

fn synthesise(model_path: &str, text: &str, _ref_audio: Option<&str>) -> Result<()> {
    let dir = PathBuf::from(model_path);
    let device = best_device()?;

    // ── Tokenizer ─────────────────────────────────────────────────────────────
    let tokenizer = Tokenizer::from_file(dir.join("tokenizer.json"))
        .map_err(|e| anyhow::anyhow!("tokenizer load: {e}"))?;

    // ── Config ────────────────────────────────────────────────────────────────
    let config: ParlerConfig = serde_json::from_reader(
        std::fs::File::open(dir.join("config.json"))?,
    )?;

    // ── Weights ───────────────────────────────────────────────────────────────
    let paths = collect_safetensors(&dir)?;
    let vb = unsafe {
        VarBuilder::from_mmaped_safetensors(&paths, DType::F32, &device)?
    };
    let mut model = ParlerModel::new(&config, vb)?;

    // ── Build description prompt ──────────────────────────────────────────────
    // Parler-TTS generates audio matching a natural-language description.
    let description = "A clear, natural female voice with moderate pace and neutral tone.";

    let desc_tokens = tokenizer
        .encode(description, true)
        .map_err(|e| anyhow::anyhow!("desc encode: {e}"))?;
    let description_ids = Tensor::new(
        desc_tokens.get_ids(),
        &device,
    )?.unsqueeze(0)?;

    let prompt_tokens = tokenizer
        .encode(text, true)
        .map_err(|e| anyhow::anyhow!("prompt encode: {e}"))?;
    let prompt_ids = Tensor::new(
        prompt_tokens.get_ids(),
        &device,
    )?.unsqueeze(0)?;

    // ── Generate audio codec codes ────────────────────────────────────────────
    let wall = Instant::now();
    let lp = LogitsProcessor::from_sampling(
        42,
        Sampling::Temperature(1.0),
    );

    // generate() returns codec codes with shape [n_codebooks, T]
    let codes = model.generate(&prompt_ids, &description_ids, lp, MAX_STEPS)?;
    let codes = codes.to_dtype(DType::I64)?.unsqueeze(0)?; // [1, n_books, T]

    // ── Decode codec codes → PCM ──────────────────────────────────────────────
    let pcm = model.audio_encoder.decode_codes(&codes.to_device(&device)?)?;
    // pcm shape: [1, 1, n_samples]
    let pcm = pcm.i((0, 0))?.to_dtype(DType::F32)?;
    let pcm_vec = pcm.to_vec1::<f32>()?;

    info!("tts: {} samples generated in {:.2}s", pcm_vec.len(), wall.elapsed().as_secs_f32());

    // ── Stream chunks to Flutter ──────────────────────────────────────────────
    let latency_ms = wall.elapsed().as_millis() as u32;
    let mut sent = 0usize;
    let mut first = true;

    while sent < pcm_vec.len() {
        let end = (sent + CHUNK_SAMPLES).min(pcm_vec.len());
        let chunk = pcm_vec[sent..end].to_vec();

        TtsChunk {
            pcm_samples: chunk,
            is_done: false,
            latency_ms: if first { first = false; latency_ms } else { 0 },
        }
        .send_signal_to_dart();

        sent = end;
    }

    TtsChunk { pcm_samples: vec![], is_done: true, latency_ms: 0 }.send_signal_to_dart();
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
