/// One on-device model choice.
///
/// Change [defaultLocalModel] to switch the model used by the offline AI
/// fallback. All models must be GGUF files that work with llama.cpp.
class LocalModelConfig {
  const LocalModelConfig({
    required this.label,
    required this.repoId,
    required this.modelFile,
    required this.approxSize,
  });

  final String label;
  final String repoId;
  final String modelFile;
  final String approxSize;
}

/// Fast model for 6 GB phones. About 1.1 GB download.
const qwenFastModel = LocalModelConfig(
  label: 'Qwen3 1.7B (fast)',
  repoId: 'unsloth/Qwen3-1.7B-GGUF',
  modelFile: 'Qwen3-1.7B-Q4_K_M.gguf',
  approxSize: '~1.1 GB',
);

/// Larger Hindi-tuned model. Better Hindi, but needs about 8 GB RAM.
const qwenHindi4BModel = LocalModelConfig(
  label: 'Qwen3 4B Hindi v2',
  repoId: 'pankajpandey-dev/Qwen3-4B-Hindi-Instruct-v2-GGUF',
  modelFile: 'Qwen3-4B-Hindi-v2.Q4_K_M.gguf',
  approxSize: '~2.5 GB',
);

/// Change this one line to switch the offline AI model.
const defaultLocalModel = qwenFastModel;
