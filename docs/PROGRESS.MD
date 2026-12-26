# Personal Life Manager: progress

Last updated: 26 Dec 2026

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
| Foundation | 1 | 7 | 1 | 9 | 11% |
| Daily journal | 0 | 1 | 4 | 5 | 0% |
| Voice and intent | 2 | 1 | 1 | 4 | 50% |
| Ledger, reminders, vault | 1 | 4 | 5 | 10 | 10% |
| Decisions | 1 | 0 | 4 | 5 | 20% |
| Sync and backend | 0 | 1 | 4 | 5 | 0% |
| Release checks | 0 | 0 | 4 | 4 | 0% |
| **MVP total** | **5** | **14** | **23** | **42** | **12%** |

**Current state:** scaffold only. The app has not yet been built or run with Flutter.

**Next milestone:** first successful run on the Android phone.

## MVP (Phase 1, months 1 to 3)

### Foundation
| | Item | Note |
|---|---|---|
| ✅ | Feature-first folder structure | Present in the project |
| 🟡 | `setup.sh` (packages, platforms, code generation) | Not yet run |
| 🟡 | Android and iOS permissions and settings | Patcher tried on Flutter 3.50.4 templates only |
| 🟡 | First run on an Android phone | Waiting on `setup.sh` |
| ⬜ | First run on an iPhone | Needs the Mac |
| 🟡 | Navigation and theme | Written, not run |
| 🟡 | Encrypted database, 6 tables | Written, never opened on a device |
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
| ✅ | Rule-based intent parser, first version | Logic tests in plain Dart. Gaps: number words, multi-word names |
| 🟡 | Confirmation card before saving | Typed input only; amount and name not editable |
| ✅ | Load and unload heavy models | Logic test in plain Dart |

### Ledger, reminders, vault
| | Item | Note |
|---|---|---|
| ✅ | Money stored and formatted as paise | Logic tests in plain Dart |
| 🟡 | Save and list ledger entries | Written, not run |
| ⬜ | Green/red cards with totals per contact | List colours amounts only |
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
| ⬜ | No duplicates on flaky network | |
| ⬜ | 2 to 3 GB RAM test | |

## Phase 2 (months 4 to 6, not counted above)

All ⬜: Marathi, Gujarati, Tamil, Telugu; family shared space; SMS parsing; natural language search; decision journal check-ins; couple alignment; domain playbooks; PDF decision memo.

## Open decisions

- Hindi OCR on iOS: PP-OCR, or a native ML Kit bridge?
- Raise the iOS minimum above 15.0 to run an on-device LLM?
- Accept voice packs of about 140 MB instead of 40 to 75 MB?

## Log

### 26 Dec 2026
- Created the scaffold, database tables, starter services, ledger screen and typed capture.
- Wrote `setup.sh`, `README.md` and `docs/MODELS.md`.
- 7 logic tests passed in plain Dart. The app was not compiled, because Flutter's downloads were blocked in the workspace.
- Added this progress file.