# Personal Life Manager: progress

Last updated: 29 Dec 2026

## How to keep this file

Update it in the same commit as the work it describes.

1. Change the item's status.
2. Add a dated line to the log, newest first.
3. Recount the summary table.

| Mark | Meaning |
|---|---|
| ✅ | Done: built and checked. The note says how it was checked. |
| 🟡 | Partly written, or written but not yet checked. |
| ⬜ | Not started. |

Percentages count items, not effort. The unstarted items are often the harder ones (voice, sync, AI), so real remaining work is larger than the numbers suggest.

## Summary

| Area | ✅ | 🟡 | ⬜ | Items | Done |
|---|---|---|---|---|---|
| Foundation | 2 | 6 | 1 | 9 | 22% |
| Daily journal | 0 | 1 | 4 | 5 | 0% |
| Voice and intent | 2 | 2 | 1 | 5 | 40% |
| Ledger, reminders, vault | 1 | 6 | 4 | 11 | 9% |
| Decisions | 1 | 0 | 4 | 5 | 20% |
| Sync and backend | 0 | 1 | 4 | 5 | 0% |
| Release checks | 0 | 0 | 4 | 4 | 0% |
| **MVP total** | **6** | **16** | **22** | **44** | **14%** |

**Current state:** Khata, local parsing, contact grouping with manual edits, and the offline Qwen fallback are written. `tool/install_android.sh` now builds the release APK, installs it on the 6 GB Android 15 phone (SM-M146B), and pushes the cached Qwen3 1.7B model over USB. The app reads Android/iOS version, RAM, and CPU ABI; the RAM unit bug (MB read as bytes) is fixed, and release lint is disabled for the `image_picker_android` AGP crash. Local parsing and the Qwen prompt now cover digit, decimal, and word money amounts (`100`, `12.5`, `sau`, `do sau`, `three hundred`, `sabah sau` as ₹125). `flutter analyze` and all 10 tests pass. The app has not been opened on the phone yet, so AI answers, editable capture, and the double-save guard still need a phone check. The iOS target is 16.4; no iOS build or model helper has run yet.

**Next milestone:** open the installed app on SM-M146B and test AI answers, editable capture, and the duplicate-save guard. Then build iOS on a Mac.

## MVP (Phase 1, months 1 to 3)

### Foundation
| | Item | Note |
|---|---|---|
| ✅ | Feature-first folder structure | Present in the project |
| 🟡 | `setup.sh` (packages, platforms, code generation) | Not yet run |
| 🟡 | Android and iOS permissions and settings | Patcher tried on Flutter 3.50.4 templates only. Android `largeHeap` added; iOS target raised to 16.4 for llamadart, not built |
| ✅ | First run on an Android phone | Ran; reported slow 4B model, 6 GB crash and double-save bug. Release APK with 1.7B installed again on SM-M146B; fixes need an in-app re-test |
| ⬜ | First run on an iPhone | Needs the Mac |
| 🟡 | Navigation and theme | Written, not fully checked |
| 🟡 | Encrypted database, 6 tables | Written and opened on Android phone; contact migration needs a full check |
| 🟡 | App lock (PIN, biometric) | Service written, not connected, no app PIN |
| 🟡 | Languages: Hindi, Hinglish, English | Starter strings, no loader |

### Daily journal
| | Item | Note |
|---|---|---|
| 🟡 | Voice recording | Recorder class only |
| ⬜ | Extract events, good deeds, mood, tomorrow's plan | |
| ⬜ | Next-day to-do cards | |
| ⬜ | Daily timeline | |
| ⬜ | Weekly and monthly insights | |

### Voice and intent
| | Item | Note |
|---|---|---|
| ⬜ | Offline speech to text | Interface only |
| ✅ | Rule-based intent parser, first version | Logic tests in plain Dart. Now covers more Hindi/Hinglish/English words, number words, fractions and Devanagari digits |
| 🟡 | Confirmation card before saving | Typed input with editable person, amount, type and note. Riverpod save guard passes analyze/tests; not re-run on phone |
| ✅ | Load and unload heavy models | Logic test in plain Dart; model now unloads after idle time and when capture closes |
| 🟡 | On-device GGUF intent fallback | App picks a local model from Android/iOS version and RAM: 0.6B for 2 to 4 GB phones, 1.7B for 6 GB, 4B optional. Release APK and cached Qwen3 1.7B model installed on SM-M146B via the Android helper; MB-to-bytes RAM bug fixed. Analyze and 10 logic tests pass; AI not opened/tested on phone |

### Ledger, reminders, vault
| | Item | Note |
|---|---|---|
| ✅ | Money stored and formatted as paise | Logic tests in plain Dart |
| 🟡 | Save and list ledger entries | Used on Android phone; capture save now uses a Riverpod double-tap guard, not re-tested on phone |
| 🟡 | Green/red cards with totals per contact | Grouped contact list with net balance written; analyze/tests pass, UI not viewed |
| 🟡 | Edit and delete ledger entries, set balance by hand | Contact detail screen and repository written; in-memory Drift test passed earlier, not run on phone |
| ⬜ | WhatsApp Udhaar card | |
| 🟡 | Local alarms | Service written, not connected |
| ⬜ | Voice-created and recurring reminders | |
| ⬜ | Camera scanner | |
| 🟡 | On-device OCR | Service written, not connected. Hindi does not work on iOS |
| 🟡 | Encrypted document storage | Cipher written, no vault yet |
| ⬜ | Document tagging and search | |

### Decisions
| | Item | Note |
|---|---|---|
| ✅ | Weighted score math | Logic tests in plain Dart |
| ⬜ | Scorecard screen with sliders | |
| ⬜ | Guided clarifying questions | |
| ⬜ | 10-10-10 and 1/5-year view | |
| ⬜ | Blind-spot and risk flags | |

### Sync and backend
| | Item | Note |
|---|---|---|
| 🟡 | Queue local changes | Ledger inserts only |
| ⬜ | Sync worker and conflict handling | |
| ⬜ | Backend APIs and OTP login | |
| ⬜ | Encrypted cloud backup | |
| ⬜ | Cloud transcription and AI | |

### Release checks
| | Item | Note |
|---|---|---|
| ⬜ | Airplane mode test | |
| ⬜ | Alarms survive reboot | |
| ⬜ | No duplicates on flaky network | Double-tap save guard written; network and phone re-test pending |
| ⬜ | 2 to 3 GB RAM test | 6 GB phone crashed with 4B model; 1.7B default needs a re-test |

## Phase 2 (months 4 to 6, not counted above)

All ⬜: Marathi, Gujarati, Tamil, Telugu; family shared space; SMS parsing; natural language search; decision journal check-ins; couple alignment; domain playbooks; PDF decision memo.

## Open decisions

- Hindi OCR on iOS: PP-OCR, or a native ML Kit bridge?
- Accept voice packs of about 140 MB instead of 40 to 75 MB?
- Confirm answer speed and memory use of Qwen3 1.7B on the 6 GB Android phone. Download size is confirmed (~1.1 GB) and the model pushes over USB.

## Log

### 29 Dec 2026
- Added word-based money parsing for Hinglish, Hindi, and English amounts (`sau`, `do sau`, `three hundred`, `sabah sau` = ₹125, fraction forms, and mixed forms like `2 hazaar paanch sau`) alongside digits and decimals (`100`, `1500`, `12.5`). Updated the Qwen prompt with the same amount examples.
- Fixed the Android/iOS RAM check: `device_info_plus` returns RAM in MB, and the app now converts it to bytes. The 6 GB phone now selects Qwen3 1.7B instead of reporting no compatible model.
- Fixed the release build failure from the `image_picker_android` lint crash by disabling release-build lint in `android/app/build.gradle.kts`.
- Ran `./tool/install_android.sh` on SM-M146B (Android 15, 5.3 GiB RAM): release APK built (213.6 MB), installed, and the cached Qwen3 1.7B model pushed over USB.
- `flutter test` passed: 10 tests. `flutter analyze` had no errors or new warnings, only existing Material deprecation notices. The app was not opened on the phone, so AI answer speed and UI behavior are not tested yet.

### 28 Dec 2026
- Expanded local parsing for more Hindi, Hinglish, and English messages, including number words, fractions, Devanagari digits, and contact names.
- Added stable contact IDs and grouped Khata entries by contact. Added a contact detail screen to add, edit, delete, and set balances by hand.
- Added the offline Qwen GGUF fallback. Switched the default model to Qwen3 1.7B Q4_K_M (~1.1 GB); kept the 4B Hindi model as an optional config.
- Removed in-app model download. Added `tool/install_android.sh`: it checks Android version, RAM, and CPU ABI, selects Qwen3 0.6B for 2 to 4 GB phones or 1.7B for 6 GB phones, downloads once on the computer, installs the APK, and pushes the model over USB. Later runs reuse the computer cache.
- Added `device_info_plus` and shared Android/iOS compatibility checks. The app loads only a compatible local model (Android API 24+ and arm64; iOS 16.4+).
- Added lower context and reply limits, 4-thread cap, mmap, idle unload, and Android `largeHeap`.
- Added editable capture fields and a Riverpod `CaptureController` to block double saves.
- Raised the iOS deployment target from 15.0 to 16.4 for `llamadart`; iOS build still needs macOS.
- `flutter analyze` found no errors or new warnings. All 8 tests passed. The helper was checked against a fake adb device only; not run on a real phone yet.

### 26 Dec 2026
- Created the scaffold, database tables, starter services, ledger screen and typed capture.
- Wrote `setup.sh`, `README.md` and `docs/MODELS.md`.
- 7 logic tests passed in plain Dart. The app was not compiled, because Flutter's downloads were blocked in the workspace.
- Added this progress file.
