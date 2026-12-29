# Personal Life Manager

Offline-first Flutter app for Android and iOS.

## First run (Ubuntu + Android phone)

1. Enable USB debugging on the phone and connect it.
2. From this folder, with internet on:

```bash
./setup.sh com.yourname   # app id prefix; pick it now, changing it later is tedious
flutter run
```

The Chrome and Linux toolchain errors in `flutter doctor` do not matter for this app.

To try it: tap the mic, type `Ramesh ko 1500 diye`, save, open the Khata tab.

### Install the offline AI model (Android)

The app does not download models inside the app. Connect the phone, then run:

```bash
./tool/install_android.sh
```

The script checks the phone's Android version, RAM, and CPU. It chooses `Qwen3 0.6B` for 2 to 4 GB phones or `Qwen3 1.7B` for 6 GB phones, downloads that model once on the computer, installs the APK, and pushes the model over USB. Later installs reuse the computer cache.

Options:

```bash
./tool/install_android.sh --model auto   # default: choose by phone RAM
./tool/install_android.sh --model lite   # Qwen3 0.6B, ~378 MB
./tool/install_android.sh --model fast   # Qwen3 1.7B, ~1.1 GB
./tool/install_android.sh --skip-build   # use an existing APK
```

The app checks the device OS version and RAM when it starts the AI. It only loads a compatible local model. On iOS, the same check is in the app; the model will need to be bundled or delivered on a Mac later.

## iOS (on the Mac)

1. Install Xcode and Flutter 3.50.4, then copy or clone this project (commit `ios/` to git).
2. Run `flutter pub get` and `dart run build_runner build`.
3. Open `ios/Runner.xcworkspace`, choose your signing team under Signing & Capabilities.
4. Run on a real iPhone. ML Kit may not run on Apple Silicon simulators.

A free Apple ID works for testing, but the install expires after 7 days.

## State of the scaffold

| Area | State |
|---|---|
| Navigation, theme | Working screens (mostly placeholders) |
| Encrypted database, all 6 tables | Written; ledger is used end to end |
| Ledger entry from typed text | Written |
| Money, intent rules, scorecard math, model unloading | Written and tested |
| Recorder, OCR, notifications, app lock, file encryption | Service classes, not connected to any screen |
| Offline LLM | Qwen fallback written; models installed by the Android helper |
| Speech to text, sync | Interface only or not started |
| `assets/i18n` | Starter strings, no loader yet |

## Suggested order of work

1. Confirm the database opens on your phone.
2. Reminders: connect `NotificationService`, test after a reboot.
3. Vault: camera, OCR, `VaultCipher`.
4. Voice: download a model, implement `SpeechToText` with sherpa-onnx.
5. Scorecard UI, then journal.
6. Sync and cloud AI last.

## Blueprint points to settle

- **Hindi OCR on iOS:** the ML Kit Flutter plugin reads Latin only there.
- **iOS 16.4:** on-device LLM runtime `llamadart` needs 16.4 or later.
- **Voice pack of 40 to 75 MB:** better Hindi models are about 140 to 150 MB each.
- **APK under 35 MB:** native OCR, speech and database libraries make this tight. Measure with `flutter build apk --analyze-size --target-platform android-arm64`.
- **"Zero-knowledge":** cloud transcription and LLM calls send readable content to a server. Ask for consent and word the claim accordingly.

Model choices are in `docs/MODELS.md`.
