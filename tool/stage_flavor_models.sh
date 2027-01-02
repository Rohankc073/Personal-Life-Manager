#!/usr/bin/env bash
# Stages cached offline AI + STT models into Android flavor asset folders
# (`android/app/src/<flavor>/assets/bundled_models/`) before building a
# self-contained downloadable APK.
#
# Usage:
#   ./tool/stage_flavor_models.sh none
#   ./tool/stage_flavor_models.sh lite
#   ./tool/stage_flavor_models.sh fast
#   ./tool/stage_flavor_models.sh all
#   ./tool/stage_flavor_models.sh --clean
set -euo pipefail
cd "$(dirname "$0")/.."

CACHE_DIR="${PLM_MODEL_CACHE:-$HOME/.cache/personal_life_manager/models}"

fail() {
  echo "Error: $*" >&2
  exit 1
}

file_size() {
  stat -c%s "$1" 2>/dev/null || stat -f%z "$1"
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

fetch_model() {
  local filename="$1"
  local url="$2"
  local expected_bytes="$3"
  local expected_sha="${4:-}"
  local target="$CACHE_DIR/$filename"

  mkdir -p "$CACHE_DIR"
  if [ -f "$target" ]; then
    local actual_bytes
    actual_bytes="$(file_size "$target")"
    if [ "$actual_bytes" -eq "$expected_bytes" ]; then
      if [ -z "$expected_sha" ] || [ "$(sha256_of "$target")" = "$expected_sha" ]; then
        echo "Cached: $filename ($actual_bytes bytes)"
        return 0
      fi
      echo "Checksum mismatch on cached $filename, re-downloading..."
      rm -f "$target"
    else
      echo "Incomplete cached $filename ($actual_bytes/$expected_bytes bytes), resuming..."
    fi
  fi

  echo "Downloading $filename..."
  curl -L -f -C - --retry 5 --retry-delay 3 -o "$target" "$url"

  local actual_bytes
  actual_bytes="$(file_size "$target")"
  [ "$actual_bytes" -eq "$expected_bytes" ] ||
    fail "$filename size mismatch: got $actual_bytes, expected $expected_bytes"

  if [ -n "$expected_sha" ]; then
    local actual_sha
    actual_sha="$(sha256_of "$target")"
    [ "$actual_sha" = "$expected_sha" ] ||
      fail "$filename sha256 mismatch: got $actual_sha, expected $expected_sha"
  fi
  echo "Verified: $filename"
}

stage_copy() {
  local src="$CACHE_DIR/$1"
  local dest="$2"
  mkdir -p "$(dirname "$dest")"
  # Hard-link when on the same filesystem to save disk space; fall back to copy.
  ln -f "$src" "$dest" 2>/dev/null || cp -f "$src" "$dest"
}

stage_none() {
  rm -rf "android/app/src/none/assets/bundled_models"
  echo "Flavor 'none': no models staged (rules-only APK)."
}

stage_lite() {
  local base="android/app/src/lite/assets/bundled_models"
  rm -rf "$base"
  fetch_model "Qwen3-0.6B-Q4_K_M.gguf" \
    "https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf" \
    396705472
  fetch_model "akshar-v4.cact" \
    "https://huggingface.co/byteknotlabs/AksharSTT-V4/resolve/main/akshar-v4.cact" \
    29546527 \
    "076782372806bc2f6a74299d857fd37b22ec1609ddfbab5a02c2078d5493bd75"
  fetch_model "ggml-tiny-q5_1.bin" \
    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny-q5_1.bin" \
    32152673

  stage_copy "Qwen3-0.6B-Q4_K_M.gguf" "$base/Qwen3-0.6B-Q4_K_M.gguf"
  stage_copy "akshar-v4.cact" "$base/stt/akshar-v4.cact"
  stage_copy "ggml-tiny-q5_1.bin" "$base/stt/ggml-tiny-q5_1.bin"
  echo "Flavor 'lite' staged at $base"
}

stage_fast() {
  local base="android/app/src/fast/assets/bundled_models"
  rm -rf "$base"
  fetch_model "Qwen3-1.7B-Q4_K_M.gguf" \
    "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf" \
    1107409472
  fetch_model "akshar-v4.cact" \
    "https://huggingface.co/byteknotlabs/AksharSTT-V4/resolve/main/akshar-v4.cact" \
    29546527 \
    "076782372806bc2f6a74299d857fd37b22ec1609ddfbab5a02c2078d5493bd75"
  fetch_model "ggml-base-q5_1.bin" \
    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin" \
    59707625

  stage_copy "Qwen3-1.7B-Q4_K_M.gguf" "$base/Qwen3-1.7B-Q4_K_M.gguf"
  stage_copy "akshar-v4.cact" "$base/stt/akshar-v4.cact"
  stage_copy "ggml-base-q5_1.bin" "$base/stt/ggml-base-q5_1.bin"
  echo "Flavor 'fast' staged at $base"
}

cmd="${1:-}"
case "$cmd" in
  none) stage_none ;;
  lite) stage_lite ;;
  fast) stage_fast ;;
  all)
    stage_none
    stage_lite
    stage_fast
    ;;
  --clean)
    rm -rf android/app/src/none/assets/bundled_models \
           android/app/src/lite/assets/bundled_models \
           android/app/src/fast/assets/bundled_models
    echo "Cleaned staged flavor models."
    ;;
  *)
    fail "Usage: $0 {none|lite|fast|all|--clean}"
    ;;
esac
