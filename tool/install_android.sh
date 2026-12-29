#!/usr/bin/env bash
# Install the Android app and push the compatible offline AI model over USB.
#
# The model is downloaded once on the computer (not on the phone), checked,
# and copied to the app's external files folder. The app then loads that local
# file. Run from anywhere:
#   ./tool/install_android.sh
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  cat <<'EOF'
Install the Android app and its compatible offline AI model.

Usage:
  ./tool/install_android.sh [options]

Options:
  --model auto|lite|fast|4b  Model choice. Default: auto (by phone RAM).
                             lite = Qwen3 0.6B (~378 MB), 2-4 GB phones
                             fast = Qwen3 1.7B (~1.1 GB), 6 GB phones
                             4b   = Qwen3 4B Hindi (~2.5 GB), 8 GB class phones
  --release                  Build/install a release APK. Default.
  --debug                    Build/install a debug APK.
  --skip-build               Use an existing build/app/outputs/flutter-apk APK.
  --apk PATH                 Install this APK instead of building one.
  --skip-install             Do not install the APK; only push the model.
  --serial ID                Android device serial (or set ANDROID_SERIAL).
  -h, --help                 Show this help.

The model cache is kept on this computer so later runs do not download again.
Override the cache folder with PLM_MODEL_CACHE.
EOF
}

fail() {
  echo "Error: $*" >&2
  exit 1
}

mode="release"
model_choice="auto"
skip_build=0
skip_install=0
apk=""
serial="${ANDROID_SERIAL:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --model)
      [ $# -ge 2 ] || fail "--model needs a value"
      model_choice="$2"
      shift 2
      ;;
    --model=*)
      model_choice="${1#*=}"
      shift
      ;;
    --mode)
      [ $# -ge 2 ] || fail "--mode needs a value"
      mode="$2"
      shift 2
      ;;
    --release)
      mode="release"
      shift
      ;;
    --debug)
      mode="debug"
      shift
      ;;
    --skip-build)
      skip_build=1
      shift
      ;;
    --skip-install)
      skip_install=1
      shift
      ;;
    --apk)
      [ $# -ge 2 ] || fail "--apk needs a path"
      apk="$2"
      shift 2
      ;;
    --apk=*)
      apk="${1#*=}"
      shift
      ;;
    --serial)
      [ $# -ge 2 ] || fail "--serial needs a value"
      serial="$2"
      shift 2
      ;;
    --serial=*)
      serial="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      fail "unknown option: $1"
      ;;
  esac
done

case "$mode" in
  release|debug) ;;
  *) fail "--mode must be release or debug" ;;
esac

case "$model_choice" in
  auto|lite|fast|4b) ;;
  *) fail "--model must be auto, lite, fast or 4b" ;;
esac

command -v adb >/dev/null 2>&1 || fail "adb not found. Install Android platform-tools."

# Pick the connected phone.
if [ -z "$serial" ]; then
  devices="$(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')"
  device_count="$(printf '%s\n' "$devices" | awk 'NF { count++ } END { print count + 0 }')"
  if [ "$device_count" -eq 0 ]; then
    fail "no Android phone or emulator connected. Enable USB debugging and connect it."
  fi
  if [ "$device_count" -gt 1 ]; then
    fail "multiple devices connected. Use --serial ID with one of: $(printf '%s ' $devices)"
  fi
  serial="$devices"
fi

prop() {
  adb -s "$serial" shell getprop "$1" 2>/dev/null | tr -d '\r'
}

sdk="$(prop ro.build.version.sdk)"
release="$(prop ro.build.version.release)"
abilist="$(prop ro.product.cpu.abilist)"
if [ -z "$abilist" ]; then
  abilist="$(prop ro.product.cpu.abi)"
fi
model_name="$(prop ro.product.model)"
[ -n "$model_name" ] || model_name="Android phone"

case "$sdk" in
  ''|*[!0-9]*) fail "could not read the Android version from device $serial" ;;
esac
[ -n "$release" ] || release="unknown"

if [ "$sdk" -lt 24 ]; then
  fail "Android $release (API $sdk) is too old. The app needs Android 7.0 (API 24) or newer."
fi

case ",$abilist," in
  *,arm64-v8a,*) is_arm64=1 ;;
  *) is_arm64=0 ;;
esac
if [ "$is_arm64" -eq 0 ]; then
  fail "this device ($abilist) is not arm64. The offline AI runtime supports arm64 phones only."
fi

mem_kb="$(adb -s "$serial" shell 'cat /proc/meminfo' 2>/dev/null | awk '/^MemTotal:/ { print $2 }')"
case "$mem_kb" in
  ''|*[!0-9]*) fail "could not read RAM from device $serial" ;;
esac
ram_gib="$(awk -v kb="$mem_kb" 'BEGIN { printf "%.1f", kb / 1048576 }')"

# These thresholds match lib/core/ai/model_config.dart.
LITE_MIN_KB=1572864      # 1.5 GiB
FAST_MIN_KB=5242880      # 5 GiB
LARGE_MIN_KB=7340032     # 7 GiB

case "$model_choice" in
  auto)
    if [ "$mem_kb" -ge "$FAST_MIN_KB" ]; then
      chosen="fast"
    elif [ "$mem_kb" -ge "$LITE_MIN_KB" ]; then
      chosen="lite"
    else
      fail "only ${ram_gib} GiB RAM found. No compatible offline AI model fits this phone."
    fi
    ;;
  *) chosen="$model_choice" ;;
esac

case "$chosen" in
  lite)
    MODEL_LABEL="Qwen3 0.6B (lite)"
    MODEL_REPO="unsloth/Qwen3-0.6B-GGUF"
    MODEL_FILE="Qwen3-0.6B-Q4_K_M.gguf"
    MODEL_BYTES=396705472
    MODEL_MIN_KB="$LITE_MIN_KB"
    ;;
  fast)
    MODEL_LABEL="Qwen3 1.7B (fast)"
    MODEL_REPO="unsloth/Qwen3-1.7B-GGUF"
    MODEL_FILE="Qwen3-1.7B-Q4_K_M.gguf"
    MODEL_BYTES=1107409472
    MODEL_MIN_KB="$FAST_MIN_KB"
    ;;
  4b)
    MODEL_LABEL="Qwen3 4B Hindi v2"
    MODEL_REPO="pankajpandey-dev/Qwen3-4B-Hindi-Instruct-v2-GGUF"
    MODEL_FILE="Qwen3-4B-Hindi-v2.Q4_K_M.gguf"
    MODEL_BYTES=2497280704
    MODEL_MIN_KB="$LARGE_MIN_KB"
    ;;
esac

if [ "$mem_kb" -lt "$MODEL_MIN_KB" ]; then
  need_gib="$(awk -v kb="$MODEL_MIN_KB" 'BEGIN { printf "%.1f", kb / 1048576 }')"
  fail "$MODEL_LABEL needs at least ${need_gib} GiB RAM, but this phone has ${ram_gib} GiB. Use --model auto or --model lite."
fi

package="$(sed -n 's/.*applicationId = "\([^"]*\)".*/\1/p' android/app/build.gradle.kts | head -n 1)"
[ -n "$package" ] || fail "could not read applicationId from android/app/build.gradle.kts"

if [ "$skip_install" -eq 0 ]; then
  if [ -n "$apk" ]; then
    [ -f "$apk" ] || fail "APK not found: $apk"
  elif [ "$skip_build" -eq 0 ]; then
    command -v flutter >/dev/null 2>&1 || fail "flutter not found in PATH"
    echo "Building $mode APK for arm64..."
    if [ "$mode" = "release" ]; then
      flutter build apk --release --target-platform android-arm64
    else
      flutter build apk --debug --target-platform android-arm64
    fi
    apk="build/app/outputs/flutter-apk/app-${mode}.apk"
  else
    apk="build/app/outputs/flutter-apk/app-${mode}.apk"
  fi

  [ -f "$apk" ] || fail "APK not found: $apk. Build it without --skip-build, or pass --apk PATH."
  echo "Installing $apk on $model_name ($serial)..."
  adb -s "$serial" install -r "$apk" >/dev/null || fail "APK install failed"
else
  echo "Skipping APK install; pushing the model only."
fi

# Cache the model on the computer, not in the repo.
if [ -n "${PLM_MODEL_CACHE:-}" ]; then
  cache_dir="$PLM_MODEL_CACHE"
elif [ "$(uname -s)" = "Darwin" ]; then
  cache_dir="$HOME/Library/Caches/personal_life_manager/models"
else
  cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/personal_life_manager/models"
fi
mkdir -p "$cache_dir"

file_size() {
  stat -c '%s' "$1" 2>/dev/null || stat -f '%z' "$1"
}

model_path="$cache_dir/$MODEL_FILE"
part_path="$model_path.part"

if [ -f "$model_path" ]; then
  cached_size="$(file_size "$model_path")"
  if [ "$cached_size" -eq "$MODEL_BYTES" ]; then
    echo "Using cached $MODEL_FILE in $cache_dir"
  else
    echo "Removing incomplete cached model ($cached_size / $MODEL_BYTES bytes)..."
    rm -f "$model_path"
  fi
fi

if [ ! -f "$model_path" ]; then
  if [ -f "$part_path" ]; then
    part_size="$(file_size "$part_path")"
    if [ "$part_size" -eq "$MODEL_BYTES" ]; then
      mv "$part_path" "$model_path"
    elif [ "$part_size" -gt "$MODEL_BYTES" ]; then
      rm -f "$part_path"
    fi
  fi
fi

if [ ! -f "$model_path" ]; then
  url="https://huggingface.co/$MODEL_REPO/resolve/main/$MODEL_FILE"
  echo "Downloading $MODEL_LABEL on this computer (one time)..."
  echo "Cache folder: $cache_dir"
  echo "Size: $MODEL_BYTES bytes"
  if ! curl -L --fail --retry 5 --retry-delay 2 -C - -o "$part_path" "$url"; then
    echo "Resume failed; trying from the start..." >&2
    rm -f "$part_path"
    curl -L --fail --retry 5 --retry-delay 2 -o "$part_path" "$url" || {
      echo "Download failed. Re-run the script to resume." >&2
      exit 1
    }
  fi
  downloaded_size="$(file_size "$part_path" 2>/dev/null || echo 0)"
  if [ "$downloaded_size" -ne "$MODEL_BYTES" ]; then
    echo "Download incomplete ($downloaded_size / $MODEL_BYTES bytes)." >&2
    echo "Re-run the script to resume." >&2
    exit 1
  fi
  mv "$part_path" "$model_path"
fi

remote_dir="/sdcard/Android/data/$package/files/models"
echo "Preparing model folder on phone: $remote_dir"
adb -s "$serial" shell mkdir -p "$remote_dir" || fail "could not create the phone's model folder"
# adb creates folders as `shell`. The app cannot enter a folder owned by shell
# with mode 0770, so open read/traverse access inside the app's own files dir.
adb -s "$serial" shell chmod 0777 "$remote_dir" >/dev/null 2>&1 || true

for old_file in Qwen3-0.6B-Q4_K_M.gguf Qwen3-1.7B-Q4_K_M.gguf Qwen3-4B-Hindi-v2.Q4_K_M.gguf; do
  if [ "$old_file" = "$MODEL_FILE" ]; then
    continue
  fi
  adb -s "$serial" shell rm -f "$remote_dir/$old_file" >/dev/null 2>&1 || true
done

echo "Pushing $MODEL_FILE to phone..."
adb -s "$serial" push "$model_path" "$remote_dir/$MODEL_FILE" >/dev/null || fail "model push failed"
adb -s "$serial" shell chmod 0666 "$remote_dir/$MODEL_FILE" >/dev/null 2>&1 || true
remote_size="$(adb -s "$serial" shell "wc -c < '$remote_dir/$MODEL_FILE'" 2>/dev/null | tr -d '\r ')"
case "$remote_size" in
  ''|*[!0-9]*) echo "Warning: could not verify the model size on the phone." >&2 ;;
  *)
    if [ "$remote_size" -ne "$MODEL_BYTES" ]; then
      fail "model on phone is incomplete ($remote_size / $MODEL_BYTES bytes). Check free storage and run again."
    fi
    ;;
esac

cat <<EOF

Done.
Device: $model_name - Android $release (API $sdk), ${ram_gib} GiB RAM
Model:  $MODEL_LABEL ($MODEL_FILE)
Path:   $remote_dir/$MODEL_FILE

The app now loads this model from local storage. No in-app model download is used.
EOF
