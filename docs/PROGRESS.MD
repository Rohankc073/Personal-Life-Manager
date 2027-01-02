# Personal Life Manager: progress

Last updated: 2 Jan 2027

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
| Daily journal | 0 | 5 | 0 | 5 | 0% |
| Voice and intent | 2 | 3 | 0 | 5 | 40% |
| Ledger, reminders, vault | 2 | 7 | 2 | 11 | 18% |
| Decisions | 1 | 4 | 0 | 5 | 20% |
| Sync and backend | 0 | 1 | 4 | 5 | 0% |
| Release checks | 0 | 0 | 4 | 4 | 0% |
| **MVP total** | **7** | **26** | **11** | **44** | **16%** |

**Current state:** Khata, local parsing, contact grouping with manual edits, the offline Qwen fallback, the Daily Journal module, and the Material 3 UI overhaul are written and merged on `main` (`d1858ea`), and **Module C: Faisla (Decision Engine)** is built on `feat/faisla`. The app uses one docked **`Speak anything`** button above the 5-tab `NavigationBar` (`SafeArea(top: false)` so nothing overlaps content or Android navigation keys), with dynamic intent detection inside `CaptureSheet` (`Journal`, `Khata`, `Reminder`, `Faisla`). Khata displays overall and per-contact **solid green (`Lena`) / red (`Dena`) cards**, Reminders and Journal Next-Day use **unified bullet-point lists**, **Vault** has a polished **Coming Soon** page, **Faisla** runs a 4-step offline wizard (`Intake` → `Scorecard` → `Horizon` → `Radar`) with calm option explanations and budget/cost `Money` auto-scoring, and every active screen includes **delete-all and per-item delete** actions. Voice-first capture tries **AksharSTT v4** first (`29.5 MB .cact`), then Whisper.cpp tiny/base fallback, with Roman/Mixed output toggle and encrypted local audio queue. All offline word lists live in `assets/nlp/hi_en.json` (`docs/NLP_LANGUAGE_PACKS.md`). Reminders auto-set **app-owned `alarms_v2` ringing alarms** (external Clock app removed), while journal to-dos and decision check-ins schedule **normal push notifications only**.

**Next milestone:** verify STT engine transparency (`AksharSTT v4` vs `Whisper` fallback badge in `CaptureSheet`), updated UI, and **Faisla** on SM-M146B, then build the remaining offline MVP modules (**Document Vault** with `PP-OCRv5` Devanagari Mobile ONNX / ML Kit, and **App Lock**). After that, test `./tool/install.sh --ios --team TEAM_ID` on a Mac.

## MVP (Phase 1, months 1 to 3)

### Foundation
| | Item | Note |
|---|---|---|
| ✅ | Feature-first folder structure | Present in the project |
| 🟡 | `setup.sh` (packages, platforms, code generation) | Not yet run |
| 🟡 | Android and iOS permissions and settings | Patcher tried on Flutter 3.50.4 templates only. Android `largeHeap` added; iOS target raised to 16.4 for llamadart, not built |
| ✅ | First run on an Android phone | Ran; reported slow 4B model, 6 GB crash and double-save bug. Release APK with 1.7B installed again on SM-M146B; fixes need an in-app re-test |
| ⬜ | First run on an iPhone | Needs the Mac |
| 🟡 | Navigation and theme | Material 3 Slate/Gold/Off-White theme (`NotoSans` + `NotoSansDevanagari`), docked universal `Speak anything` button inside `SafeArea(top: false)`, 5-tab `NavigationBar`, and Vault/Faisla Coming Soon pages merged on `main` (`d1858ea`); 47/47 tests pass, phone re-check pending |
| 🟡 | Encrypted database, 6 tables | Written and opened on Android phone; contact migration needs a full check |
| 🟡 | App lock (PIN, biometric) | Service written, not connected, no app PIN |
| 🟡 | Languages: Hindi, Hinglish, English | Starter strings, no loader |

### Daily journal
| | Item | Note |
|---|---|---|
| 🟡 | Voice recording | Recorder connected to voice-first journal capture; encrypted queue written; phone check pending |
| 🟡 | Extract events, good deeds, mood, tomorrow's plan | Offline rules (`JournalExtractor`) + Qwen3-1.7B JSON fallback (always romanized via `DevanagariRomanizer`); 8/8 valid JSON in live eval, unit tests pass; phone check pending |
| 🟡 | Next-day to-do cards | Atomic same-day merge/reconciliation in `JournalRepository.upsertDayWithPlans`, unified bullet-point list UI with progress bar, clear-all/per-item deletes, and morning **push notifications only** (`journal_todos_v1`, never alarms); phone check pending |
| 🟡 | Daily timeline | Date-scoped SQL streams merging voice journals, ledger entries, vault bills, decisions, and plans per local calendar day with Edit/Delete actions and explicit async states; phone check pending |
| 🟡 | Weekly and monthly insights | Local on-device 7d/30d streak, wins, dominant mood, `fl_chart` mood trend, and completed vs carried-over vs upcoming plans (capped at tomorrow); 35-day simulation & widget tests pass; phone check pending |

### Voice and intent
| | Item | Note |
|---|---|---|
| 🟡 | Offline speech to text | AksharSTT v4 (Cactus 4.2.2 native C bridge + Dart FFI) primary with Whisper.cpp fallback; Roman/Mixed output option with first-launch picker; phone test pending |
| ✅ | Rule-based intent parser, first version | Data-driven via `assets/nlp/hi_en.json` and shared `lib/core/nlp/` engine; covers Hindi, Hinglish, English, word numbers, fractions, and Devanagari digits |
| 🟡 | Confirmation card before saving | Voice-first capture with optional typing, editable ledger fields, journal save, and Riverpod save guard. Analyze/tests pass; not run on phone |
| ✅ | Load and unload heavy models | Logic test in plain Dart; model now unloads after idle time and when capture closes |
| 🟡 | On-device GGUF intent fallback | App picks a local model from Android/iOS version and RAM: 0.6B for 2 to 4 GB phones, 1.7B for 6 GB, 4B optional. Release APK and cached Qwen3 1.7B model installed on SM-M146B via the Android helper; MB-to-bytes RAM bug fixed. Analyze and 10 logic tests pass; AI not opened/tested on phone |

### Ledger, reminders, vault
| | Item | Note |
|---|---|---|
| ✅ | Money stored and formatted as paise | Logic tests in plain Dart |
| 🟡 | Save and list ledger entries | Used on Android phone; capture save now uses a Riverpod double-tap guard, not re-tested on phone |
| 🟡 | Green/red cards with totals per contact | Overall **solid green (`Lena`) / red (`Dena`)** summary cards, net balance strip, and full-color solid green/red per-contact cards with delete-all and per-contact delete (`d05fd98`); widget tests pass, phone re-check pending |
| 🟡 | Edit and delete ledger entries, set balance by hand | Contact detail screen and repository written; in-memory Drift test passed earlier, not run on phone |
| ✅ | WhatsApp Udhaar card | Pure Flutter 360×450 card with Noto Sans + Devanagari fonts, 3 presets, live editor, deterministic high-DPI PNG exporter, and `share_plus` share sheet; 25 tests pass and verified on SM-M146B |
| 🟡 | Local alarms | App-owned `alarms_v2` ringing channel only (`setAlarmClock`, alarm audio stream, full-screen intent, `FLAG_INSISTENT`, `BootReceiver`) + iOS time-sensitive notifications; external Clock app dependency removed for 100% create/edit/complete/delete sync; phone test pending |
| 🟡 | Voice-created and recurring reminders | Data-driven reminder/alarm parser with boilerplate title cleanup, auto-set app-owned alarms on save (no manual alarm button), and Qwen fallback; rows show `· Alarm` vs `· Notification`; phone test pending |
| ⬜ | Camera scanner | |
| 🟡 | On-device OCR | Service written, not connected. Hindi does not work on iOS |
| 🟡 | Encrypted document storage | Cipher written, no vault yet |
| ⬜ | Document tagging and search | |

### Decisions
| | Item | Note |
|---|---|---|
| ✅ | Weighted score math | Logic tests in plain Dart |
| 🟡 | Scorecard screen with sliders | Interactive 0–10 weight & option sliders, custom criteria/options add/remove, optional Budget (₹) & per-option Cost (₹) `Auto-score Money` formula, and calm `Stronger fit` / `Balanced fit` / `Close fit` / `Higher trade-off` explanations in `DecisionFlowScreen` (`feat/faisla`); tests pass, phone check pending |
| 🟡 | Guided clarifying questions | Domain-aware offline `OfflineRuleDecisionAdvisor` (6 domains) generates 5 Hinglish clarifying questions with English subtitles + multi-script `DecisionParser` (comma 3+ options, criteria canonicalization) & Qwen seam; 18-case matrix & tests pass, phone check pending |
| 🟡 | 10-10-10 and 1/5-year view | `HorizonSection` captures `Aaj`, `1 Saal Baad`, `5 Saal Baad`, and `10-10-10 Rule` notes persisted with zero DB migration; tests pass, phone check pending |
| 🟡 | Blind-spot and risk flags | Live radar flags 10 biases/risks (sunk-cost, FOMO, urgency, debt stretch, status-quo, 50%+ tunnel vision, `over_budget`, `thin_buffer`, missing 5yr note, no mitigation) across Devanagari/Romanized/English + worst-case plan & push-only review reminder; tests pass, phone check pending |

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

### 2 Jan 2027
- Built **Module C: Structured Decision-Making Companion (Faisla)** (`lib/features/decision_engine/`) on branch `feat/faisla` with **zero DB schema changes**:
  - **Domain (`decision_models.dart`, `decision_parser.dart`, `decision_advisor.dart`):** Default criteria (`Money`, `Peace of Mind`, `Family Stability`, `Career Growth`, `Time`) + custom add/remove, `DecisionMetadata` persisted inside `decisions.blind_spots_json` (including `budget_available` & `option_costs`, backwards-compatible with legacy lists), optional **`suggestedMoneyScore`** formula (`₹` budget & per-option cost auto-scoring), calm non-judgmental **`evaluateOptions()`** (`Stronger fit` / `Balanced fit` / `Close fit` / `Higher trade-off` with strengths, trade-offs, and INR budget buffer notes — no winner/loser framing), offline Hindi/Hinglish/English dilemma parser + `QwenDecisionLlmParser` seam, 5 domain-specific Hinglish clarifying questions (with English subtitles), and **10-rule Blind-Spot & Risk Radar** (sunk-cost, FOMO, urgency, debt stretch, status-quo, 50%+ tunnel vision, `over_budget`, `thin_buffer`, missing 5-year check, no worst-case plan) with Devanagari pattern support.
  - **Data & Service (`decision_repository.dart`, `decision_service.dart`):** Atomic Drift CRUD, `sync_queue` `UPSERT`/`DELETE` records, `deleteDecision` & `deleteAllDecisions`, and optional follow-up check-in **push notifications only (`isAlarm: false`)**.
  - **UI (`decision_screen.dart`, `decision_flow_screen.dart`, `widgets/`):** Replaced Coming Soon with saved decisions list (`All`/`Open`/`Decided` filter chips, `+ New Faisla`, `Stronger fit:`/`Selected:` & high-risk badges, delete-all & per-item delete), 4-step guided wizard (`Intake` → `Scorecard` → `Horizon` → `Radar`) with quick **`Add "Wait & review"`** / **`Add "Hybrid / small test"`** chips, **`Auto-score Money`** button, and **`Open in Faisla`** handoff from `CaptureSheet`.
  - **Multi-script evaluation & fixes (18 cases: 6 categories × Devanagari / Romanized / English):**
    - Fixed comma-separated 3+ option parsing (`A, B, or/ya/या C`), Devanagari tail-noise stripping (`चाहिए`), scoped trailing `for ...` trimming (`"Pay for a gym trainer"` preserved), AI criteria canonicalization (keeping custom 1–2 word criteria like `Health`/`Freedom` distinct), Devanagari bias regexes, and `घर`/`ghar`/`home`/`paisa`/`abhi` false-positives.
    - Added **57 Devanagari loanword/everyday mappings** to `assets/nlp/hi_en.json` (`romanizerLexicon`) and a 3-option example to `IntentPrompts.decision` (`5a0d1df`).
    - **Before → After:** Offline options `11/18 → 18/18`, domain `14/18 → 17/18`, biases `12/17 → 17/17`; live `Qwen3-1.7B` Devanagari parsing **`6/6`** clean (fixed `"debt"` hallucination for FD and dropped 3rd car option, zero duplicate criteria).
  - **Verification:** `flutter analyze --no-fatal-infos` (0 errors, 0 warnings; 28 pre-existing Material deprecation infos) and `flutter test` (**59/59 passed**). Phone test on SM-M146B pending.

### 1 Jan 2027
- **Complete Material 3 UI overhaul (`feat/UI-scaffold`, merged to `main` via PR #4 `d1858ea`):**
  - `d157075` — Refreshed `AppTheme` (Slate/Gold/Off-White Material 3 with bundled `NotoSans` + `NotoSansDevanagari` fallback), added shared `EmptyStateView`, `ComingSoonView`, `StatusPill`, and `showDeleteConfirmDialog` (`lib/shared/widgets/app_components.dart`), upgraded `CaptureSheet` (large circular mic, Roman/Mixed `SegmentedButton`, dynamic `Detected:` intent pill), added **Faisla** Coming Soon page, and moved the single universal **`Speak anything`** button into a docked `SafeArea(top: false)` footer right above the 5-tab `NavigationBar` so it never overlaps content or Android navigation keys.
  - `d05fd98` — Added **Vault** Coming Soon page, pushed `ContactDetailScreen` on `rootNavigator: true`, converted overall and per-contact Khata cards to **solid green (`Lena`) / red (`Dena`)** cards with white text, and added `LedgerRepository.deleteContact` + `deleteAll` with confirmation UI.
  - `f81c403` — Polished `JournalScreen` (date bar with `Today` pill, hero journal card with 5-dot energy meter and bullet sections for Events/Wins/Tomorrow's plan, unified `Next-Day To-Do List` bullet card with progress bar), refined `JournalInsightsTab` (`fl_chart` Slate/Gold gradient), added `SafeArea(top: false)` to `JournalEntrySheet`, and added `deleteAllJournals` + Timeline delete buttons.
  - `0529285` — Redesigned `RemindersScreen` as one unified **`All Tasks & Alarms`** bullet-point list card with active/done progress bar, `Alarm` / `Notification` / `Repeat` / `Overdue` pills, and `ReminderService.deleteAll()` cancelling all scheduled OS alarms and notifications.
  - `5e6f4be` — Added `test/ui_scaffold_test.dart` covering solid green/red Khata cards, unified bullet-point list, Vault/Faisla Coming Soon pages, `MicFab`, and atomic `deleteContact`/`deleteAll` across Khata, Reminders, and Journals; added `journalEntriesProvider` override in `test/daily_journal_test.dart`.
  - **Verification:** `flutter analyze --no-fatal-infos` (0 errors, 0 warnings; 23 pre-existing Material deprecation infos) and `flutter test` (**47/47 passed**).
- **Researched Document Vault OCR models (no code changes):** Recommended dedicated OCR + existing `Qwen3-1.7B` over heavy/hallucinating VLMs (`PaddleOCR-VL` ~1.2–1.5 GB, `Gemma 4 E2B` ~3.2–3.4 GB GGUF). **`PP-OCRv5` Devanagari Mobile ONNX** (~4.6 MB det + ~7.6 MB rec = **~12.2 MB**) via `flutter_onnxruntime` is the best cross-platform Hindi/Marathi/Nepali option; existing ML Kit v2 is fastest to ship on Android first.
- **Benchmarked 5 local GGUF reasoning models (no code changes):** Ran 13 JSON tasks (Ledger, Reminder, Journal, Decision) + 1 Hinglish reasoning prompt under `llamadart 0.38.0` (`CPU`, 4 threads, `ctx=1024`, `temp=0`).
  - **2 GB RAM tier:** Kept **`Qwen3-0.6B`** (`378 MB`, `+690 MB` RSS, `27/34 = 79.4%`, `1.00s` avg) over `Qwen3.5-0.8B` (`508 MB`, `+743 MB`, `25/34 = 73.5%`, `2.76s` avg, broken Hinglish).
  - **4–6 GB RAM tier:** Kept **`Qwen3-1.7B`** (`1056 MB`, `+1850 MB` RSS, `31/34 = 91.2%`, `2.43s` avg) over `Qwen3.5-2B` (`1222 MB`, `+1757 MB`, `32/34 = 94.1%`, `6.62s` avg, misparsed `raat 9 baje` → `23:00` and hallucinated car appreciation) and `Bharat-Tiny-LLM-v4` (produced identical JSON outputs on all 13/13 tasks to stock `Qwen3.5-2B`).

### 31 Dec 2026
- **Removed Clock app dependency & split alarm vs. notification channels** (`fa8ea97`, `f161908`, `9669e8f`, merged to `main` via PR #3 `0a6d7db`):
  - Deleted `lib/core/notifications/clock_alarm_service.dart`, removed `clock_alarm` `MethodChannel` / `ACTION_SET_ALARM` from `MainActivity.kt`, and dropped `com.android.alarm.permission.SET_ALARM` + `<queries>` intent from `AndroidManifest.xml`.
  - Split `NotificationService` into two Android channels: **`alarms_v2`** (ringing alarms with `setAlarmClock`, `AudioAttributesUsage.alarm`, `fullScreenIntent`, `FLAG_INSISTENT`) for reminders, and **`journal_todos_v1`** (normal push notifications with `AudioAttributesUsage.notification`, no full-screen intent or insistent flag, `exactAllowWhileIdle`/`inexactAllowWhileIdle`, iOS `InterruptionLevel.active`) for journal to-dos.
  - Updated `ReminderService` (`create`, `update`, `setCompleted`) so non-journal reminders **auto-set app-owned alarms** on save (no manual alarm logo click needed) and stay 100% synced on edit/complete/delete, while `sourceType == 'journal'` always stays push-notification-only. Removed manual alarm icon buttons from `RemindersScreen` and `_NextDayPlannerTab`; renamed journal toggle/labels to *Morning notification* (`scheduleMorningNotification`, default `true`).
  - Updated & expanded `test/daily_journal_test.dart` to verify reminder alarm vs. journal notification behavior across create/update/complete/delete.
  - **Verification:** `0` leftover Clock app refs, `flutter analyze --no-fatal-infos` (0 errors, 0 warnings; 21 pre-existing Material deprecation infos), `flutter test` (**42/42 passed**), rebuilt `arm64` release APK (`287.7 MB`), and installed on **SM-M146B** (`RZCW703WRFK`) with `Qwen3-1.7B-Q4_K_M.gguf`, `akshar-v4.cact`, and `ggml-base-q5_1.bin` verified present on device.
- Completed the **Daily Journal module** (`lib/features/daily_journal/`) with zero DB schema changes:
  - **Structured extraction:** Added `JournalExtractor` (offline Hindi/Hinglish/English rules with boundary regexes fixing `nikal`/`अंकल` and English `"the"` false positives) and `QwenJournalLlmExtractor` seam. Updated `IntentPrompts.journal` (dropped `raw_transcript` echo, raised `maxTokens` to `256`, removed unsupported `minimum`/`maximum` bounds on nullable `energy`, clamped `1..5` in `parseJournalJson`) and ensured `QwenIntentFallback.generateJson()` always romanizes input via `DevanagariRomanizer`.
  - **Same-day merging & To-Do reconciliation:** Implemented atomic `JournalRepository.upsertDayWithPlans()` and `deleteWithLinkedTasks()` (plus `JournalService` scheduling/cancellation). Multiple entries on the same day merge into one canonical row (append transcript with `\n\n`, deduplicate events/wins/plans, update mood/energy to latest non-null values, preserve `isCompleted` on existing linked tasks, fold any legacy duplicate rows). Edit mode (`replaceExisting: true`) replaces fields and soft-deletes + cancels notifications for removed plans. `sync_queue` `UPSERT` payloads now include `entry_date`.
  - **Timeline, Planner & Insights UI:** Replaced full-table Dart filters with date-scoped SQL streams, surfaced explicit `AsyncLoading`/`AsyncError`/`AsyncData` states on `unifiedTimelineProvider` and `journalInsightsProvider`, added Edit/Delete (with confirm dialog) on journal timeline cards, `JournalEntrySheet` (rules/Qwen parse, stale-text guard, morning notification time picker), and `JournalInsightsTab` (7d/30d toggle, `Days` stat, accessible `fl_chart` mood trend). Capped upcoming plans window at `today + 1`.
  - **Capture integration:** Wired structured journal preview (mood chips, wins, tomorrow plans, morning notification switch, `Ask Qwen AI`) into `CaptureSheet` / `CaptureController` with merge/add/remove SnackBar feedback. Added optional `sourceId` parameter to `ReminderService.create(...)`.
  - **Verification:** `flutter analyze --no-fatal-infos` (0 errors, 0 warnings; 20 pre-existing Material deprecation infos) and `flutter test` (**41/41 passed** including extractor regressions, in-memory Drift merge/reconciliation/SQL isolation tests, and widget tests).
  - Added `/.agents/` to `.gitignore` so local agent skills stay untracked.

### 30 Dec 2026
- Built offline **WhatsApp Udhaar card** module (`lib/features/ledger_khata/udhaar_card/`): bundled `NotoSans` + `NotoSansDevanagari` fonts, pure 360×450 card widget with 3 theme presets (`politeReminder`, `overdue`, `settledReceipt`), overflow-safe layout, isolated Riverpod live editor, deterministic hashed PNG export pipeline (`debugNeedsPaint` guard, `2×`/`3×` DPI cap, atomic `.part` write, stale cleanup, `share_plus` `ShareParams`), and Khata contact detail integration. Verified with unit/widget tests (`25/25 passed`) and live run on SM-M146B.
- Added **Roman (Hinglish) STT output option** (`lib/core/voice/devanagari_romanizer.dart`) alongside AksharSTT's native `mixed` (Devanagari + English) output, since AksharSTT Phase 5's text layer is not released yet. Added persistent preference (`lib/core/voice/stt_preferences.dart`), a **first-launch picker dialog** (`lib/shared/widgets/stt_script_picker.dart`), and a live Roman/Mixed toggle inside `CaptureSheet`.
- Improved **alarm and reminder title parsing** to strip boilerplate iteratively (`ek alarm`, `ka alarm`, `ke liye`, `wala`, `reminder laga do`, `alarm set karna hai`, `about`, `regarding`, `labeled`/`named`/`titled`, `mujhe`, `please`, etc.) in Roman Hindi, Devanagari, and English.
- Added **real Clock app alarms on Android** via `AlarmClock.ACTION_SET_ALARM` (`MainActivity.kt` `MethodChannel` + `lib/core/notifications/clock_alarm_service.dart`), upgraded `NotificationService` to channel `alarms_v2` (`AndroidScheduleMode.alarmClock`, `AudioAttributesUsage.alarm`, `fullScreenIntent`, `FLAG_INSISTENT`, iOS time-sensitive), added a "Set as real Clock alarm" toggle in `CaptureSheet`, and a one-tap "Set in Clock app" button on each reminder row.
- Consolidated all offline parsing & transliteration word lists into **`assets/nlp/hi_en.json`** and a shared **`lib/core/nlp/`** module (`language_pack.dart`, `text_normalizer.dart`, `number_parser.dart`). Deleted `reminder_texts.dart`, cutting parsing/transliteration Dart code from 3,885 to 1,823 lines (**-53%**). Documented the Phase 2 language pack schema in `docs/NLP_LANGUAGE_PACKS.md`.
- Verified: `flutter analyze` (0 errors, 0 warnings), `flutter test` (**19/19 passed**), and `:app:compileReleaseKotlin` (`BUILD SUCCESSFUL`).

### 29 Dec 2026
- Replaced Vosk with **AksharSTT v4** (`akshar-v4.cact`, 29.5 MB 4-bit, plus Lite v4 20.4 MB option) as the primary offline STT engine, keeping Whisper.cpp as fallback. Added a tiny thread-safe native C bridge (`native/akshar_stt/`) linked against Cactus 4.2.2 (`libcactus.a`) for Android ARM64 (CMake + auto-fetch) and iOS (local CocoaPods pod), plus Dart FFI isolate runner (`lib/core/voice/akshar_stt.dart`).
- Removed `vosk_flutter_service`, `vosk_stt.dart`, and Vosk/JNA R8 ProGuard rules. Updated `tool/install.sh` to fetch Cactus 4.2.2 runtimes and push AksharSTT + Whisper fallback models.
- Rewrote the reminder and alarm parser (`lib/features/reminders/domain/`) to match the ledger parser's quality: Devanagari digits and 0–59 word numbers (matching AksharSTT's word-number output), proper `paune`/`sawa`/`saade`/`dedh`/`dhai` fraction math, `bajkar`, relative durations (`in 10 minutes`, `10 minute baad`, `aadhe ghante baad`), named months, ordinals, weekdays, alarm detection, repeat rules, and Qwen fallback (`parseReminderJson`).
- Fixed failing reminder tests (previous tests had incorrect expectations for `kal`, `Monday`, and `paune`) and expanded coverage for Hinglish, English, and Devanagari AksharSTT transcripts.
- Added voice-first capture with optional typing. The mic records 16 kHz mono WAV audio and shows the transcript for review before saving.
- Added on-device speech to text: quantized Whisper.cpp tiny/base first, then Vosk small Hindi and Indian English fallback. Split local model files under `models/stt/`.
- Added one `tool/install.sh` helper that installs the app and pushes the LLM, Whisper and Vosk models over USB for Android and iOS.
- Added an encrypted local audio queue. If speech models are missing or transcription fails, the app saves the raw WAV encrypted and shows the pending count on the Journal screen.
- Added journal repository and Journal screen list. Journal captures save with date and transcript; manual edits stay available.
- Added separate strict Qwen prompts and JSON schemas for ledger, reminder, journal and decision intents.
- Implemented reminders and alarms: Hindi/Hinglish/English date-time parser, reminder repository, notification scheduling with repeat rules, Reminders screen with complete/delete, and reminder fields in the capture sheet.
- Merged the LLM and speech installers into one cross-platform `tool/install.sh` helper.
- Added an iOS path: CocoaPods setup, Vosk iOS binary download, signed release build, `devicectl` install, app launch, and model copy into app support storage. The iOS path is not built or tested yet because no Mac is available.
- `flutter analyze` has no errors, and all 16 tests pass. The new voice and alarm flow was not run on the phone yet.
- Fixed the Android release build: corrected Flutter's Android SDK path to `/home/anmolkhatiwada/Android/Sdk`, forced plugin modules to use the app NDK 28.2, and added JNA `java.awt` R8 warnings. Release APK now builds at 213.6 MB.
- Replaced `tool/install_android.sh` with one cross-platform `tool/install.sh` for Android and iOS (build, install, model cache, LLM, Whisper, Vosk, and iOS app-container copy). Switched iOS to CocoaPods for Vosk native framework support; iOS build and copy still need a Mac test.
- Added first-launch model folder creation in `main.dart` so iOS can receive models in `Library/Application Support/models/stt`.
- Added word-based money parsing for Hinglish, Hindi, and English amounts (`sau`, `do sau`, `three hundred`, `sabah sau` = ₹125, fraction forms, and mixed forms like `2 hazaar paanch sau`) alongside digits and decimals (`100`, `1500`, `12.5`). Updated the Qwen prompt with the same amount examples.
- Fixed the Android/iOS RAM check: `device_info_plus` returns RAM in MB, and the app now converts it to bytes. The 6 GB phone now selects Qwen3 1.7B instead of reporting no compatible model.
- Fixed the release build failure from the `image_picker_android` lint crash by disabling release-build lint in `android/app/build.gradle.kts`.
- Ran the Android helper on SM-M146B (Android 15, 5.3 GiB RAM): release APK built (213.6 MB), installed, and the cached Qwen3 1.7B model pushed over USB. (The Android helper is now `tool/install.sh`.)
- `flutter test` passed: 10 tests. `flutter analyze` had no errors or new warnings, only existing Material deprecation notices. The app was not opened on the phone, so AI answer speed and UI behavior are not tested yet.

### 28 Dec 2026
- Expanded local parsing for more Hindi, Hinglish, and English messages, including number words, fractions, Devanagari digits, and contact names.
- Added stable contact IDs and grouped Khata entries by contact. Added a contact detail screen to add, edit, delete, and set balances by hand.
- Added the offline Qwen GGUF fallback. Switched the default model to Qwen3 1.7B Q4_K_M (~1.1 GB); kept the 4B Hindi model as an optional config.
- Removed in-app model download. Added the Android helper (now `tool/install.sh`): it checks Android version, RAM, and CPU ABI, selects Qwen3 0.6B for 2 to 4 GB phones or 1.7B for 6 GB phones, downloads once on the computer, installs the APK, and pushes the model over USB. Later runs reuse the computer cache.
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
