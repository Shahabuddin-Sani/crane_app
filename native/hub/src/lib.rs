// native/hub/src/lib.rs
//
// Rinf 8.0+ entry-point.
//
// `rinf::write_interface!()` generates the C-ABI symbols that Flutter's
// dynamic linker hooks into. Everything after that runs inside a Tokio
// multi-thread runtime on background threads — the Flutter UI thread is
// never touched from Rust.

mod messages;
mod inference;

use messages::{
    ChatRequest, ChatChunk,
    VlmRequest, VlmChunk,
    TtsRequest, TtsChunk,
    OcrRequest, OcrResult,
    EngineStatus,
};
use inference::{chat_handler, vlm_handler, tts_handler, ocr_handler};

use tokio::sync::watch;
use tracing::info;

// Emit the FFI symbols Rinf expects.
rinf::write_interface!();

/// Called once by Rinf after the Dart isolate is ready.
/// Spawns all listener tasks inside the Tokio runtime.
async fn main() {
    // Initialise structured logging (respects RUST_LOG env var).
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "crane_app=debug,info".parse().unwrap()),
        )
        .init();

    info!("Crane Rust hub starting…");

    // Shared engine-status channel — any handler can publish telemetry through it.
    let (status_tx, mut status_rx) =
        watch::channel(EngineStatus {
            device: inference::chat_handler::detect_device(),
            vram_used_gb: 0.0,
            vram_total_gb: 0.0,
            tokens_per_sec: 0.0,
            time_to_first_token_ms: 0,
            context_tokens: 0,
            error_message: None,
        });

    // ── Telemetry relay task ───────────────────────────────────────────────
    // Forwards any status_tx update to Flutter as a RustSignal.
    let status_relay = tokio::spawn(async move {
        loop {
            // Blocks until the value changes.
            if status_rx.changed().await.is_err() {
                break; // sender dropped — shut down
            }
            let s = status_rx.borrow_and_update().clone();
            s.send_signal_to_dart();
        }
    });

    // ── LLM chat listener ─────────────────────────────────────────────────
    let chat_status = status_tx.clone();
    let chat_task = tokio::spawn(async move {
        let mut rx = ChatRequest::get_dart_signal_receiver();
        while let Some(signal) = rx.recv().await {
            let req = signal.message;
            let tx = chat_status.clone();
            // Each request gets its own task so the listener is never blocked.
            tokio::spawn(async move {
                chat_handler::handle(req, tx).await;
            });
        }
    });

    // ── VLM listener ──────────────────────────────────────────────────────
    let vlm_status = status_tx.clone();
    let vlm_task = tokio::spawn(async move {
        let mut rx = VlmRequest::get_dart_signal_receiver();
        while let Some(signal) = rx.recv().await {
            let req = signal.message;
            let tx = vlm_status.clone();
            tokio::spawn(async move {
                vlm_handler::handle(req, tx).await;
            });
        }
    });

    // ── TTS listener ──────────────────────────────────────────────────────
    let tts_status = status_tx.clone();
    let tts_task = tokio::spawn(async move {
        let mut rx = TtsRequest::get_dart_signal_receiver();
        while let Some(signal) = rx.recv().await {
            let req = signal.message;
            let tx = tts_status.clone();
            tokio::spawn(async move {
                tts_handler::handle(req, tx).await;
            });
        }
    });

    // ── OCR listener ──────────────────────────────────────────────────────
    let ocr_status = status_tx.clone();
    let ocr_task = tokio::spawn(async move {
        let mut rx = OcrRequest::get_dart_signal_receiver();
        while let Some(signal) = rx.recv().await {
            let req = signal.message;
            let tx = ocr_status.clone();
            tokio::spawn(async move {
                ocr_handler::handle(req, tx).await;
            });
        }
    });

    info!("All signal listeners started — waiting for Flutter messages");

    // Hold all tasks alive for the lifetime of the app.
    tokio::join!(status_relay, chat_task, vlm_task, tts_task, ocr_task);
}
