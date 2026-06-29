// native/hub/src/inference/ocr_handler.rs
//
// OCR pipeline — PaddleOCR-VL via candle
// (candle_transformers::models::paddleocr_vl)
//
// Model directory layout expected on disk:
//   <model_path>/
//     config.json
//     tokenizer.json
//     *.safetensors
//
// The pipeline:
//   1. Load image → resize to 1024 px on the long edge, pad to multiple of 32.
//   2. Normalise (ImageNet stats).
//   3. Feed through PaddleOCR-VL's forward() which returns token logits.
//   4. Greedy-decode until <|endoftext|>.
//   5. Send OcrResult to Flutter.
//
// Confidence: PaddleOCR-VL doesn't expose per-character confidence via this
// candle binding; we compute a proxy as the mean softmax probability of each
// sampled token instead.

use std::path::PathBuf;
use std::time::Instant;

use anyhow::{bail, Context, Result};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::models::paddleocr_vl::{Config as OcrConfig, Model as OcrModel};
use tokenizers::Tokenizer;
use tracing::{error, info};

use crate::messages::{EngineStatus, OcrRequest, OcrResult};

const MAX_IMAGE_SIDE: u32 = 1024;
const PAD_TO: u32 = 32;
const MAX_NEW_TOKENS: usize = 2048;

// ─── Public entry-point ──────────────────────────────────────────────────────

pub async fn handle(req: OcrRequest, _status_tx: tokio::sync::watch::Sender<EngineStatus>) {
    if let Err(e) = run(req).await {
        error!("ocr_handler error: {e:#}");
        OcrResult { text: format!("Error: {e:#}"), confidence: 0.0 }.send_signal_to_dart();
    }
}

// ─── Core logic ──────────────────────────────────────────────────────────────

async fn run(req: OcrRequest) -> Result<()> {
    info!("ocr: model={} image={}", req.model_path, req.image_path);
    tokio::task::spawn_blocking(move || extract(&req.model_path, &req.image_path))
        .await??;
    Ok(())
}

fn extract(model_path: &str, image_path: &str) -> Result<()> {
    let dir = PathBuf::from(model_path);
    let device = best_device()?;

    // ── Tokenizer ─────────────────────────────────────────────────────────────
    let tokenizer = Tokenizer::from_file(dir.join("tokenizer.json"))
        .map_err(|e| anyhow::anyhow!("tokenizer load: {e}"))?;

    // ── Config ────────────────────────────────────────────────────────────────
    let config: OcrConfig = serde_json::from_reader(
        std::fs::File::open(dir.join("config.json"))?,
    )?;

    // ── Weights ───────────────────────────────────────────────────────────────
    let paths = collect_safetensors(&dir)?;
    let vb = unsafe {
        VarBuilder::from_mmaped_safetensors(&paths, DType::BF16, &device)?
    };
    let mut model = OcrModel::new(&config, vb)?;

    // ── Image pre-processing ──────────────────────────────────────────────────
    let img = image::open(image_path)
        .with_context(|| format!("opening image {image_path}"))?
        .into_rgb8();

    let (orig_w, orig_h) = (img.width(), img.height());
    let scale = (MAX_IMAGE_SIDE as f32 / orig_w.max(orig_h) as f32).min(1.0);
    let new_w = pad32((orig_w as f32 * scale) as u32);
    let new_h = pad32((orig_h as f32 * scale) as u32);
    let resized = image::imageops::resize(&img, new_w, new_h, image::imageops::FilterType::Lanczos3);

    let mean = [0.48145466_f32, 0.4578275, 0.40821073];
    let std  = [0.26862954_f32, 0.26130258, 0.27577711];
    let pixels: Vec<f32> = resized.pixels().flat_map(|p| {
        [
            (p[0] as f32 / 255.0 - mean[0]) / std[0],
            (p[1] as f32 / 255.0 - mean[1]) / std[1],
            (p[2] as f32 / 255.0 - mean[2]) / std[2],
        ]
    }).collect();

    // [1, 3, H, W]
    let pixel_values = Tensor::from_vec(
        pixels,
        (1usize, 3, new_h as usize, new_w as usize),
        &device,
    )?.to_dtype(DType::BF16)?;

    // ── Build prompt ──────────────────────────────────────────────────────────
    // PaddleOCR-VL uses the same ChatML format with an image placeholder.
    let prompt = "<|im_start|>system\nYou are an OCR engine. Extract all text verbatim.<|im_end|>\n\
                  <|im_start|>user\n<image>Extract all text from this image.<|im_end|>\n\
                  <|im_start|>assistant\n";

    let enc = tokenizer.encode(prompt, true)
        .map_err(|e| anyhow::anyhow!("encode: {e}"))?;
    let prompt_ids: Vec<u32> = enc.get_ids().to_vec();
    let prompt_len = prompt_ids.len();
    let input_ids = Tensor::new(prompt_ids.as_slice(), &device)?.unsqueeze(0)?;

    // ── Greedy decode ─────────────────────────────────────────────────────────
    let wall = Instant::now();
    let eos_id = tokenizer.token_to_id("<|im_end|>").unwrap_or(151645);

    let mut logits = model.forward(&pixel_values, &input_ids, 0)?;

    let mut output_tokens: Vec<u32> = Vec::new();
    let mut prob_sum = 0f64;

    for step in 0..MAX_NEW_TOKENS {
        // Greedy: argmax
        let logits_1d = logits.squeeze(0)?.squeeze(0)?;
        let next_token = {
            let v = logits_1d.to_dtype(DType::F32)?.to_vec1::<f32>()?;
            let max_idx = v.iter().enumerate()
                .max_by(|(_, a), (_, b)| a.partial_cmp(b).unwrap())
                .map(|(i, _)| i)
                .unwrap_or(0) as u32;

            // Compute softmax probability at max for confidence tracking
            let max_val = v[max_idx as usize];
            let exp_sum: f32 = v.iter().map(|x| (x - max_val).exp()).sum();
            prob_sum += (1.0f32 / exp_sum) as f64; // softmax(max) = 1/sum(exp(v-max))

            max_idx
        };

        if next_token == eos_id { break; }
        output_tokens.push(next_token);

        let next_input = Tensor::new(&[next_token], &device)?.unsqueeze(0)?;
        logits = model.forward(
            &Tensor::zeros((1, 3, 1, 1), DType::BF16, &device)?,
            &next_input,
            prompt_len + step + 1,
        )?;
    }

    let text = tokenizer.decode(&output_tokens, true)
        .map_err(|e| anyhow::anyhow!("decode: {e}"))?;

    let confidence = if output_tokens.is_empty() {
        0.0
    } else {
        (prob_sum / output_tokens.len() as f64).clamp(0.0, 1.0) as f32
    };

    info!(
        "ocr: {} chars, conf={:.2}, elapsed={:.2}s",
        text.len(), confidence, wall.elapsed().as_secs_f32()
    );

    OcrResult { text, confidence }.send_signal_to_dart();
    Ok(())
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

fn pad32(x: u32) -> u32 {
    ((x + PAD_TO - 1) / PAD_TO) * PAD_TO
}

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
