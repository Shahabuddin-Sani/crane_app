#!/usr/bin/env bash
# build.sh — convenience script for Linux / WSL
# Usage:
#   ./build.sh              # CPU build, flutter run -d linux
#   ./build.sh cuda         # CUDA build
#   ./build.sh release      # release build + run

set -euo pipefail

FEATURE=${1:-""}

echo "🦩  Crane build script"
echo "─────────────────────────────────"

# 1. Dart dependencies
echo "→ flutter pub get"
flutter pub get

# 2. Rinf code generation
echo "→ rinf gen"
rinf gen

# 3. Rust hub
if [[ "$FEATURE" == "cuda" ]]; then
    echo "→ cargo build -p hub --release --features cuda"
    cargo build -p hub --release --features cuda
elif [[ "$FEATURE" == "metal" ]]; then
    echo "→ cargo build -p hub --release --features metal"
    cargo build -p hub --release --features metal
elif [[ "$FEATURE" == "release" ]]; then
    echo "→ cargo build -p hub --release"
    cargo build -p hub --release
else
    echo "→ cargo build -p hub (debug)"
    cargo build -p hub
fi

# 4. Run
echo "→ flutter run -d linux"
flutter run -d linux
