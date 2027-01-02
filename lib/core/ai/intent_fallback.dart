import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/daily_journal/domain/journal_models.dart';
import '../../features/reminders/domain/reminder_parser.dart';
import '../voice/devanagari_romanizer.dart';
import '../voice/lazy_model.dart';
import 'bundled_model_extractor.dart';
import 'intent_prompts.dart';
import 'intent_router.dart';
import 'model_compatibility.dart';
import 'model_config.dart';

/// Thrown when no offline model is installed for this device.
class OfflineModelMissingException implements Exception {
  const OfflineModelMissingException(this.message);

  final String message;

  @override
  String toString() => message;
}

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
    } on OfflineModelMissingException {
      // Let the UI tell the user to install the model for this device.
      rethrow;
    } catch (_) {
      // Offline, slow or broken model: keep the rule result.
      return rules;
    }
    if (ai == null) return rules;
    if (ai.intent != IntentType.ledger) return rules;

    if (forceFallback) {
      // The parser handles normal sentences. The model only fills gaps, so a
      // clear rule result such as lena or dena cannot be flipped by the model.
      return ParsedIntent(
        ai.intent,
        amountPaise: rules.amountPaise ?? ai.amountPaise,
        contactName: rules.contactName ?? ai.contactName,
        entryType: rules.entryType ?? ai.entryType,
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
/// Models are installed with the app by the install helper, not downloaded
/// inside the app. The app reads the device OS version and RAM, chooses a
/// compatible model file, keeps the engine for a short idle time, and frees it
/// when the capture sheet closes.
class QwenIntentFallback implements IntentFallback {
  QwenIntentFallback({this.localModelPath, this.useGpu = false, this.config}) {
    _model = LazyModel<LlamaEngine>(
      load: _load,
      unload: (engine) => engine.dispose(),
      idle: const Duration(seconds: 20),
    );
  }

  /// Optional explicit local file path. If null, the app chooses a compatible
  /// installed model from the device's OS version and RAM.
  final String? localModelPath;

  /// CPU is the safest default on Android. Set true to try the phone GPU.
  final bool useGpu;

  /// Optional forced model config. If null, device compatibility selects one.
  final LocalModelConfig? config;

  late final LazyModel<LlamaEngine> _model;

  Future<void> dispose() => release();

  /// Frees the loaded model engine.
  Future<void> release() async {
    await _model.dispose();
  }

  Future<String> _resolveLocalPath() async {
    final explicit = localModelPath;
    if (explicit != null) {
      final file = File(explicit);
      if (!await file.exists()) {
        throw OfflineModelMissingException(
          'Offline model not found at $explicit',
        );
      }
      return file.path;
    }

    final profile = await readDeviceProfile();
    final models = config != null ? [config!] : compatibleModelsFor(profile);
    if (models.isEmpty) {
      throw OfflineModelMissingException(
        'No compatible offline AI model for ${profile.osName} '
        '${profile.osVersion} with this RAM and CPU.',
      );
    }

    Directory? external;
    try {
      external = await getExternalStorageDirectory();
    } catch (_) {
      // Not on Android, or the folder is unavailable.
    }
    final support = await getApplicationSupportDirectory();
    final roots = <Directory>[?external, support];
    try {
      await BundledModelExtractor.ensureExtracted();
    } catch (_) {
      // Fall through so existing files or a clear missing-model error surface.
    }

    for (final model in models) {
      for (final root in roots) {
        final file = File(p.join(root.path, 'models', model.modelFile));
        if (!await file.exists()) continue;
        final size = await file.length();
        if (size != model.exactBytes) {
          throw OfflineModelMissingException(
            'The installed ${model.label} model is incomplete '
            '($size of ${model.exactBytes} bytes). Re-run the install helper.',
          );
        }
        return file.path;
      }
    }

    throw const OfflineModelMissingException(
      'No offline AI model is installed on this phone. '
      'Run the install helper, then try again.',
    );
  }

  Future<LlamaEngine> _load() async {
    final path = await _resolveLocalPath();
    final threads = math.min(4, math.max(1, Platform.numberOfProcessors));

    return LlamaEngine.load(
      LlamaModel(ModelSource.path(path)),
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
      download: ModelLoadOptions.defaults,
    );
  }

  @override
  Future<ParsedIntent?> parse(String input) async {
    final json = await generateJson(IntentType.ledger, input);
    return parseJson(json);
  }

  /// Asks Qwen to fill missing reminder/alarm fields using [IntentPrompts.reminder].
  Future<ReminderDraft?> parseReminder(String input, {DateTime? now}) async {
    final json = await generateJson(IntentType.reminder, input);
    return parseReminderJson(json, now: now);
  }

  /// Maps the strict reminder JSON from Qwen to a [ReminderDraft].
  static ReminderDraft? parseReminderJson(
    Map<String, dynamic>? json, {
    DateTime? now,
  }) {
    if (json == null) return null;
    final rawTitle = json['title'];
    var title = rawTitle is String ? rawTitle.trim() : '';
    if (title.toLowerCase() == 'null') title = '';

    final rawRepeat = json['repeat_rule'];
    final repeat = rawRepeat is String ? rawRepeat.trim().toLowerCase() : '';
    const validRepeats = {'none', 'daily', 'weekly', 'monthly', 'yearly'};
    final repeatRule = validRepeats.contains(repeat) ? repeat : 'none';

    DateTime? dueAt;
    final rawDue = json['due_at'];
    if (rawDue is String &&
        rawDue.trim().isNotEmpty &&
        rawDue.trim().toLowerCase() != 'null') {
      final cleaned = rawDue.trim();
      dueAt =
          DateTime.tryParse(cleaned) ??
          ReminderParser.parse(cleaned, now: now).dueAt;
    }

    if (title.isEmpty && dueAt == null && repeatRule == 'none') return null;
    return ReminderDraft(
      title: title.isEmpty ? 'Reminder' : title,
      dueAt: dueAt,
      repeatRule: repeatRule,
    );
  }

  /// Asks Qwen to extract structured daily journal fields using [IntentPrompts.journal].
  Future<JournalExtraction?> parseJournal(String input) async {
    final json = await generateJson(IntentType.journal, input);
    return parseJournalJson(json, fallbackTranscript: input);
  }

  /// Maps strict Qwen journal JSON into a [JournalExtraction].
  static JournalExtraction? parseJournalJson(
    Map<String, dynamic>? json, {
    String fallbackTranscript = '',
  }) {
    if (json == null) return null;
    List<String> stringList(Object? raw) {
      if (raw is List) {
        return [
          for (final item in raw)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
      if (raw is String && raw.trim().isNotEmpty) return [raw.trim()];
      return const [];
    }

    final rawText = json['raw_transcript'];
    final transcript = rawText is String && rawText.trim().isNotEmpty
        ? rawText.trim()
        : fallbackTranscript.trim();
    final events = stringList(json['events']);
    final goodDeeds = [
      ...stringList(json['good_deeds']),
      ...stringList(json['good_deed']),
    ];
    final nextDayPlan = stringList(json['next_day_plan']);
    final mood = JournalMoodX.fromRaw(json['mood'] as String?);
    final rawEnergy = json['energy'];
    final energy = rawEnergy is num
        ? rawEnergy.round().clamp(1, 5)
        : null;

    if (events.isEmpty &&
        goodDeeds.isEmpty &&
        nextDayPlan.isEmpty &&
        mood == null &&
        energy == null) {
      return null;
    }

    return JournalExtraction(
      rawTranscript: transcript,
      events: events,
      goodDeeds: goodDeeds,
      mood: mood,
      energyScore: energy,
      nextDayPlan: nextDayPlan,
      usedLlm: true,
    );
  }

  /// Sends [input] with the prompt and schema for [intent].
  /// Always romanizes Devanagari first so Qwen3 stays fast and avoids broken
  /// mixed diacritics regardless of the user's chosen display script.
  Future<Map<String, dynamic>?> generateJson(IntentType intent, String input) {
    final spec = IntentPrompts.forIntent(intent);
    final normalizedInput = DevanagariRomanizer.transliterate(input);
    return _model.use((engine) async {
      final messages = [
        LlamaChatMessage.fromText(
          role: LlamaChatRole.system,
          text: spec.systemPrompt,
        ),
        LlamaChatMessage.fromText(
          role: LlamaChatRole.user,
          text: normalizedInput,
        ),
      ];
      final params = GenerationParams(
        // The JSON reply is short. Fewer max tokens stops slow runaway text.
        maxTokens: spec.maxTokens,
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
            schema: spec.schema,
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
      return json;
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

  /// Maps the strict model JSON to a [ParsedIntent] for the khata card.
  /// The model returns amount in rupees; the app stores paise.
  static ParsedIntent? parseJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    String text(Object? value) =>
        value is String ? value.trim().toUpperCase() : '';

    final direction = text(json['direction']);
    final transactionType = text(json['transaction_type']);
    if (direction == 'UNCLEAR' || transactionType == 'UNCLEAR') return null;

    final rawAmount = json['amount'];
    double? rupees;
    if (rawAmount is num) {
      rupees = rawAmount.toDouble();
    } else if (rawAmount is String) {
      rupees = double.tryParse(
        rawAmount.trim().replaceAll(',', '').replaceAll('₹', ''),
      );
    }
    final amountPaise = rupees != null && rupees > 0
        ? (rupees * 100).round()
        : null;

    final rawPerson = json['person'];
    var person = rawPerson is String ? rawPerson.trim() : null;
    if (person != null && (person.isEmpty || person.toLowerCase() == 'null')) {
      person = null;
    }

    // The app ledger has lena (receivable) and dena (payable) entries only.
    // A repayment received reduces a receivable (dena entry) and a repayment
    // paid reduces a payable (lena entry).
    EntryType? entryType;
    switch (transactionType) {
      case 'LOAN_GIVEN':
      case 'REPAYMENT_PAID':
        entryType = EntryType.lena;
      case 'LOAN_RECEIVED':
      case 'REPAYMENT_RECEIVED':
        entryType = EntryType.dena;
      case 'EXPENSE':
        entryType = EntryType.expense;
      case 'INCOME':
        // No income entry type exists yet. Let the user choose on the card.
        entryType = null;
      default:
        if (direction == 'LENA') {
          entryType = EntryType.lena;
        } else if (direction == 'DENA') {
          entryType = EntryType.dena;
        } else {
          return null;
        }
    }

    return ParsedIntent(
      IntentType.ledger,
      amountPaise: amountPaise,
      contactName: person,
      entryType: entryType,
    );
  }
}

final qwenIntentFallbackProvider = Provider<QwenIntentFallback>((ref) {
  final fallback = QwenIntentFallback();
  ref.onDispose(fallback.dispose);
  return fallback;
});
