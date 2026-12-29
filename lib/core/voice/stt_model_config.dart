import '../ai/model_compatibility.dart';

/// One AksharSTT `.cact` model run by the native Cactus engine.
class AksharModelConfig {
  const AksharModelConfig({
    required this.label,
    required this.modelFile,
    required this.url,
    required this.approxSize,
    required this.exactBytes,
    required this.sha256,
    required this.minRamBytes,
  });

  final String label;
  final String modelFile;
  final String url;
  final String approxSize;
  final int exactBytes;
  final String sha256;
  final int minRamBytes;
}

const aksharV4Model = AksharModelConfig(
  label: 'AksharSTT v4 (4-bit)',
  modelFile: 'akshar-v4.cact',
  url:
      'https://huggingface.co/byteknotlabs/AksharSTT-V4/resolve/main/akshar-v4.cact',
  approxSize: '~29.5 MB',
  exactBytes: 29546527,
  sha256: '076782372806bc2f6a74299d857fd37b22ec1609ddfbab5a02c2078d5493bd75',
  minRamBytes: 1536 * 1024 * 1024,
);

const aksharLiteV4Model = AksharModelConfig(
  label: 'AksharSTT Lite v4 (2-bit)',
  modelFile: 'akshar-lite-v4.cact',
  url:
      'https://huggingface.co/byteknotlabs/AksharSTT-Lite-V4/resolve/main/akshar-lite-v4.cact',
  approxSize: '~20.4 MB',
  exactBytes: 20363295,
  sha256: '9a7bdf9be822d66758a13ad0ec9ef90c6ec47a88a9be1aeb526ba9d3207eff6b',
  minRamBytes: 1024 * 1024 * 1024,
);

const aksharModels = [aksharV4Model, aksharLiteV4Model];

/// One quantized whisper.cpp GGML fallback model.
class WhisperModelConfig {
  const WhisperModelConfig({
    required this.label,
    required this.modelFile,
    required this.url,
    required this.approxSize,
    required this.exactBytes,
    required this.minRamBytes,
    required this.isBase,
  });

  final String label;
  final String modelFile;
  final String url;
  final String approxSize;
  final int exactBytes;
  final int minRamBytes;

  /// The package uses the model family for its native request type.
  final bool isBase;
}

const whisperTinyModel = WhisperModelConfig(
  label: 'Whisper tiny (Q5_1)',
  modelFile: 'ggml-tiny-q5_1.bin',
  url:
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny-q5_1.bin',
  approxSize: '~31 MB',
  exactBytes: 32152673,
  minRamBytes: 1024 * 1024 * 1024,
  isBase: false,
);

const whisperBaseModel = WhisperModelConfig(
  label: 'Whisper base (Q5_1)',
  modelFile: 'ggml-base-q5_1.bin',
  url:
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin',
  approxSize: '~57 MB',
  exactBytes: 59707625,
  minRamBytes: 5 * 1024 * 1024 * 1024,
  isBase: true,
);

/// AksharSTT models that fit this device, best first.
List<AksharModelConfig> compatibleAksharModels(DeviceProfile device) {
  if (!device.supportsOfflineModel) return const [];
  return [
    if (device.ramBytes >= aksharV4Model.minRamBytes) aksharV4Model,
    if (device.ramBytes >= aksharLiteV4Model.minRamBytes) aksharLiteV4Model,
  ];
}

/// Whisper fallback models that fit this device, best first.
List<WhisperModelConfig> compatibleWhisperModels(DeviceProfile device) {
  if (!device.supportsOfflineModel) return const [];
  return [
    if (device.ramBytes >= whisperBaseModel.minRamBytes) whisperBaseModel,
    if (device.ramBytes >= whisperTinyModel.minRamBytes) whisperTinyModel,
  ];
}
