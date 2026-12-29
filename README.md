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

To try it: tap the mic and speak `Ramesh ko 1500 diye`, or tap "Type instead". Save, then open the Khata tab.

### Build and install from one script

The project has one install helper for Android and iOS:

```bash
./tool/install.sh
```

On Linux, it installs to a connected Android phone. On a Mac, it prefers a connected Android phone; use `--ios` for an iPhone.

Build and install order:

1. Connect and unlock the phone.
2. Run `flutter pub get` (the script does this for iOS; Android build does it too).
3. Build the app.
4. Install the app on the phone.
5. Download missing models on the computer, then copy them to the phone.
6. Launch the app once on iPhone so the model folder exists.

Android:

```bash
./tool/install.sh                         # app + LLM + AksharSTT + Whisper fallback
./tool/install.sh --model auto            # choose LLM by phone RAM
./tool/install.sh --model lite            # Qwen3 0.6B, ~378 MB
./tool/install.sh --model fast            # Qwen3 1.7B, ~1.1 GB
./tool/install.sh --akshar v4             # AksharSTT v4 4-bit, ~29.5 MB
./tool/install.sh --akshar lite           # AksharSTT Lite v4 2-bit, ~20.4 MB
./tool/install.sh --stt tiny              # Whisper tiny Q5_1 fallback, ~31 MB
./tool/install.sh --stt none              # skip Whisper fallback
./tool/install.sh --skip-build            # use an existing APK
```

The Android helper checks the phone's Android version, RAM, and CPU. It installs the APK, then pushes the LLM, Whisper and Vosk models over USB. Models are downloaded once on the computer and reused from the cache.

iOS (on a Mac):

1. Install Xcode and CocoaPods (`brew install cocoapods`).
2. Sign into Xcode with your Apple ID (`Xcode > Settings > Accounts`).
3. Connect the iPhone, tap Trust, and turn on Developer Mode.
4. Run the helper with your 10-character team ID:

```bash
./tool/install.sh --ios --team YOUR_TEAM_ID
./tool/install.sh --ios --skip-build --team YOUR_TEAM_ID
```

The iOS path builds with CocoaPods, downloads the Vosk native iOS binaries into the plugin, builds a signed release app, installs it with `devicectl`, launches it once, and copies the LLM, Whisper and Vosk models into the app's `Library/Application Support/models` folder. If the Mac cannot build iOS yet, the script fails with the exact missing step.

The app checks the device OS version and RAM when it starts the AI. It only loads a compatible local model. AksharSTT v4 runs first for speech (Hindi, English, Hinglish), then Whisper.cpp as fallback when AksharSTT is missing or fails. If no speech model is installed, the app queues the raw WAV audio in encrypted local storage.

## State of the scaffold

| Area | State |
|---|---|
| Navigation, theme | Working screens (mostly placeholders) |
| Encrypted database, all 6 tables | Written; ledger is used end to end |
| Ledger entry from text or voice | Written; voice transcription needs a phone check |
| Money, intent rules, scorecard math, model unloading | Written and tested |
| Journal capture and encrypted voice queue | Written; UI and transcription need a phone check |
| OCR, app lock, file encryption | Service classes, not connected to all screens |
| Offline LLM | Qwen fallback written; ledger, reminder, journal and decision prompts are separate |
| Offline speech to text | AksharSTT v4 (Cactus 4.2.2) primary, Whisper.cpp fallback, encrypted queue if models are missing |
| Reminders and alarms | Local parser, repository, reminders screen and notification alarms written; phone check pending |
| Sync | Not started |
| `assets/i18n` | Starter strings, no loader yet |

## Suggested order of work

1. Confirm the database opens on your phone.
2. Test journal voice capture with Whisper and Vosk models on the phone.
3. Reminders: test alarms on the phone after a reboot.
4. Vault: camera, OCR, `VaultCipher`.
5. Scorecard UI.
6. Sync and cloud AI last.

## Blueprint points to settle

- **Hindi OCR on iOS:** the ML Kit Flutter plugin reads Latin only there.
- **iOS 16.4:** on-device LLM runtime `llamadart` needs 16.4 or later.
- **Voice pack of 40 to 75 MB:** better Hindi models are about 140 to 150 MB each.
- **APK under 35 MB:** native OCR, speech and database libraries make this tight. Measure with `flutter build apk --analyze-size --target-platform android-arm64`.
- **"Zero-knowledge":** cloud transcription and LLM calls send readable content to a server. Ask for consent and word the claim accordingly.

Model choices are in `docs/MODELS.md`.
