#!/usr/bin/env bash
# One installer for Android and iOS, and for every local model:
#   - local LLM for intent fallback (Qwen GGUF)
#   - local STT (AksharSTT primary via Cactus, Whisper.cpp fallback)
#   - future model sections can be added here without a second installer
#
# Android works on Linux or macOS with adb.
# iOS works on macOS with Xcode, CocoaPods and a trusted iPhone.
# Models are downloaded once on the computer and copied to the phone.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  cat <<'EOF'
Install the app and its local AI, speech and fallback models.

Usage:
  ./tool/install.sh [options]

Platform:
  --android                       Build and install for a connected Android phone.
  --ios                           Build and install for a connected iPhone (Mac only).
  --platform auto|android|ios     Default: auto. On a Mac, Android wins if connected.
  --serial ID                     Device serial or devicectl identifier.
  --team TEAM_ID                  Apple development team ID for iOS signing.

Models:
  --model auto|lite|fast|4b|none  Local LLM. Default: auto by phone RAM.
                                  lite = Qwen3 0.6B (~378 MB), safe on iPhone
                                  fast = Qwen3 1.7B (~1.1 GB), 6 GB+ Android phones
                                  4b   = Qwen3 4B Hindi (~2.5 GB), 7 GB+ phones
                                  none = skip the LLM
  --akshar auto|v4|lite|none      AksharSTT primary model (Cactus .cact). Default: auto by RAM.
                                  v4   = AksharSTT v4 4-bit (~29.5 MB)
                                  lite = AksharSTT Lite v4 2-bit (~20.4 MB)
                                  none = skip AksharSTT
  --stt auto|tiny|base|none       Whisper.cpp STT fallback. Default: auto by RAM.
                                  tiny = Q5_1 (~31 MB), base = Q5_1 (~57 MB)
                                  On iOS auto uses base.

Build and install:
  --release                       Build/install a release app. Default.
  --debug                         Build/install a debug app (Android only).
  --skip-build                    Use an existing build output.
  --apk PATH                      Android: install this APK instead of building one.
  --skip-install                  Only copy models; do not install the app.
  -h, --help                      Show this help.

Examples:
  ./tool/install.sh                              # Android + LLM + AksharSTT + Whisper
  ./tool/install.sh --model none                 # Android + speech models only
  ./tool/install.sh --stt none                   # Android + LLM + AksharSTT only
  ./tool/install.sh --skip-build                 # install last APK + models
  ./tool/install.sh --ios --team ABCDE12345      # Mac: iPhone + all models
  ./tool/install.sh --ios --skip-build --team ABCDE12345

iOS one-time setup on the Mac:
  1. Install Xcode and CocoaPods (brew install cocoapods).
  2. Sign into Xcode with your Apple ID (Xcode > Settings > Accounts).
  3. Connect the iPhone, tap Trust, and enable Developer Mode.
  4. Find your Team ID in Xcode signing settings or developer.apple.com.

The model cache is kept on this computer. Override it with PLM_MODEL_CACHE.
EOF
}

fail() {
  echo "Error: $*" >&2
  exit 1
}

platform_choice="auto"
mode="release"
model_choice="auto"
akshar_choice="auto"
stt_choice="auto"
skip_build=0
skip_install=0
apk=""
ios_team="${PLM_IOS_TEAM:-}"
serial="${PLM_DEVICE:-${ANDROID_SERIAL:-}}"

while [ $# -gt 0 ]; do
  case "$1" in
    --platform)
      [ $# -ge 2 ] || fail "--platform needs a value"
      platform_choice="$2"
      shift 2
      ;;
    --platform=*)
      platform_choice="${1#*=}"
      shift
      ;;
    --android)
      platform_choice="android"
      shift
      ;;
    --ios)
      platform_choice="ios"
      shift
      ;;
    --model)
      [ $# -ge 2 ] || fail "--model needs a value"
      model_choice="$2"
      shift 2
      ;;
    --model=*)
      model_choice="${1#*=}"
      shift
      ;;
    --akshar)
      [ $# -ge 2 ] || fail "--akshar needs a value"
      akshar_choice="$2"
      shift 2
      ;;
    --akshar=*)
      akshar_choice="${1#*=}"
      shift
      ;;
    --stt)
      [ $# -ge 2 ] || fail "--stt needs a value"
      stt_choice="$2"
      shift 2
      ;;
    --stt=*)
      stt_choice="${1#*=}"
      shift
      ;;
    --team)
      [ $# -ge 2 ] || fail "--team needs a value"
      ios_team="$2"
      shift 2
      ;;
    --team=*)
      ios_team="${1#*=}"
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

case "$platform_choice" in
  auto|android|ios) ;;
  *) fail "--platform must be auto, android or ios" ;;
esac
case "$mode" in
  release|debug) ;;
  *) fail "--mode must be release or debug" ;;
esac
case "$model_choice" in
  auto|lite|fast|4b|none) ;;
  *) fail "--model must be auto, lite, fast, 4b or none" ;;
esac
case "$akshar_choice" in
  auto|v4|lite|none) ;;
  *) fail "--akshar must be auto, v4, lite or none" ;;
esac
case "$stt_choice" in
  auto|tiny|base|none) ;;
  *) fail "--stt must be auto, tiny, base or none" ;;
esac

host_os="$(uname -s)"
command -v python3 >/dev/null 2>&1 || fail "python3 not found. Install Python 3."

# ---- Android helpers ----
resolve_android_sdk() {
  local cand
  for cand in \
    "${ANDROID_HOME:-}" \
    "${ANDROID_SDK_ROOT:-}" \
    "$HOME/Android/Sdk" \
    "$HOME/Library/Android/sdk" \
    "/usr/lib/android-sdk"; do
    [ -n "$cand" ] || continue
    if [ -d "$cand/platform-tools" ]; then
      printf '%s\n' "$cand"
      return 0
    fi
    if [ -d "$cand/Sdk/platform-tools" ]; then
      printf '%s\n' "$cand/Sdk"
      return 0
    fi
  done
  if [ -f android/local.properties ]; then
    cand="$(sed -n 's/^sdk\.dir=//p' android/local.properties | head -n 1)"
    if [ -n "$cand" ]; then
      if [ -d "$cand/platform-tools" ]; then
        printf '%s\n' "$cand"
        return 0
      fi
      if [ -d "$cand/Sdk/platform-tools" ]; then
        printf '%s\n' "$cand/Sdk"
        return 0
      fi
    fi
  fi
  return 1
}

configure_android_sdk() {
  local sdk_path tmp
  if sdk_path="$(resolve_android_sdk)"; then
    export ANDROID_HOME="$sdk_path"
    export ANDROID_SDK_ROOT="$sdk_path"
    export PATH="$sdk_path/platform-tools:$PATH"
    # Flutter stores its own android-sdk path and rewrites local.properties.
    if command -v flutter >/dev/null 2>&1; then
      flutter_sdk="$(flutter config --list 2>/dev/null | awk -F': ' '/^[[:space:]]*android-sdk:/ { print $2; exit }')"
      if [ -n "$flutter_sdk" ] && [ "$flutter_sdk" != "$sdk_path" ]; then
        echo "Updating Flutter Android SDK path: $flutter_sdk -> $sdk_path"
        flutter config --android-sdk "$sdk_path" >/dev/null
      fi
    fi
    # Keep Gradle's sdk.dir aligned too. local.properties is local.
    tmp="$(mktemp)"
    touch android/local.properties
    awk -v sdk="$sdk_path" '
      BEGIN { done = 0 }
      /^sdk\.dir=/ { print "sdk.dir=" sdk; done = 1; next }
      { print }
      END { if (!done) print "sdk.dir=" sdk }
    ' android/local.properties > "$tmp"
    mv "$tmp" android/local.properties
  fi
}

adb_device_list() {
  adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }'
}

# ---- iOS helpers ----
require_macos() {
  [ "$host_os" = "Darwin" ] ||
    fail "iOS builds need a Mac with Xcode. You are on $host_os. Android still works here."
  command -v xcrun >/dev/null 2>&1 || fail "xcrun not found. Install Xcode."
  xcrun devicectl --version >/dev/null 2>&1 ||
    fail "devicectl not found. Install Xcode 15 or newer and run: sudo xcode-select -s /Applications/Xcode.app"
  command -v xcodebuild >/dev/null 2>&1 || fail "xcodebuild not found. Install Xcode."
  xcodebuild -version >/dev/null 2>&1 ||
    fail "Xcode is not ready. Open Xcode once and accept the licence."
  command -v flutter >/dev/null 2>&1 || fail "flutter not found in PATH."
  command -v pod >/dev/null 2>&1 ||
    fail "CocoaPods not found. On the Mac run: brew install cocoapods"
}

ios_list_json() {
  local tmp
  tmp="$(mktemp)"
  rm -f "$tmp"
  if ! xcrun devicectl list devices -q --timeout 30 --json-output "$tmp" >/dev/null 2>&1 ||
    [ ! -f "$tmp" ]; then
    rm -f "$tmp"
    fail "could not read iPhone list. Connect and unlock the iPhone, then try again."
  fi
  python3 - "$tmp" <<'PY'
import json
import sys

with open(sys.argv[1], encoding='utf-8') as f:
    data = json.load(f)
for d in data.get('result', {}).get('devices', []):
    hw = d.get('hardwareProperties') or {}
    dp = d.get('deviceProperties') or {}
    cp = d.get('connectionProperties') or d.get('connection') or {}
    if str(hw.get('platform', '')).lower() != 'ios':
        continue
    state = cp.get('tunnelState') or cp.get('state') or ''
    pairing = cp.get('pairingState') or ''
    print('\t'.join([
        d.get('identifier', ''),
        hw.get('udid', ''),
        dp.get('name', 'iPhone'),
        dp.get('osVersionNumber', ''),
        dp.get('developerModeStatus', ''),
        pairing,
        state,
    ]))
PY
  rm -f "$tmp"
}

select_ios_device() {
  local rows="$1" id udid name os_version dev_mode pairing state
  local chosen_id="" chosen_udid="" chosen_name="" chosen_os="" chosen_dev=""
  local count=0 list=""
  while IFS=$'\t' read -r id udid name os_version dev_mode pairing state; do
    [ -n "$id" ] || continue
    if [ -n "$serial" ]; then
      if [ "$id" != "$serial" ] && [ "$udid" != "$serial" ]; then
        continue
      fi
      if [ "$state" = "unavailable" ] || [ "$state" = "disconnected" ]; then
        fail "iPhone $name is paired but not connected. Unlock it, connect USB, and try again."
      fi
      chosen_id="$id"; chosen_udid="$udid"; chosen_name="$name"
      chosen_os="$os_version"; chosen_dev="$dev_mode"
      count=1
      break
    fi
    list="${list}${name} (${id}) "
    if [ "$pairing" = "paired" ] && [ "$state" = "connected" ]; then
      chosen_id="$id"; chosen_udid="$udid"; chosen_name="$name"
      chosen_os="$os_version"; chosen_dev="$dev_mode"
      count=$((count + 1))
    fi
  done <<EOF
$rows
EOF
  if [ -z "$chosen_id" ]; then
    fail "no connected iPhone found. Unlock the iPhone, tap Trust, and enable Developer Mode. Paired devices seen: ${list:-none}"
  fi
  if [ "$count" -gt 1 ]; then
    fail "multiple iPhones are connected. Use --serial ID with one of: $list"
  fi
  [ -n "$chosen_os" ] || chosen_os="0"
  if ! version_ge "$chosen_os" "16.4"; then
    fail "iPhone $chosen_name runs iOS $chosen_os. This app needs iOS 16.4 or newer."
  fi
  if [ -n "$chosen_dev" ] && [ "$chosen_dev" != "enabled" ]; then
    fail "Developer Mode is off on $chosen_name. Enable it in Settings > Privacy & Security > Developer Mode, then restart the iPhone."
  fi
  serial="$chosen_id"
  ios_name="$chosen_name"
  ios_os_version="$chosen_os"
}

version_ge() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    n = split(a, x, "."); split(b, y, ".");
    for (i = 1; i <= 3; i++) {
      xv = (i <= n ? x[i] + 0 : 0); yv = (i <= 3 ? y[i] + 0 : 0);
      if (xv > yv) exit 0;
      if (xv < yv) exit 1;
    }
    exit 0;
  }'
}

# ---- Pick the platform ----
configure_android_sdk || true

if [ "$platform_choice" = "auto" ]; then
  if [ "$host_os" = "Darwin" ]; then
    platform=""
    if command -v adb >/dev/null 2>&1; then
      if [ -n "$serial" ]; then
        case " $(adb_device_list | tr '\n' ' ') " in
          *" $serial "*) platform="android" ;;
        esac
      elif [ -n "$(adb_device_list)" ]; then
        platform="android"
      fi
    fi
    if [ -z "$platform" ]; then
      if command -v xcrun >/dev/null 2>&1 && xcrun devicectl --version >/dev/null 2>&1; then
        ios_rows="$(ios_list_json || true)"
        if [ -n "$ios_rows" ]; then
          platform="ios"
        fi
      fi
    fi
    [ -n "$platform" ] ||
      fail "no Android or iOS phone found. Connect and unlock a phone, then try again."
  else
    platform="android"
  fi
else
  platform="$platform_choice"
fi

if [ "$platform" = "ios" ]; then
  require_macos
  [ "$mode" = "release" ] || fail "--debug is Android only. Use --release for iOS."
  ios_rows="$(ios_list_json)"
  select_ios_device "$ios_rows"
  device_label="$ios_name"
  device_detail="iOS $ios_os_version"
  bundle_id="$(grep -E 'PRODUCT_BUNDLE_IDENTIFIER = ' ios/Runner.xcodeproj/project.pbxproj |
    grep -v 'RunnerTests' | head -n 1 |
    sed -E 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);.*/\1/' | tr -d '[:space:]')"
  [ -n "$bundle_id" ] || fail "could not read the iOS bundle ID."
  if [ -z "$ios_team" ]; then
    ios_team="$(grep -E 'DEVELOPMENT_TEAM = ' ios/Runner.xcodeproj/project.pbxproj 2>/dev/null |
      head -n 1 | sed -E 's/.*DEVELOPMENT_TEAM = ([^;]+);.*/\1/' | tr -d '[:space:]' || true)"
  fi
  mem_kb=0
  ram_gib="unknown"
else
  command -v adb >/dev/null 2>&1 ||
    fail "adb not found. Install Android platform-tools and connect the phone with USB debugging on."
  if [ -z "$serial" ]; then
    devices="$(adb_device_list)"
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
  device_label="$(prop ro.product.model)"
  [ -n "$device_label" ] || device_label="Android phone"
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
    fail "this device ($abilist) is not arm64. The offline model runtimes support arm64 phones only."
  fi
  mem_kb="$(adb -s "$serial" shell 'cat /proc/meminfo' 2>/dev/null | awk '/^MemTotal:/ { print $2 }')"
  case "$mem_kb" in
    ''|*[!0-9]*) fail "could not read RAM from device $serial" ;;
  esac
  ram_gib="$(awk -v kb="$mem_kb" 'BEGIN { printf "%.1f", kb / 1048576 }')"
  device_detail="Android $release (API $sdk), ${ram_gib} GiB RAM"
  package="$(sed -n 's/.*applicationId = "\([^"]*\)".*/\1/p' android/app/build.gradle.kts | head -n 1)"
  [ -n "$package" ] || fail "could not read applicationId from android/app/build.gradle.kts"
fi

# ---- Model size thresholds (match Dart config) ----
LITE_MIN_KB=1572864      # 1.5 GiB
FAST_MIN_KB=5242880      # 5 GiB
LARGE_MIN_KB=7340032     # 7 GiB
TINY_MIN_KB=1048576      # 1 GiB
WHISPER_BASE_MIN_KB=5242880

# ---- Local LLM choice ----
llm_label=""
MODEL_FILE=""
MODEL_REPO=""
MODEL_BYTES=0
MODEL_MIN_KB=0
if [ "$model_choice" != "none" ]; then
  case "$platform:$model_choice" in
    ios:auto) chosen="lite" ;;
    *:auto)
      if [ "$mem_kb" -ge "$FAST_MIN_KB" ]; then
        chosen="fast"
      elif [ "$mem_kb" -ge "$LITE_MIN_KB" ]; then
        chosen="lite"
      else
        fail "only ${ram_gib} GiB RAM found. No compatible offline LLM fits this phone. Use --model none for STT only."
      fi
      ;;
    *:*) chosen="$model_choice" ;;
  esac
  case "$chosen" in
    lite)
      llm_label="Qwen3 0.6B (lite)"
      MODEL_REPO="unsloth/Qwen3-0.6B-GGUF"
      MODEL_FILE="Qwen3-0.6B-Q4_K_M.gguf"
      MODEL_BYTES=396705472
      MODEL_MIN_KB="$LITE_MIN_KB"
      ;;
    fast)
      llm_label="Qwen3 1.7B (fast)"
      MODEL_REPO="unsloth/Qwen3-1.7B-GGUF"
      MODEL_FILE="Qwen3-1.7B-Q4_K_M.gguf"
      MODEL_BYTES=1107409472
      MODEL_MIN_KB="$FAST_MIN_KB"
      ;;
    4b)
      llm_label="Qwen3 4B Hindi v2"
      MODEL_REPO="pankajpandey-dev/Qwen3-4B-Hindi-Instruct-v2-GGUF"
      MODEL_FILE="Qwen3-4B-Hindi-v2.Q4_K_M.gguf"
      MODEL_BYTES=2497280704
      MODEL_MIN_KB="$LARGE_MIN_KB"
      ;;
  esac
  if [ "$platform" = "android" ] && [ "$mem_kb" -lt "$MODEL_MIN_KB" ]; then
    need_gib="$(awk -v kb="$MODEL_MIN_KB" 'BEGIN { printf "%.1f", kb / 1048576 }')"
    fail "$llm_label needs at least ${need_gib} GiB RAM, but this phone has ${ram_gib} GiB. Use --model auto or --model lite."
  fi
fi

# ---- AksharSTT choice (primary offline STT) ----
AKSHAR_LABEL=""
AKSHAR_FILE=""
AKSHAR_BYTES=0
AKSHAR_URL=""
if [ "$akshar_choice" != "none" ]; then
  case "$platform:$akshar_choice" in
    ios:auto) akshar_chosen="v4" ;;
    *:auto)
      if [ "$mem_kb" -ge "$LITE_MIN_KB" ]; then
        akshar_chosen="v4"
      elif [ "$mem_kb" -ge "$TINY_MIN_KB" ]; then
        akshar_chosen="lite"
      else
        fail "only ${ram_gib} GiB RAM found. AksharSTT needs at least 1 GiB. Use --akshar none."
      fi
      ;;
    *:*) akshar_chosen="$akshar_choice" ;;
  esac
  if [ "$akshar_chosen" = "lite" ]; then
    AKSHAR_LABEL="AksharSTT Lite v4 (2-bit)"
    AKSHAR_FILE="akshar-lite-v4.cact"
    AKSHAR_BYTES=20363295
    AKSHAR_URL="https://huggingface.co/byteknotlabs/AksharSTT-Lite-V4/resolve/main/$AKSHAR_FILE"
  else
    AKSHAR_LABEL="AksharSTT v4 (4-bit)"
    AKSHAR_FILE="akshar-v4.cact"
    AKSHAR_BYTES=29546527
    AKSHAR_URL="https://huggingface.co/byteknotlabs/AksharSTT-V4/resolve/main/$AKSHAR_FILE"
  fi
fi

# ---- Whisper.cpp fallback choice ----
WHISPER_LABEL=""
WHISPER_FILE=""
WHISPER_BYTES=0
WHISPER_URL=""
if [ "$stt_choice" != "none" ]; then
  case "$platform:$stt_choice" in
    ios:auto) stt_chosen="base" ;;
    *:auto)
      if [ "$mem_kb" -ge "$WHISPER_BASE_MIN_KB" ]; then
        stt_chosen="base"
      elif [ "$mem_kb" -ge "$TINY_MIN_KB" ]; then
        stt_chosen="tiny"
      else
        fail "only ${ram_gib} GiB RAM found. Whisper needs at least 1 GiB. Use --stt none for AksharSTT only."
      fi
      ;;
    *:*) stt_chosen="$stt_choice" ;;
  esac
  if [ "$stt_chosen" = "tiny" ]; then
    if [ "$platform" = "android" ] && [ "$mem_kb" -lt "$TINY_MIN_KB" ]; then
      fail "Whisper tiny needs at least 1 GiB RAM, but this phone has ${ram_gib} GiB."
    fi
    WHISPER_LABEL="Whisper tiny (Q5_1)"
    WHISPER_FILE="ggml-tiny-q5_1.bin"
    WHISPER_BYTES=32152673
  else
    if [ "$platform" = "android" ] && [ "$mem_kb" -lt "$WHISPER_BASE_MIN_KB" ]; then
      fail "Whisper base needs at least 5 GiB RAM, but this phone has ${ram_gib} GiB. Use --stt tiny."
    fi
    WHISPER_LABEL="Whisper base (Q5_1)"
    WHISPER_FILE="ggml-base-q5_1.bin"
    WHISPER_BYTES=59707625
  fi
  WHISPER_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$WHISPER_FILE"
fi

ensure_cactus_lib() {
  local target="$1"
  local expected_sha="$2"
  local dest="third_party/cactus/$target/libcactus.a"
  local url="https://huggingface.co/Cactus-Compute/cactus/resolve/main/releases/4.2.2/$target/libcactus.a"
  mkdir -p "third_party/cactus/$target"
  if [ -f "$dest" ]; then
    local got_sha
    got_sha="$(sha256sum "$dest" 2>/dev/null | awk '{print $1}' || shasum -a 256 "$dest" | awk '{print $1}')"
    if [ "$got_sha" = "$expected_sha" ]; then
      return 0
    fi
  fi
  echo "Downloading Cactus 4.2.2 runtime ($target)..."
  curl -L --fail --retry 5 --retry-delay 2 -o "$dest.part" "$url" ||
    fail "could not download Cactus runtime for $target"
  local got_sha
  got_sha="$(sha256sum "$dest.part" 2>/dev/null | awk '{print $1}' || shasum -a 256 "$dest.part" | awk '{print $1}')"
  if [ "$got_sha" != "$expected_sha" ]; then
    rm -f "$dest.part"
    fail "Cactus runtime checksum mismatch for $target"
  fi
  mv "$dest.part" "$dest"
}

# Android build tools may write under the root build folder or android/app/build.
# Pick the newest APK so a stale file never gets installed.
pick_apk() {
  local best="" candidate
  for candidate in \
    "build/app/outputs/flutter-apk/app-none-${mode}.apk" \
    "android/app/build/outputs/flutter-apk/app-none-${mode}.apk" \
    "build/app/outputs/apk/none/${mode}/app-none-${mode}.apk" \
    "android/app/build/outputs/apk/none/${mode}/app-none-${mode}.apk" \
    "build/app/outputs/flutter-apk/app-${mode}.apk" \
    "android/app/build/outputs/flutter-apk/app-${mode}.apk" \
    "build/app/outputs/apk/${mode}/app-${mode}.apk" \
    "android/app/build/outputs/apk/${mode}/app-${mode}.apk"; do
    [ -f "$candidate" ] || continue
    if [ -z "$best" ] || [ "$candidate" -nt "$best" ]; then
      best="$candidate"
    fi
  done
  printf '%s\n' "$best"
}

# ---- Build and install the app ----
if [ "$platform" = "ios" ]; then
  export FLUTTER_SWIFT_PACKAGE_MANAGER=false
  echo "Preparing iOS dependencies for $device_label (iOS $ios_os_version)..."
  ensure_cactus_lib "ios-arm64" "af29815a0518dfe1ec792dfc99fcadc8dc64eb2ba7d2648648f58b8d5d6324a4"
  ensure_cactus_lib "ios-sim-arm64" "4c1603c6a692ff7de41a3e62ba28ea0b8ba67f04f79132b53c891f4971606259"
  flutter pub get >/dev/null
  app_path="build/ios/iphoneos/Runner.app"
  if [ "$skip_install" -eq 0 ]; then
    if [ "$skip_build" -eq 0 ]; then
      echo "Building release iOS app for $device_label..."
      if [ -n "$ios_team" ]; then
        FLUTTER_XCODE_DEVELOPMENT_TEAM="$ios_team" \
          FLUTTER_XCODE_CODE_SIGN_STYLE=Automatic \
          flutter build ios --release
      else
        fail "iOS install needs your Apple team ID. Run again with --team YOUR_TEAM_ID (10 characters)."
      fi
    fi
    [ -d "$app_path" ] ||
      fail "iOS app not found at $app_path. Build without --skip-build, or pass --skip-build after a build."
    echo "Installing $app_path on $device_label..."
    xcrun devicectl device install app --device "$serial" "$app_path" ||
      fail "iOS install failed. Check signing, unlock the iPhone, and trust this Mac."
  else
    echo "Skipping app install; copying models only."
  fi
  # Launch once so the app creates Library/Application Support/models/stt.
  xcrun devicectl device process launch --device "$serial" \
    --terminate-existing "$bundle_id" >/dev/null 2>&1 || true
  sleep 3
  remote_llm_dir="Library/Application Support/models"
  remote_stt_dir="$remote_llm_dir/stt"
else
  if [ "$skip_install" -eq 0 ]; then
    ensure_cactus_lib "android-arm64" "c46f6455475f7af2c03490ad4f2723f5fe928c90096e1b23aaec4b00493b59ea"
    command -v flutter >/dev/null 2>&1 || fail "flutter not found in PATH"
    if [ -n "$apk" ]; then
      [ -f "$apk" ] || fail "APK not found: $apk"
    elif [ "$skip_build" -eq 0 ]; then
      echo "Building $mode APK for arm64..."
      if [ "$mode" = "release" ]; then
        flutter build apk --release --flavor none --target-platform android-arm64
      else
        flutter build apk --debug --flavor none --target-platform android-arm64
      fi
      apk="$(pick_apk)"
    else
      apk="$(pick_apk)"
    fi
    [ -n "$apk" ] && [ -f "$apk" ] ||
      fail "APK not found. Build without --skip-build, or pass --apk PATH."
    echo "Installing $apk on $device_label..."
    adb -s "$serial" install -r "$apk" >/dev/null || fail "APK install failed"
  else
    echo "Skipping APK install; pushing models only."
  fi
  remote_llm_dir="/sdcard/Android/data/$package/files/models"
  remote_stt_dir="$remote_llm_dir/stt"
fi

# ---- Model cache ----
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

download_file() {
  url="$1"
  dest="$2"
  expected="$3"
  label="$4"
  part="$dest.part"
  if [ -f "$dest" ] && [ "$(file_size "$dest" 2>/dev/null || echo 0)" -eq "$expected" ]; then
    echo "Using cached $label"
    return
  fi
  rm -f "$dest"
  echo "Downloading $label..."
  echo "Cache folder: $cache_dir"
  if ! curl -L --fail --retry 5 --retry-delay 2 -C - -o "$part" "$url"; then
    echo "Resume failed; trying from the start..." >&2
    rm -f "$part"
    curl -L --fail --retry 5 --retry-delay 2 -o "$part" "$url" ||
      fail "download failed for $label"
  fi
  got="$(file_size "$part" 2>/dev/null || echo 0)"
  if [ "$got" -ne "$expected" ]; then
    echo "Download incomplete for $label ($got / $expected bytes)." >&2
    echo "Re-run the script to resume." >&2
    exit 1
  fi
  mv "$part" "$dest"
}

ios_copy_file() {
  src="$1"
  dest="$2"
  if ! xcrun devicectl device copy to --device "$serial" \
    --domain-type appDataContainer --domain-identifier "$bundle_id" \
    --source "$src" --destination "$dest" >/dev/null; then
    fail "could not copy $(basename "$src") to the iPhone. Keep the iPhone unlocked, open the app once, and try again."
  fi
}

ios_copy_dir() {
  src="$1"
  dest="$2"
  if ! xcrun devicectl device copy to --device "$serial" \
    --domain-type appDataContainer --domain-identifier "$bundle_id" \
    --source "$src" --destination "$dest" \
    --remove-existing-content true >/dev/null; then
    fail "could not copy $(basename "$src") to the iPhone. Keep the iPhone unlocked, open the app once, and try again."
  fi
}

# ---- Push local LLM ----
if [ -n "$MODEL_FILE" ]; then
  model_path="$cache_dir/$MODEL_FILE"
  download_file \
    "https://huggingface.co/$MODEL_REPO/resolve/main/$MODEL_FILE" \
    "$model_path" "$MODEL_BYTES" "$llm_label"
  if [ "$platform" = "ios" ]; then
    echo "Copying $MODEL_FILE to the iPhone..."
    ios_copy_file "$model_path" "$remote_llm_dir/$MODEL_FILE"
  else
    echo "Preparing LLM folder on phone: $remote_llm_dir"
    adb -s "$serial" shell mkdir -p "$remote_llm_dir" || fail "could not create the phone's LLM folder"
    adb -s "$serial" shell chmod 0777 "$remote_llm_dir" >/dev/null 2>&1 || true
    for old_file in Qwen3-0.6B-Q4_K_M.gguf Qwen3-1.7B-Q4_K_M.gguf Qwen3-4B-Hindi-v2.Q4_K_M.gguf; do
      [ "$old_file" = "$MODEL_FILE" ] && continue
      adb -s "$serial" shell rm -f "$remote_llm_dir/$old_file" >/dev/null 2>&1 || true
    done
    echo "Pushing $MODEL_FILE to phone..."
    adb -s "$serial" push "$model_path" "$remote_llm_dir/$MODEL_FILE" >/dev/null || fail "model push failed"
    adb -s "$serial" shell chmod 0666 "$remote_llm_dir/$MODEL_FILE" >/dev/null 2>&1 || true
    remote_size="$(adb -s "$serial" shell "wc -c < '$remote_llm_dir/$MODEL_FILE'" 2>/dev/null | tr -d '\r ')"
    case "$remote_size" in
      ''|*[!0-9]*) echo "Warning: could not verify the LLM size on the phone." >&2 ;;
      *)
        if [ "$remote_size" -ne "$MODEL_BYTES" ]; then
          fail "LLM model on phone is incomplete ($remote_size / $MODEL_BYTES bytes). Check free storage and run again."
        fi
        ;;
    esac
  fi
fi

# ---- Push AksharSTT (primary) ----
if [ -n "$AKSHAR_FILE" ]; then
  akshar_path="$cache_dir/$AKSHAR_FILE"
  download_file "$AKSHAR_URL" "$akshar_path" "$AKSHAR_BYTES" "$AKSHAR_LABEL"
  if [ "$platform" = "ios" ]; then
    echo "Copying $AKSHAR_FILE to the iPhone..."
    ios_copy_file "$akshar_path" "$remote_stt_dir/$AKSHAR_FILE"
  else
    echo "Preparing speech model folder on phone: $remote_stt_dir"
    adb -s "$serial" shell mkdir -p "$remote_stt_dir" || fail "could not create the speech model folder"
    adb -s "$serial" shell chmod 0777 "$remote_stt_dir" >/dev/null 2>&1 || true
    # Clean up old Vosk model folders if present.
    for old_dir in vosk-model-small-hi-0.22 vosk-model-small-en-in-0.4; do
      adb -s "$serial" shell rm -rf "$remote_stt_dir/$old_dir" >/dev/null 2>&1 || true
    done
    echo "Pushing $AKSHAR_FILE to phone..."
    adb -s "$serial" push "$akshar_path" "$remote_stt_dir/$AKSHAR_FILE" >/dev/null ||
      fail "AksharSTT model push failed"
    adb -s "$serial" shell chmod 0666 "$remote_stt_dir/$AKSHAR_FILE" >/dev/null 2>&1 || true
    remote_size="$(adb -s "$serial" shell "wc -c < '$remote_stt_dir/$AKSHAR_FILE'" 2>/dev/null | tr -d '\r ')"
    case "$remote_size" in
      ''|*[!0-9]*) echo "Warning: could not verify the AksharSTT model size." >&2 ;;
      *)
        if [ "$remote_size" -ne "$AKSHAR_BYTES" ]; then
          fail "AksharSTT model on phone is incomplete ($remote_size / $AKSHAR_BYTES bytes)."
        fi
        ;;
    esac
  fi
fi

# ---- Push Whisper.cpp (fallback) ----
if [ -n "$WHISPER_FILE" ]; then
  whisper_path="$cache_dir/$WHISPER_FILE"
  download_file "$WHISPER_URL" "$whisper_path" "$WHISPER_BYTES" "$WHISPER_LABEL"
  if [ "$platform" = "ios" ]; then
    echo "Copying $WHISPER_FILE to the iPhone..."
    ios_copy_file "$whisper_path" "$remote_stt_dir/$WHISPER_FILE"
  else
    echo "Preparing speech model folder on phone: $remote_stt_dir"
    adb -s "$serial" shell mkdir -p "$remote_stt_dir" || fail "could not create the speech model folder"
    adb -s "$serial" shell chmod 0777 "$remote_stt_dir" >/dev/null 2>&1 || true
    echo "Pushing $WHISPER_FILE to phone..."
    adb -s "$serial" push "$whisper_path" "$remote_stt_dir/$WHISPER_FILE" >/dev/null ||
      fail "Whisper model push failed"
    adb -s "$serial" shell chmod 0666 "$remote_stt_dir/$WHISPER_FILE" >/dev/null 2>&1 || true
    remote_size="$(adb -s "$serial" shell "wc -c < '$remote_stt_dir/$WHISPER_FILE'" 2>/dev/null | tr -d '\r ')"
    case "$remote_size" in
      ''|*[!0-9]*) echo "Warning: could not verify the Whisper model size." >&2 ;;
      *)
        if [ "$remote_size" -ne "$WHISPER_BYTES" ]; then
          fail "Whisper model on phone is incomplete ($remote_size / $WHISPER_BYTES bytes)."
        fi
        ;;
    esac
  fi
fi

if [ "$platform" = "ios" ]; then
  model_location="$remote_llm_dir and $remote_stt_dir (inside the app data container)"
else
  model_location="$remote_llm_dir and $remote_stt_dir"
fi

cat <<EOF

Done.
Device:  $device_label - $device_detail
LLM:     ${MODEL_FILE:-none}  (${llm_label:-none})
Akshar:  ${AKSHAR_FILE:-none}  (${AKSHAR_LABEL:-none})
Whisper: ${WHISPER_FILE:-none}  (${WHISPER_LABEL:-none})
Models:  $model_location

The app uses the LLM for intent fallback when Qwen is needed. It tries
AksharSTT first for speech, then Whisper.cpp as fallback. If no speech model
is available, the raw voice note is queued in encrypted local storage on the
phone.
EOF
