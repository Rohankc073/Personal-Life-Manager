# NLP Language Packs (`assets/nlp/`)

All word lists for offline intent routing, ledger money parsing, reminder/alarm parsing, and Devanagari-to-Roman transliteration live in JSON under `assets/nlp/` instead of being duplicated across Dart files.

## Current pack
- [hi_en.json](../assets/nlp/hi_en.json) — unified pack for **Hindi (Devanagari)**, **Hinglish (Roman)**, and **English**.
- Loaded once at startup in `main.dart` via `LanguagePack.loadFromAsset()`, and automatically read from disk in plain Dart unit tests.

## Shared Dart engine (`lib/core/nlp/`)
| File | Responsibility |
|---|---|
| `language_pack.dart` | Parses and holds typed, immutable word maps/lists from JSON. |
| `text_normalizer.dart` | Shared digit normalization (`०-९` → `0-9`), token range marking, and phrase matching. |
| `number_parser.dart` | Shared integer, ordinal, duration-fraction, and Indian money-amount parser used by both Ledger and Reminders. |

## Adding a Phase 2 language (Marathi, Gujarati, Tamil, Telugu)

No new parser Dart classes are needed for Phase 2 languages:

1. Copy `assets/nlp/hi_en.json` to `assets/nlp/<locale>.json` (e.g. `mr_en.json`, `gu_en.json`, `ta_en.json`, `te_en.json`).
2. Keep the same top-level schema and translate the lexical values:
   - `locale` — BCP-47 tag (e.g. `"mr-IN+en"`).
   - `numbers` — `integers`, `englishTens`, `moneyPaise` (values in hundredths of a rupee so fractions like `1.5` stay integer), `multipliers`, `quarterLess`/`quarterMore`, `connectors`, `timeFractionMinutes`, `standaloneFractionTimes`, `durationFractions`.
   - `calendar` — `today`, `tomorrow`, `dayAfter`, `nextPrefix`, `thisPrefix`, `weekdays` (1 = Monday .. 7 = Sunday), `months` (1..12), `dateSuffixes`, duration units (`weekUnits`, `monthUnits`, `dayUnits`, `hourUnits`, `minuteUnits`), and `durationPrefix`/`durationSuffix`.
   - `time` — `suffixes` (e.g. `वाजता` in Marathi), `bajkar`, `amPm`, `defaultHours`, `morning`, `night`, `afternoonEvening`.
   - `reminders` — `repeatRules` (`{phrase, rule, consumeCount}`), `alarmPhrases`, `triggerPhrases`, `fillerPhrases`, `fillerWords`.
   - `intents` — `decision`, `strongReminder`, `dateWords`, `gave`, `took`, `toTake`, `toGive`, `owed`, `clearExpense`, `udhaar`, `repaid`, role pronouns (`firstSubject`, `firstObject`, `firstSource`, `thirdSubject`), `englishPast`, `paid`, `negation`, `money`, `rupee`, `timeWords`, `markers`, `markersAfter`, `notName`, `fusedPrefixes`, `fusedTails`.
   - `romanizerLexicon` — optional everyday word spellings for native-script → Roman output.
3. Activate it with:
   ```dart
   await LanguagePack.loadFromAsset('assets/nlp/mr_en.json');
   ```
4. Keep rules small & high-precision: anything ambiguous or outside the JSON lexicon falls back to the on-device LLM (`QwenIntentFallback` / future tool-calling model).

## Minimal JSON skeleton

```json
{
  "locale": "mr-IN+en",
  "version": 1,
  "numbers": {
    "integers": { "एक": 1, "दोन": 2, "पाच": 5, "दहा": 10 },
    "englishTens": ["twenty", "thirty", "forty", "fifty"],
    "moneyPaise": { "एक": 100, "शंभर": 10000, "हजार": 100000 },
    "multipliers": { "शंभर": 100, "हजार": 1000, "लाख": 100000 },
    "quarterLess": ["पावणे"],
    "quarterMore": ["सव्वा"],
    "connectors": ["आणि", "and"],
    "timeFractionMinutes": { "साडे": 30, "सव्वा": 15, "पावणे": -15 },
    "standaloneFractionTimes": { "दीड": { "hour": 1, "minute": 30 } },
    "durationFractions": { "अर्धा": 0.5, "अर्ध्या": 0.5, "दीड": 1.5 }
  },
  "calendar": {
    "today": ["आज", "today"],
    "tomorrow": ["उद्या", "tomorrow"],
    "dayAfter": ["परवा"],
    "nextPrefix": ["पुढच्या", "next"],
    "thisPrefix": ["या", "this"],
    "weekdays": { "सोमवार": 1, "रविवार": 7 },
    "months": { "जानेवारी": 1, "डिसेंबर": 12 },
    "dateSuffixes": ["तारीख", "तारखेला"],
    "weekUnits": ["आठवडा", "आठवड्याने"],
    "monthUnits": ["महिना", "महिन्याने"],
    "dayUnits": ["दिवस", "दिवसांनी"],
    "hourUnits": ["तास", "तासांनी"],
    "minuteUnits": ["मिनिट", "मिनिटांनी"],
    "durationPrefix": ["in", "after"],
    "durationSuffix": ["नंतर", "ने"]
  },
  "time": {
    "suffixes": ["वाजता", "वाजेपर्यंत"],
    "bajkar": ["वाजून"],
    "amPm": ["am", "pm"],
    "defaultHours": { "सकाळी": 8, "दुपारी": 13, "संध्याकाळी": 18, "रात्री": 21 },
    "morning": ["सकाळी"],
    "night": ["रात्री"],
    "afternoonEvening": ["दुपारी", "संध्याकाळी"]
  },
  "reminders": {
    "repeatRules": [{ "phrase": "दररोज", "rule": "daily", "consumeCount": 1 }],
    "alarmPhrases": ["अलार्म", "अलार्म लाव"],
    "triggerPhrases": ["आठवण कर", "अलार्म लाव", "अलार्म"],
    "fillerPhrases": ["सांठी"],
    "fillerWords": ["ला", "च्या", "साठी", "मला"]
  },
  "intents": { "...": "same keys as assets/nlp/hi_en.json" },
  "romanizerLexicon": { "उद्या": "udya", "सकाळी": "sakali" }
}
```
