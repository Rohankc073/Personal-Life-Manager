/// One on-device model choice.
///
/// All models must be GGUF files that work with llama.cpp. Device checks use
/// [minRamBytes], and install helpers use [exactBytes] to verify the download.
class LocalModelConfig {
  const LocalModelConfig({
    required this.label,
    required this.repoId,
    required this.modelFile,
    required this.approxSize,
    required this.exactBytes,
    required this.minRamBytes,
  });

  final String label;
  final String repoId;
  final String modelFile;
  final String approxSize;
  final int exactBytes;
  final int minRamBytes;
}

/// Lite model for 2 to 4 GB phones. About 378 MB download.
const qwenLiteModel = LocalModelConfig(
  label: 'Qwen3 0.6B (lite)',
  repoId: 'unsloth/Qwen3-0.6B-GGUF',
  modelFile: 'Qwen3-0.6B-Q4_K_M.gguf',
  approxSize: '~378 MB',
  exactBytes: 396705472,
  minRamBytes: 1536 * 1024 * 1024,
);

/// Fast model for 6 GB phones. About 1.1 GB download.
const qwenFastModel = LocalModelConfig(
  label: 'Qwen3 1.7B (fast)',
  repoId: 'unsloth/Qwen3-1.7B-GGUF',
  modelFile: 'Qwen3-1.7B-Q4_K_M.gguf',
  approxSize: '~1.1 GB',
  exactBytes: 1107409472,
  minRamBytes: 5 * 1024 * 1024 * 1024,
);

/// Larger Hindi-tuned model for 8 GB class phones. Better Hindi, but big.
const qwenHindi4BModel = LocalModelConfig(
  label: 'Qwen3 4B Hindi v2',
  repoId: 'pankajpandey-dev/Qwen3-4B-Hindi-Instruct-v2-GGUF',
  modelFile: 'Qwen3-4B-Hindi-v2.Q4_K_M.gguf',
  approxSize: '~2.5 GB',
  exactBytes: 2497280704,
  minRamBytes: 7 * 1024 * 1024 * 1024,
);

/// Known local model files. The install helper uses the same names and sizes.
const localModelOptions = [qwenLiteModel, qwenFastModel, qwenHindi4BModel];

/// Default choice for reference and tests. Device selection uses
/// `preferredModelFor` in `model_compatibility.dart`.
const defaultLocalModel = qwenFastModel;
