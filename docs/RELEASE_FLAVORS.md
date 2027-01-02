# Multi-Flavor Release APKs (GitHub Releases)

PLM builds three Android `arm64-v8a` product flavors under the **same `applicationId`** (`com.anmolkhatiwada.personal_life_manager`), so users can upgrade or switch RAM tiers without losing local encrypted data.

| Flavor | Target RAM | Bundled Models (in `assets/bundled_models/`) | Notes |
| --- | --- | --- | --- |
| `none` | Any (or USB install) | None | Smallest APK; offline rules work immediately; pairs with `./tool/install.sh` |
| `lite` | **2–4 GB RAM** | `Qwen3-0.6B-Q4_K_M.gguf`, `akshar-v4.cact`, `ggml-tiny-q5_1.bin` (~458 MB) | Extracts once on first launch |
| `fast` | **6 GB+ RAM** | `Qwen3-1.7B-Q4_K_M.gguf`, `akshar-v4.cact`, `ggml-base-q5_1.bin` (~1.19 GB) | Extracts once on first launch; stays under GitHub Releases' 2 GiB limit |

> **`Qwen3-4B` (~2.5 GB):** Exceeds GitHub Releases' 2 GiB per-asset cap. Install it over USB via `./tool/install.sh --model 4b`.

## How First-Launch Extraction Works
1. `android/app/build.gradle.kts` sets `noCompress += listOf("gguf", "bin", "cact")` so models stay uncompressed in the APK.
2. `MainActivity.kt` streams `assets/bundled_models/` into `<appSupport>/models/` on a background thread (64 KB buffer, atomic `.part` rename, skips files whose size already matches).
3. `BundledModelExtractor.ensureExtracted()` runs in the background right after `runApp()` and is awaited lazily inside `QwenIntentFallback._resolveLocalPath()` and `resolveSttModels()`.
4. Keep enough free internal storage (~2× model size during first install: APK + extracted copy).

## One-Time Release Signing Setup
Generate a keystore outside the repo (never commit it):
```bash
keytool -genkey -v -keystore ~/plm-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias plm
```

Add these **GitHub Actions Secrets** (*Settings → Secrets and variables → Actions*):
- `ANDROID_KEYSTORE_BASE64`: `base64 -w 0 ~/plm-release.jks`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`: `plm`
- `ANDROID_KEY_PASSWORD`

For local signed builds, create gitignored `android/key.properties`:
```properties
storeFile=/absolute/path/to/plm-release.jks
storePassword=...
keyAlias=plm
keyPassword=...
```
If `android/key.properties` is absent, local builds fall back to `debug` signing. Tagged CI releases fail fast if secrets are missing.

## Local Build Commands
```bash
# Stage models for one flavor (reuses ~/.cache/personal_life_manager/models)
./tool/stage_flavor_models.sh lite
flutter build apk --release --flavor lite --target-platform android-arm64

# Clean staged copies when done
./tool/stage_flavor_models.sh --clean
```

## Automated GitHub Release
Push a version tag after bumping `version:` in `pubspec.yaml`:
```bash
git tag v0.1.0
git push origin v0.1.0
```
`.github/workflows/release.yml` runs `flutter analyze` + `flutter test`, builds `none`, `lite`, and `fast` APKs, generates `SHA256SUMS.txt`, and publishes them to **GitHub Releases**.
