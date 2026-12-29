#include "akshar_stt.h"

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#ifdef AKSHAR_HAS_CACTUS
#include "cactus.h"
#endif

static pthread_mutex_t g_mutex = PTHREAD_MUTEX_INITIALIZER;
static int g_loaded = 0;
static char g_loaded_path[1024] = {0};
static off_t g_loaded_size = 0;
static char g_last_error[512] = {0};

static void set_error(const char* msg) {
  if (!msg) {
    g_last_error[0] = '\0';
    return;
  }
  snprintf(g_last_error, sizeof(g_last_error), "%s", msg);
}

AKSHAR_API int akshar_stt_is_loaded(void) {
  pthread_mutex_lock(&g_mutex);
  int loaded = g_loaded;
  pthread_mutex_unlock(&g_mutex);
  return loaded;
}

AKSHAR_API const char* akshar_stt_last_error(void) {
  return g_last_error;
}

AKSHAR_API int akshar_stt_load(const char* model_path, int threads) {
#ifndef AKSHAR_HAS_CACTUS
  (void)model_path;
  (void)threads;
  pthread_mutex_lock(&g_mutex);
  set_error("AksharSTT native runtime is not bundled for this CPU ABI.");
  pthread_mutex_unlock(&g_mutex);
  return -10;
#else
  if (!model_path || model_path[0] == '\0') {
    pthread_mutex_lock(&g_mutex);
    set_error("AksharSTT model path is empty.");
    pthread_mutex_unlock(&g_mutex);
    return -1;
  }

  pthread_mutex_lock(&g_mutex);

  struct stat st;
  if (stat(model_path, &st) != 0 || st.st_size <= 0) {
    char buf[512];
    snprintf(buf, sizeof(buf), "Cannot stat model file: %s", strerror(errno));
    set_error(buf);
    pthread_mutex_unlock(&g_mutex);
    return -2;
  }

  if (g_loaded &&
      g_loaded_size == st.st_size &&
      strncmp(g_loaded_path, model_path, sizeof(g_loaded_path)) == 0) {
    pthread_mutex_unlock(&g_mutex);
    return 0;
  }

  if (g_loaded) {
    set_error(
        "Another AksharSTT model is already loaded in this process. "
        "Restart the app to switch models.");
    pthread_mutex_unlock(&g_mutex);
    return -3;
  }

  int fd = open(model_path, O_RDONLY);
  if (fd < 0) {
    char buf[512];
    snprintf(buf, sizeof(buf), "Cannot open model file: %s", strerror(errno));
    set_error(buf);
    pthread_mutex_unlock(&g_mutex);
    return -4;
  }

  void* mapped = mmap(NULL, (size_t)st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
  close(fd);
  if (mapped == MAP_FAILED) {
    char buf[512];
    snprintf(buf, sizeof(buf), "Cannot mmap model file: %s", strerror(errno));
    set_error(buf);
    pthread_mutex_unlock(&g_mutex);
    return -5;
  }

  if (threads > 0) {
    cactus_set_threads(threads);
  }

  int rc = cactus_load((const unsigned char*)mapped, (unsigned long long)st.st_size);
  munmap(mapped, (size_t)st.st_size);

  if (rc < 0) {
    const char* err = cactus_last_error();
    set_error(err && err[0] ? err : "cactus_load failed.");
    pthread_mutex_unlock(&g_mutex);
    return -6;
  }

  if ((cactus_models() & CACTUS_SPEECH) == 0) {
    set_error("Loaded .cact file does not contain a speech model.");
    pthread_mutex_unlock(&g_mutex);
    return -7;
  }

  g_loaded = 1;
  g_loaded_size = st.st_size;
  snprintf(g_loaded_path, sizeof(g_loaded_path), "%s", model_path);
  set_error(NULL);
  pthread_mutex_unlock(&g_mutex);
  return 0;
#endif
}

AKSHAR_API int akshar_stt_transcribe(
    const float* pcm,
    int samples,
    const char* language,
    int word_timestamps,
    char* out,
    int out_capacity
) {
#ifndef AKSHAR_HAS_CACTUS
  (void)pcm;
  (void)samples;
  (void)language;
  (void)word_timestamps;
  (void)out;
  (void)out_capacity;
  pthread_mutex_lock(&g_mutex);
  set_error("AksharSTT native runtime is not bundled for this CPU ABI.");
  pthread_mutex_unlock(&g_mutex);
  return -10;
#else
  if (!pcm || samples <= 0 || !out || out_capacity <= 0) {
    pthread_mutex_lock(&g_mutex);
    set_error("Invalid PCM or output buffer.");
    pthread_mutex_unlock(&g_mutex);
    return -1;
  }

  pthread_mutex_lock(&g_mutex);
  if (!g_loaded) {
    set_error("AksharSTT model is not loaded.");
    pthread_mutex_unlock(&g_mutex);
    return -2;
  }

  out[0] = '\0';
  const char* lang = NULL;
  if (language && language[0] != '\0' && strcmp(language, "auto") != 0) {
    lang = language;
  }

  int rc = cactus_transcribe(
      pcm,
      samples,
      lang,
      NULL,
      word_timestamps ? 1 : 0,
      out,
      out_capacity
  );
  if (rc < 0) {
    const char* err = cactus_last_error();
    set_error(err && err[0] ? err : "cactus_transcribe failed.");
    pthread_mutex_unlock(&g_mutex);
    return -3;
  }

  set_error(NULL);
  pthread_mutex_unlock(&g_mutex);
  return rc;
#endif
}
