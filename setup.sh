#!/usr/bin/env bash
# One-time project initialisation. Works on Ubuntu and macOS.
# Usage: ./setup.sh [org-id]      e.g. ./setup.sh com.yourname
set -euo pipefail
cd "$(dirname "$0")"
ORG="${1:-com.anmolkhatiwada}"

echo "==> Generating android/ and ios/ (app id: $ORG.personal_life_manager)"
flutter create --platforms=android,ios --org "$ORG" \
  --project-name personal_life_manager --no-pub .

echo "==> Adding packages"
flutter pub add flutter_riverpod go_router \
  drift sqlite3 path_provider path \
  flutter_secure_storage local_auth cryptography \
  flutter_local_notifications timezone flutter_timezone \
  google_mlkit_text_recognition image_picker device_info_plus \
  record ffi sherpa_onnx whisper_ggml \
  uuid intl connectivity_plus fl_chart share_plus
flutter pub add dev:drift_dev dev:build_runner

echo "==> Applying Android and iOS settings"
dart run tool/configure_platforms.dart

echo "==> Generating database code"
dart run build_runner build

echo "==> Checking"
flutter analyze || echo "!! analyze reported issues - see above"
flutter test

echo
echo "Done. Plug in your Android phone and run:  flutter run"
