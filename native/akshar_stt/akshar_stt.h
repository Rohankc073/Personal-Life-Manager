#ifndef AKSHAR_STT_H
#define AKSHAR_STT_H

#ifdef __cplusplus
extern "C" {
#endif

#if defined(__GNUC__) || defined(__clang__)
#define AKSHAR_API __attribute__((visibility("default")))
#else
#define AKSHAR_API
#endif

/**
 * Loads a .cact speech model (e.g. akshar-v4.cact) into the Cactus engine.
 * Safe to call repeatedly with the same model_path (returns 0 immediately).
 * Returns 0 on success, negative on error. Check akshar_stt_last_error().
 */
AKSHAR_API int akshar_stt_load(const char* model_path, int threads);

/**
 * Transcribes 16 kHz mono float32 PCM samples in [-1, 1].
 * Writes a JSON object into `out` (e.g. {"text":"...","language":"hi",...}).
 * language: "hi" (Hindi/Hinglish), "en" (English), or NULL/"auto".
 * Returns >= 0 on success, negative on error.
 */
AKSHAR_API int akshar_stt_transcribe(
    const float* pcm,
    int samples,
    const char* language,
    int word_timestamps,
    char* out,
    int out_capacity
);

/**
 * Returns a human-readable error message from the last failed call.
 */
AKSHAR_API const char* akshar_stt_last_error(void);

/**
 * Returns 1 if a speech model is currently loaded, 0 otherwise.
 */
AKSHAR_API int akshar_stt_is_loaded(void);

#ifdef __cplusplus
}
#endif

#endif
