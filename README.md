# Crane Flutter UI

A Flutter + Rinf 8.0+ frontend for [Crane](https://github.com/lucasjinreal/Crane) —
a high-performance local AI inference engine built on Rust/Candle.

Runs **entirely on your hardware** — no cloud, no telemetry.

---

## Features

| Module | Model | Description |
|--------|-------|-------------|
| LLM chat | Qwen3-7B-Instruct (GGUF) | Streaming multi-turn chat |
| Vision (VLM) | Qwen3-VL 2B | Image description & analysis |
| Voice TTS | Qwen3-TTS 1.7B | Voice cloning from 3 s reference audio |
| OCR | PaddleOCR-VL | Text extraction from images |

Live hardware telemetry (device, VRAM, tok/s, TTFT) is shown persistently
in the sidebar footer and the per-module topbar.

---

## Prerequisites

| Tool | Version |
|------|---------|
| Flutter SDK | ≥ 3.3.0 |
| Rust toolchain | ≥ 1.75 (stable) |
| rinf CLI | ≥ 8.10 |
| (optional) CUDA toolkit | 11.8 or 12.x for GPU on Linux/Windows |
| (optional) Xcode + Metal | macOS GPU acceleration |

```bash
# Install rinf CLI
cargo install rinf

# Verify
rinf --version
```

---

## Quick start

```bash
# 1. Clone this project
git clone <your-repo-url> crane_app
cd crane_app

# 2. Install Flutter dependencies
flutter pub get

# 3. Generate Rinf bindings (creates lib/src/bindings/ from Rust structs)
rinf gen

# 4. Build the Rust hub (CPU)
cargo build -p hub --release

# 5. Run the app
flutter run -d linux    # or macos / windows
```

### GPU builds

```bash
# NVIDIA CUDA (Linux / Windows)
cargo build -p hub --release --features cuda

# Apple Metal (macOS)
cargo build -p hub --release --features metal
```

---

## Wiring in Crane

The Rust handlers in `native/hub/src/inference/` contain clearly marked
`// STUB` sections. Each file shows the exact Crane API call to substitute.

### Step 1 — Add crane-core dependency

Edit `native/hub/Cargo.toml`:

```toml
[dependencies]
# Option A: git dependency (until crates.io release)
crane-core = { git = "https://github.com/lucasjinreal/Crane.git" }

# Option B: local path if you have cloned Crane alongside this project
# crane-core = { path = "../../Crane/crane-core" }
```

### Step 2 — Replace stubs

Each handler file has the real Crane call commented out immediately above
the stub. For example in `chat_handler.rs`:

```rust
// Replace:
// STUB: simulates a short response …

// With:
let model = crane_core::QwenChat::load(&req.model_path, DeviceConfig::auto()).await?;
let mut stream = model.generate_stream(&full_prompt, GenerationConfig { … }).await?;
while let Some(token) = stream.next().await? { … }
```

### Step 3 — Model files

Models are **not** bundled in Flutter assets. Download them from
HuggingFace to your local machine and point each module at the directory
using the folder picker inside the app.

Recommended storage location on Linux:

```
~/.local/share/crane_app/models/
  qwen3-7b-instruct-q4_k_m/
  qwen3-vl-2b/
  qwen3-tts-1.7b/
  paddleocr-vl/
```

---

## Project structure

```
crane_app/
├── lib/
│   ├── main.dart                      # app entry-point, Rinf init
│   ├── messages.dart                  # re-exports all bindings
│   ├── src/bindings/                  # Dart ↔ Rust signal classes
│   ├── app/
│   │   ├── router.dart                # go_router shell + routes
│   │   └── theme.dart                 # teal-primary Material3 theme
│   ├── features/
│   │   ├── chat/                      # LLM chat module
│   │   ├── vision/                    # VLM image chat module
│   │   ├── tts/                       # TTS + waveform module
│   │   └── ocr/                       # OCR module
│   └── shared/
│       ├── models/                    # SettingsModel, ChatMessage
│       └── widgets/                   # AppShell, Topbar, MetricsRow, …
│
└── native/hub/
    ├── Cargo.toml
    └── src/
        ├── lib.rs                     # Rinf entry-point, task spawning
        ├── messages.rs                # All DartSignal / RustSignal structs
        └── inference/
            ├── chat_handler.rs        # LLM pipeline
            ├── vlm_handler.rs         # VLM pipeline
            ├── tts_handler.rs         # TTS pipeline
            └── ocr_handler.rs         # OCR pipeline
```

---

## Architecture

```
Flutter UI (Dart)
  │  Provider + MVVM
  │  StreamBuilder listening to RustSignal streams
  │
  ▼
Rinf 8.0+ bridge  (no protobuf — pure serde JSON over shared memory)
  │
  ▼
Rust / Tokio hub  (native/hub)
  │  watch::channel for engine telemetry
  │  per-request tokio::spawn tasks
  │
  ▼
Crane (crane-core)
  └── Candle tensor engine → CUDA / Metal / CPU
```

---

## Signal ID table

| ID | Dart type | Direction | Description |
|----|-----------|-----------|-------------|
| 0 | `ChatRequest` | Flutter → Rust | Start LLM inference |
| 1 | `ChatChunk` | Rust → Flutter | Streamed token |
| 2 | `VlmRequest` | Flutter → Rust | Start VLM inference |
| 3 | `VlmChunk` | Rust → Flutter | Streamed token |
| 4 | `TtsRequest` | Flutter → Rust | Start TTS synthesis |
| 5 | `TtsChunk` | Rust → Flutter | PCM audio chunk |
| 6 | `OcrRequest` | Flutter → Rust | Start OCR extraction |
| 7 | `OcrResult` | Rust → Flutter | Extracted text |
| 8 | `EngineStatus` | Rust → Flutter | Live hardware telemetry |

---

## Notes

- **Rinf `gen` is required** after any change to `messages.rs`. It regenerates
  the Dart binding classes in `lib/src/bindings/`.
- The hand-written binding files in `lib/src/bindings/` are **bootstrap stubs**
  so the project compiles before `rinf gen` is run. After `rinf gen` they will
  be replaced by generated files.
- Rust panics inside inference loops are caught at the task boundary — a
  terminal signal is always sent to Flutter so the streaming indicator clears.
