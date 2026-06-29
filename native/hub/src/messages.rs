// native/hub/src/messages.rs
//
// All signal structs used across the Flutter ↔ Rust bridge.
//
// After running `rinf gen`, Rinf will scan these structs and emit the
// Dart bindings into lib/src/bindings/. The signal IDs assigned here
// (via SignalPiece) must match the _signalId constants in each Dart file.
//
// DartSignal  = Flutter → Rust  (requests / commands)
// RustSignal  = Rust → Flutter  (responses / telemetry)

use rinf::{DartSignal, RustSignal};
use serde::{Deserialize, Serialize};

// ─────────────────────────────────────────────────────────────────────────────
// LLM chat  (signal IDs 0 & 1)
// ─────────────────────────────────────────────────────────────────────────────

#[derive(Debug, Deserialize, DartSignal)]
pub struct ChatRequest {
    pub model_path: String,
    pub prompt: String,
    pub history: Vec<ChatTurn>,
    pub temperature: f32,
    pub max_new_tokens: u32,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct ChatTurn {
    pub role: String,
    pub content: String,
}

/// Streamed one token (or small batch) at a time.
#[derive(Debug, Serialize, RustSignal)]
pub struct ChatChunk {
    pub delta: String,
    pub is_done: bool,
    pub tokens_per_sec: f32,
}

// ─────────────────────────────────────────────────────────────────────────────
// Vision / VLM  (signal IDs 2 & 3)
// ─────────────────────────────────────────────────────────────────────────────

#[derive(Debug, Deserialize, DartSignal)]
pub struct VlmRequest {
    pub model_path: String,
    /// Absolute path resolved by path_provider in Flutter — never bundled.
    pub image_path: String,
    pub prompt: String,
}

#[derive(Debug, Serialize, RustSignal)]
pub struct VlmChunk {
    pub delta: String,
    pub is_done: bool,
}

// ─────────────────────────────────────────────────────────────────────────────
// TTS voice synthesis  (signal IDs 4 & 5)
// ─────────────────────────────────────────────────────────────────────────────

#[derive(Debug, Deserialize, DartSignal)]
pub struct TtsRequest {
    pub model_path: String,
    pub text: String,
    /// Optional: path to ≥3 s reference audio for voice cloning.
    pub reference_audio_path: Option<String>,
}

/// Streamed PCM chunks — 16 kHz mono f32.
#[derive(Debug, Serialize, RustSignal)]
pub struct TtsChunk {
    pub pcm_samples: Vec<f32>,
    pub is_done: bool,
    /// Time-to-first-audio in milliseconds (set only on first chunk).
    pub latency_ms: u32,
}

// ─────────────────────────────────────────────────────────────────────────────
// OCR  (signal IDs 6 & 7)
// ─────────────────────────────────────────────────────────────────────────────

#[derive(Debug, Deserialize, DartSignal)]
pub struct OcrRequest {
    pub model_path: String,
    pub image_path: String,
}

/// Single result — OCR is not streamed.
#[derive(Debug, Serialize, RustSignal)]
pub struct OcrResult {
    pub text: String,
    pub confidence: f32,
}

// ─────────────────────────────────────────────────────────────────────────────
// Engine telemetry  (signal ID 8) — pushed periodically by the status task
// ─────────────────────────────────────────────────────────────────────────────

#[derive(Debug, Serialize, RustSignal)]
pub struct EngineStatus {
    /// Human-readable device string, e.g. "CUDA · RTX 3080" or "CPU"
    pub device: String,
    pub vram_used_gb: f32,
    pub vram_total_gb: f32,
    pub tokens_per_sec: f32,
    pub time_to_first_token_ms: u32,
    pub context_tokens: u32,
    /// Set when an inference error occurs — Flutter displays a banner.
    pub error_message: Option<String>,
}
