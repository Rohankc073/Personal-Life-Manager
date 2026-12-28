import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../voice/lazy_model.dart';
import 'intent_router.dart';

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

/// On-device intent fallback backed by Qwen3-4B-Hindi-Instruct-v2 (GGUF).
///
/// The model is loaded lazily, kept for a short idle time and then freed so
/// the speech model and the LLM do not stay in RAM together.
class QwenIntentFallback implements IntentFallback {
  QwenIntentFallback({this.localModelPath, this.useGpu = false}) {
    _model = LazyModel<LlamaEngine>(
      load: _load,
      unload: (engine) => engine.dispose(),
      idle: const Duration(minutes: 2),
    );
  }

  static const repoId = 'pankajpandey-dev/Qwen3-4B-Hindi-Instruct-v2-GGUF';
  static const modelFile = 'Qwen3-4B-Hindi-v2.Q4_K_M.gguf';

  /// Optional local file path. If null, the app checks the app's external
  /// files folder first, then downloads from Hugging Face on first use.
  final String? localModelPath;

  /// CPU is the safest default on Android. Set true to try the phone GPU.
  final bool useGpu;

  late final LazyModel<LlamaEngine> _model;

  /// Reports download progress from 0.0 to 1.0 while the model is fetched.
  void Function(double progress)? onDownloadProgress;

  Future<void> dispose() => _model.dispose();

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

  Future<ModelSource> _source() async {
    final explicit = localModelPath;
    if (explicit != null && File(explicit).existsSync()) {
      return ModelSource.path(explicit);
    }
    // Lets you push the model to the phone without a download:
    // adb push Qwen3-4B-Hindi-v2.Q4_K_M.gguf \
    //   /sdcard/Android/data/com.anmolkhatiwada.personal_life_manager/files/models/
    try {
      final external = await getExternalStorageDirectory();
      if (external != null) {
        final file = File(p.join(external.path, 'models', modelFile));
        if (await file.exists()) return ModelSource.path(file.path);
      }
    } catch (_) {
      // Not on Android, or the folder is unavailable. Use the cache/HF.
    }
    return ModelSource.huggingFace(repoId: repoId, filePath: modelFile);
  }

  Future<LlamaEngine> _load() async {
    final source = await _source();
    return LlamaEngine.load(
      LlamaModel(source),
      params: ModelParams(
        contextSize: 2048,
        device: useGpu ? ComputeDevice.gpu : ComputeDevice.cpu,
        gpuLayers: useGpu ? -1 : 0,
      ),
      onProgress: (progress) {
        onDownloadProgress?.call(progress.fraction ?? 0);
      },
    );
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
        maxTokens: 160,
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
    final contact = (json['contact_name'] as String?)?.trim();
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
