# On-device model options (checked 26 Dec 2026)

Sizes are download sizes unless noted. "Not re-checked" means the figure is from background knowledge and was not confirmed against a source today. None of these models has been run or benchmarked for this project.

## Short answer

| Job | Start with | Upgrade / alternative |
|---|---|---|
| OCR | ML Kit (Latin + Devanagari) | PP-OCR Devanagari for Hindi on iOS |
| Hindi speech | AksharSTT v4 (`akshar-v4.cact`, ~29.5 MB) via Cactus 4.2.2 | AksharSTT Lite v4 (~20.4 MB), or Whisper.cpp fallback |
| Hinglish speech | AksharSTT v4 (~29.5 MB, Devanagari Hindi + Latin English) | Whisper.cpp tiny/base Q5_1 fallback |
| Intent | The rule parser in `lib/core/ai/` (0 MB) | Qwen3 0.6B or fine-tuned FunctionGemma |
| Reasoning | Scorecard math (0 MB) | Gemma 4 E2B on high-end phones |

## OCR

| Engine | Size | Hindi | Notes |
|---|---|---|---|
| ML Kit Text Recognition v2 (`google_mlkit_text_recognition`) | Small, bundled | **Android only** in this Flutter plugin | iOS falls back to Latin. Wired in `ocr_service.dart`. |
| ML Kit iOS via your own platform channel | Small | Yes (Google ships a Devanagari iOS library) | You write the Swift bridge. |
| PP-OCRv3 Hindi (ONNX) | ~2.3 MB detect + ~8.6 MB recognise | Yes (also Marathi, Nepali) | Apache-2.0. Same result on both platforms. You write the pre/post-processing. |
| PP-OCRv5 mobile Devanagari | Small, not re-checked | Yes | Newer; convert or find a trusted ONNX export. |
| Tesseract `hin` + `eng` | A few MB per language, not re-checked | Yes | Weak on skewed camera photos. |
| Vision-language models (SmolVLM2 500M 0.36 GB, FastVLM 0.5B 0.5 GB, Qwen2-VL 2B 1.8 GB) | 0.4 to 1.8 GB | Unverified | Can invent digits. Do not use for Aadhaar, PAN or amounts without user confirmation. |

## Voice / speech to text

One runtime, `sherpa_onnx` (Apache-2.0, added by `setup.sh`), covers most of these, plus voice activity detection.

| Model | Size | Licence | Notes |
|---|---|---|---|
| **AksharSTT v4** (`byteknotlabs/AksharSTT-V4`, 4-bit) | ~29.5 MB | Apache-2.0 | **Current primary STT.** Purpose-built for Hindi, English and Hinglish (Devanagari Hindi + Latin English, numbers as words). Runs offline via Cactus 4.2.2 (`libcactus.a`). |
| **AksharSTT Lite v4** (`byteknotlabs/AksharSTT-Lite-V4`, 2-bit) | ~20.4 MB | Apache-2.0 | Smaller option for low-RAM phones via the same Cactus 4.2.2 runtime. |
| IndicConformer Hindi int8 | ~138 MB | MIT | Devanagari output. Transcribes finished clips, no live text. Other Indian languages (Marathi, Gujarati, Tamil, Telugu) exist at ~190 MB each. |
| Whisper-Hindi2Hinglish Swift int8 | ~150 MB | Apache-2.0 | Code-mixed speech. |
| Whisper-Hindi2Hinglish Apex int8 | ~1.0 GB | Apache-2.0 | Too heavy for most phones. |
| Large-v3 Hinglish int8 export | ~1.78 GB, ~2 GB RAM | Apache-2.0 | Slower than real time on most phones. |
| Vosk small `hi` / `en-in` | ~40 MB each, not re-checked | Apache-2.0 | Removed from the app due to poor accuracy; replaced by AksharSTT v4. |
| Whisper tiny / base (whisper.cpp, Q5_1) | ~31 / ~57 MB | MIT | Current secondary fallback if AksharSTT is missing or fails. |
| Moonshine (English) | Small, not re-checked | Check per model | English only option. |
| Silero VAD | ~2 MB, not re-checked | MIT | Trims silence before transcription. |

Hinglish models may write Roman or Devanagari text (AksharSTT writes mixed Devanagari Hindi + Latin English with numbers as words), so both intent and reminder/alarm parsers accept Roman, Devanagari and word numbers.

Current app path: **AksharSTT v4** (`native/akshar_stt/` + Cactus 4.2.2 `libcactus.a` + Dart FFI) first, **`whisper_ggml`** (whisper.cpp) fallback. If no model is installed, raw WAV audio is queued in encrypted local storage.

## Intent and reasoning LLMs

| Model | Size | Good for | Licence |
|---|---|---|---|
| SmolLM 135M | 135 MB | Experiments only | Apache-2.0 (not re-checked) |
| FunctionGemma 270M | 284 MB | Intent to JSON, after fine-tuning on your sentences | Gemma terms |
| Gemma 3 270M | 0.3 GB | Simple classification after fine-tuning | Gemma terms |
| Qwen 2.5 0.5B | 0.5 GB | Simple extraction | Apache-2.0 (not re-checked) |
| Gemma 3 1B | 0.5 GB | Extraction, short summaries | Gemma terms |
| Qwen3 0.6B | 586 MB | Extraction, intent | Apache-2.0 (not re-checked) |
| Qwen 2.5 1.5B | 1.6 GB | Better summaries | Apache-2.0 (not re-checked) |
| DeepSeek R1 (distilled) | 1.7 GB | Step-by-step reasoning; verbose and slow | MIT (not re-checked) |
| SmolLM3 3B | 2.0 GB | General; Hindi unverified | Apache-2.0 (not re-checked) |
| Gemma 4 E2B | 2.4 to 2.6 GB | Best first choice for decision questions | Apache-2.0 |
| Phi-4 Mini / Mini Reasoning | 3.9 / 2.8 GB | English reasoning | MIT (not re-checked) |
| Gemma 3n E2B / E4B | 3.1 / 6.5 GB | Older multimodal option | Gemma terms |
| Gemma 4 E4B | 4.3 GB | 12 GB+ RAM phones | Apache-2.0 |
| Llama 3.2 1B / 3B, Qwen 3.5 small (GGUF) | Varies | Via llama.cpp | Check each licence |
| Gemini Nano, Apple Foundation Models | No download | Only on supported recent phones; check Hindi support | OS terms |

For search by meaning (Phase 2, "pichle saal AC ka bill"), use an embedding model such as EmbeddingGemma instead of a chat model.

### Runtimes for LLMs (not installed yet)

| Package | Formats | Minimum iOS |
|---|---|---|
| `flutter_edge_ai` (new name of the discontinued `flutter_gemma`) plus an engine package | `.litertlm`, `.task` | 16.0 for the MediaPipe engine; check the LiteRT-LM engine |
| `llamadart` | GGUF (llama.cpp), `.litertlm` | 16.4 |

The blueprint targets iOS 15.0, so adding an LLM probably means raising that.

## By phone RAM

| RAM | Speech | Intent | Reasoning |
|---|---|---|---|
| 2 to 3 GB | Vosk small, or record now and transcribe later | Rules | Scorecard only |
| 4 to 6 GB | IndicConformer or Hinglish Swift | Rules, optional 0.3 to 0.6 GB model | Scorecard; cloud if online |
| 8 GB+ | Same | Same | Gemma 4 E2B as optional download |

Never keep the speech model and an LLM loaded together on mid-range phones. Use `LazyModel` to load and unload them.

## Before choosing

Record 100 to 200 real sentences (names, amounts, dates, noisy shop background, both scripts) and photograph 50 real bills. Compare candidates on those, on your own Android phone. Public benchmarks will not tell you how they handle "Doodh wale ka 600 baki".

## Sources

- https://huggingface.co/byteknotlabs/AksharSTT-V4
- https://huggingface.co/byteknotlabs/AksharSTT-Lite-V4
- https://huggingface.co/Cactus-Compute/cactus
- https://github.com/byteknotlabsai/akshar
- https://pub.dev/packages/google_mlkit_text_recognition
- https://huggingface.co/monkt/paddleocr-onnx
- https://huggingface.co/daxpatel235/sherpa-onnx-indicconformer-hi-ctc-int8
- https://huggingface.co/NiranjanYadavIN/indicconformer-sherpa-onnx
- https://huggingface.co/deepankar17/whisper-hinglish-sherpa-onnx-int8
- https://pub.dev/packages/sherpa_onnx
- https://pub.dev/packages/flutter_gemma/versions/1.5.2
- https://pub.dev/packages/flutter_edge_ai/changelog
- https://pub.dev/packages/llamadart
- https://developers.google.com/edge/litert-lm/models/gemma-4
