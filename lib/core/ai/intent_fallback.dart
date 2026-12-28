import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../voice/lazy_model.dart';
import 'intent_router.dart';
import 'model_config.dart';

/// Implement this to plug in a cloud or on-device model later.
/// Return null when the model cannot help. A cloud implementation must
/// ask for the user's consent before sending any text.
abstract interface class IntentFallback {
  Future<ParsedIntent?> parse(String input);
}

/// Default until a model is added.
class NoIntentFallback implements IntentFallback {
  const NoIntentFallback();

  @override
  Future<ParsedIntent?> parse(String input) async => null;
}

/// Runs the offline rules first and asks the fallback only to fill gaps.
/// The result is still a suggestion for the confirmation card.
class SmartIntentParser {
  const SmartIntentParser({
    this.fallback = const NoIntentFallback(),
    this.timeout = const Duration(seconds: 5),
  });

  final IntentFallback fallback;
  final Duration timeout;

  Future<ParsedIntent> parse(String input, {bool forceFallback = false}) async {
    final rules = IntentRouter.parse(input);
    if (!rules.needsHelp && !forceFallback) return rules;

    ParsedIntent? ai;
    try {
      ai = await fallback.parse(input).timeout(timeout);
    } catch (_) {
      // Offline, slow or broken model: keep the rule result.
      return rules;
    }
    if (ai == null) return rules;
    if (ai.intent != IntentType.ledger) return rules;

    if (forceFallback) {
      // The user asked for AI help, so let the model correct local mistakes.
      return ParsedIntent(
        ai.intent,
        amountPaise: ai.amountPaise ?? rules.amountPaise,
        contactName: ai.contactName ?? rules.contactName,
        entryType: ai.entryType ?? rules.entryType,
      );
    }

    if (rules.intent != IntentType.ledger) return ai;

    // Values the rules found always win over the model's.
    return ParsedIntent(
      rules.intent,
      amountPaise: rules.amountPaise ?? ai.amountPaise,
      contactName: rules.contactName ?? ai.contactName,
      entryType: rules.entryType ?? ai.entryType,
    );
  }
}

/// On-device intent fallback backed by a GGUF model through llama.cpp.
///
/// The default is Qwen3 1.7B Q4_K_M (~1.1 GB), which fits 6 GB phones much
/// better than the 4B Hindi model. The model is loaded lazily, kept for a
/// short idle time, and freed when the capture sheet closes.
class QwenIntentFallback implements IntentFallback {
  QwenIntentFallback({
    this.localModelPath,
    this.useGpu = false,
    this.config = defaultLocalModel,
  }) {
    _model = LazyModel<LlamaEngine>(
      load: _load,
      unload: (engine) => engine.dispose(),
      idle: const Duration(seconds: 20),
    );
  }

  /// Optional local file path. If null, the app checks the app's external
  /// files folder first, then downloads from Hugging Face on first use.
  final String? localModelPath;

  /// CPU is the safest default on Android. Set true to try the phone GPU.
  final bool useGpu;

  /// Model repository and file. See `model_config.dart` to switch models.
  final LocalModelConfig config;

  late final LazyModel<LlamaEngine> _model;
  ModelDownloadCancelToken? _cancelToken;

  /// Reports download fraction, received bytes and optional total bytes.
  void Function(double fraction, int receivedBytes, int? totalBytes)?
  onDownloadProgress;

  Future<void> dispose() => release();

  /// Frees the engine and stops any download in progress.
  Future<void> release() async {
    _cancelToken?.cancel();
    _cancelToken = null;
    await _model.dispose();
  }

  /// Cancels only the model download. A partial file stays on disk, so the
  /// next attempt resumes with HTTP Range instead of starting from zero.
  void cancelDownload() {
    _cancelToken?.cancel();
  }

  static const _systemPrompt = '''
You are an offline intent parser for a personal money ledger app for Hindi,
Hinglish and English sentences. Reply with JSON only.

Rules:
- intent: "ledger" when the sentence is about lending, borrowing, repaying,
  owing, or spending money; "reminder" for a future task or alarm; "decision"
  for choosing between options; "journal" for a day narration or anything else.
- entry_type: "lena" when the user gave/lent money to someone (that person
  should return it); "dena" when the user took/borrowed money from someone or
  owes them; "expense" for spending; "none" when unclear.
- amount_paise: integer amount in paise (rupees * 100), or -1 if no amount.
- contact_name: person or shop name, or "" if none.
- Never invent an amount or a name that is not in the sentence.
''';

  static const _schema = <String, dynamic>{
    'type': 'object',
    'properties': {
      'intent': {
        'type': 'string',
        'enum': ['ledger', 'reminder', 'journal', 'decision'],
      },
      'entry_type': {
        'type': 'string',
        'enum': ['lena', 'dena', 'expense', 'none'],
      },
      'amount_paise': {'type': 'integer', 'minimum': -1},
      'contact_name': {'type': 'string', 'maxLength': 80},
    },
    'required': ['intent', 'entry_type', 'amount_paise', 'contact_name'],
    'additionalProperties': false,
  };

  Future<({ModelSource source, ModelLoadOptions? download})> _resolve(
    ModelDownloadCancelToken token,
  ) async {
    final explicit = localModelPath;
    if (explicit != null && File(explicit).existsSync()) {
      return (source: ModelSource.path(explicit), download: null);
    }

    Directory? external;
    try {
      external = await getExternalStorageDirectory();
    } catch (_) {
      // Not on Android, or the folder is unavailable.
    }

    if (external != null) {
      // Lets you push the model to the phone without a download:
      // adb push Qwen3-1.7B-Q4_K_M.gguf \
      //   /sdcard/Android/data/com.anmolkhatiwada.personal_life_manager/files/models/
      final manual = File(p.join(external.path, 'models', config.modelFile));
      if (await manual.exists()) {
        return (source: ModelSource.path(manual.path), download: null);
      }
    }

    final root = external ?? await getApplicationSupportDirectory();
    return (
      source: ModelSource.huggingFace(
        repoId: config.repoId,
        filePath: config.modelFile,
      ),
      download: ModelLoadOptions(
        cacheDirectory: p.join(root.path, 'models', 'llamadart'),
        resume: true,
        maxRetries: 5,
        cancelToken: token,
      ),
    );
  }

  Future<LlamaEngine> _load() async {
    final token = ModelDownloadCancelToken();
    _cancelToken = token;
    try {
      final resolved = await _resolve(token);
      final threads = math.min(4, math.max(1, Platform.numberOfProcessors));

      final engine = await LlamaEngine.load(
        LlamaModel(resolved.source),
        params: ModelParams(
          // A short prompt and a small JSON reply need little context. Smaller
          // context and batch sizes reduce RAM and speed up prompt processing.
          contextSize: 1024,
          batchSize: 256,
          numberOfThreads: threads,
          numberOfThreadsBatch: threads,
          device: useGpu ? ComputeDevice.gpu : ComputeDevice.cpu,
          gpuLayers: useGpu ? -1 : 0,
          // mmap lets Android reclaim model pages when memory is tight.
          useMmap: true,
          useMlock: false,
        ),
        download: resolved.download ?? ModelLoadOptions.defaults,
        onProgress: (progress) {
          onDownloadProgress?.call(
            progress.fraction ?? 0,
            progress.receivedBytes,
            progress.totalBytes,
          );
        },
      );
      return engine;
    } finally {
      if (identical(_cancelToken, token)) _cancelToken = null;
    }
  }

  @override
  Future<ParsedIntent?> parse(String input) {
    return _model.use((engine) async {
      final messages = [
        const LlamaChatMessage.fromText(
          role: LlamaChatRole.system,
          text: _systemPrompt,
        ),
        LlamaChatMessage.fromText(role: LlamaChatRole.user, text: input),
      ];
      const params = GenerationParams(
        // The JSON reply is short. Fewer max tokens stops slow runaway text.
        maxTokens: 96,
        temp: 0,
        topK: 1,
        topP: 1,
      );

      Map<String, dynamic>? json;
      final caps = await engine.capabilities;
      if (caps.supportsStructuredOutput) {
        json = await engine.createStructuredJson<Map<String, dynamic>>(
          messages,
          output: LlamaStructuredOutput<Map<String, dynamic>>.jsonSchema(
            schema: _schema,
            decoder: (value) => value,
          ),
          enableThinking: false,
          params: params,
        );
      } else {
        final text = await engine
            .create(messages, enableThinking: false, params: params)
            .text();
        json = _extractJson(text);
      }
      return _toParsed(json);
    });
  }

  static Map<String, dynamic>? _extractJson(String text) {
    var body = text.trim();
    final start = body.indexOf('{');
    final end = body.lastIndexOf('}');
    if (start >= 0 && end > start) body = body.substring(start, end + 1);
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static ParsedIntent? _toParsed(Map<String, dynamic>? json) {
    if (json == null) return null;
    final intent = switch (json['intent']) {
      'ledger' => IntentType.ledger,
      'reminder' => IntentType.reminder,
      'decision' => IntentType.decision,
      'journal' => IntentType.journal,
      _ => null,
    };
    if (intent == null) return null;

    final rawAmount = json['amount_paise'];
    final amount = rawAmount is num ? rawAmount.toInt() : int.tryParse('$rawAmount');
    final rawContact = json['contact_name'];
    final contact = rawContact is String ? rawContact.trim() : null;
    final type = switch (json['entry_type']) {
      'lena' => EntryType.lena,
      'dena' => EntryType.dena,
      'expense' => EntryType.expense,
      _ => null,
    };

    return ParsedIntent(
      intent,
      amountPaise: amount != null && amount > 0 ? amount : null,
      contactName: contact == null || contact.isEmpty ? null : contact,
      entryType: type,
    );
  }
}

final qwenIntentFallbackProvider = Provider<QwenIntentFallback>((ref) {
  final fallback = QwenIntentFallback();
  ref.onDispose(fallback.dispose);
  return fallback;
});
