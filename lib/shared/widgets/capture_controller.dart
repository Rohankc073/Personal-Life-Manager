import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ai/intent_fallback.dart';
import '../../core/ai/intent_router.dart';
import '../../core/money/money.dart';
import '../../core/voice/local_speech_to_text.dart';
import '../../core/voice/stt_preferences.dart';
import '../../core/voice/voice_queue.dart';
import '../../core/voice/voice_recorder.dart';
import '../../features/daily_journal/data/journal_service.dart';
import '../../features/daily_journal/domain/journal_models.dart';
import '../../features/ledger_khata/data/ledger_repository.dart';
import '../../features/reminders/data/reminder_service.dart';
import '../../features/reminders/domain/reminder_parser.dart';

class CaptureState {
  const CaptureState({
    this.inputText = '',
    this.intent,
    this.contactName = '',
    this.amountText = '',
    this.entryType,
    this.note = '',
    this.needsHelp = false,
    this.isRecording = false,
    this.isTranscribing = false,
    this.isAskingAi = false,
    this.isSaving = false,
    this.saved = false,
    this.audioQueued = false,
    this.reminderTitle = '',
    this.reminderDueAt,
    this.reminderRepeat = 'none',
    this.reminderIsAlarm = false,
    this.setInClockApp = false,
    this.journalExtraction,
    this.scheduleMorningAlarm = false,
    this.error,
    this.infoMessage,
  });

  final String inputText;
  final IntentType? intent;
  final String contactName;
  final String amountText;
  final EntryType? entryType;
  final String note;
  final bool needsHelp;
  final bool isRecording;
  final bool isTranscribing;
  final bool isAskingAi;
  final bool isSaving;
  final bool saved;
  final bool audioQueued;
  final String reminderTitle;
  final DateTime? reminderDueAt;
  final String reminderRepeat;
  final bool reminderIsAlarm;
  final bool setInClockApp;
  final JournalExtraction? journalExtraction;
  final bool scheduleMorningAlarm;
  final String? error;
  final String? infoMessage;

  int? get amountPaise => parsePaise(amountText);

  bool get amountInvalid =>
      amountText.trim().isNotEmpty &&
      (amountPaise == null || amountPaise! <= 0);

  bool get isBusy => isAskingAi || isSaving || isTranscribing;

  bool get canSave {
    if (isBusy || isRecording || saved) return false;
    if (intent == IntentType.journal) return inputText.trim().isNotEmpty;
    if (intent == IntentType.reminder) {
      return reminderTitle.trim().isNotEmpty && reminderDueAt != null;
    }
    return intent == IntentType.ledger &&
        amountPaise != null &&
        amountPaise! > 0 &&
        entryType != null;
  }

  static const _unset = Object();

  CaptureState copyWith({
    String? inputText,
    Object? intent = _unset,
    String? contactName,
    String? amountText,
    Object? entryType = _unset,
    String? note,
    bool? needsHelp,
    bool? isRecording,
    bool? isTranscribing,
    bool? isAskingAi,
    bool? isSaving,
    bool? saved,
    bool? audioQueued,
    String? reminderTitle,
    Object? reminderDueAt = _unset,
    String? reminderRepeat,
    bool? reminderIsAlarm,
    bool? setInClockApp,
    Object? journalExtraction = _unset,
    bool? scheduleMorningAlarm,
    Object? error = _unset,
    Object? infoMessage = _unset,
  }) {
    return CaptureState(
      inputText: inputText ?? this.inputText,
      intent: identical(intent, _unset) ? this.intent : intent as IntentType?,
      contactName: contactName ?? this.contactName,
      amountText: amountText ?? this.amountText,
      entryType: identical(entryType, _unset)
          ? this.entryType
          : entryType as EntryType?,
      note: note ?? this.note,
      needsHelp: needsHelp ?? this.needsHelp,
      isRecording: isRecording ?? this.isRecording,
      isTranscribing: isTranscribing ?? this.isTranscribing,
      isAskingAi: isAskingAi ?? this.isAskingAi,
      isSaving: isSaving ?? this.isSaving,
      saved: saved ?? this.saved,
      audioQueued: audioQueued ?? this.audioQueued,
      reminderTitle: reminderTitle ?? this.reminderTitle,
      reminderDueAt: identical(reminderDueAt, _unset)
          ? this.reminderDueAt
          : reminderDueAt as DateTime?,
      reminderRepeat: reminderRepeat ?? this.reminderRepeat,
      reminderIsAlarm: reminderIsAlarm ?? this.reminderIsAlarm,
      setInClockApp: setInClockApp ?? this.setInClockApp,
      journalExtraction: identical(journalExtraction, _unset)
          ? this.journalExtraction
          : journalExtraction as JournalExtraction?,
      scheduleMorningAlarm: scheduleMorningAlarm ?? this.scheduleMorningAlarm,
      error: identical(error, _unset) ? this.error : error as String?,
      infoMessage: identical(infoMessage, _unset)
          ? this.infoMessage
          : infoMessage as String?,
    );
  }
}

class CaptureController extends Notifier<CaptureState> {
  QwenIntentFallback? _fallback;
  final _recorder = VoiceRecorder();
  String? _recordingPath;
  bool _aiInFlight = false;

  @override
  CaptureState build() {
    _fallback = ref.watch(qwenIntentFallbackProvider);
    ref.onDispose(() {
      final fallback = _fallback;
      if (fallback != null && !_aiInFlight) {
        unawaited(fallback.release());
      }
      unawaited(_recorder.dispose());
    });
    return const CaptureState();
  }

  void onInputChanged(String text) {
    if (state.isSaving || state.isRecording || state.isTranscribing) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      state = CaptureState(inputText: text);
      return;
    }
    _applyText(text);
  }

  void _applyText(String text) {
    final trimmed = text.trim();
    final parsed = IntentRouter.parse(text);
    final reminder = parsed.intent == IntentType.reminder
        ? ReminderParser.parse(text)
        : null;
    final journal = parsed.intent == IntentType.journal
        ? ref.read(journalExtractorProvider).extractOffline(text)
        : null;
    state = CaptureState(
      inputText: text,
      intent: parsed.intent,
      contactName: parsed.contactName ?? '',
      amountText: _rupeeInput(parsed.amountPaise),
      entryType: parsed.entryType,
      note: trimmed,
      needsHelp: parsed.needsHelp,
      reminderTitle: reminder?.title ?? '',
      reminderDueAt: reminder?.dueAt,
      reminderRepeat: reminder?.repeatRule ?? 'none',
      reminderIsAlarm: reminder?.isAlarm ?? false,
      setInClockApp: reminder?.isAlarm ?? false,
      journalExtraction: journal,
    );
  }

  void updateContactName(String value) {
    state = state.copyWith(contactName: value, error: null);
  }

  void updateAmountText(String value) {
    state = state.copyWith(amountText: value, error: null);
  }

  void updateNote(String value) {
    state = state.copyWith(note: value, error: null);
  }

  void setEntryType(EntryType type) {
    state = state.copyWith(entryType: type, error: null);
  }

  void updateReminderTitle(String value) {
    state = state.copyWith(reminderTitle: value, error: null);
  }

  void updateReminderDueAt(DateTime? value) {
    state = state.copyWith(reminderDueAt: value, error: null);
  }

  void updateReminderRepeat(String value) {
    state = state.copyWith(reminderRepeat: value, error: null);
  }

  void setInClockApp(bool value) {
    state = state.copyWith(setInClockApp: value, error: null);
  }

  void setJournalMood(JournalMood? mood) {
    final current =
        state.journalExtraction ??
        JournalExtraction(rawTranscript: state.inputText.trim());
    state = state.copyWith(
      journalExtraction: current.copyWith(mood: mood),
      error: null,
    );
  }

  void setScheduleMorningAlarm(bool value) {
    state = state.copyWith(scheduleMorningAlarm: value, error: null);
  }

  Future<void> startRecording() async {
    if (state.isBusy || state.isRecording) return;
    try {
      final dir = await getTemporaryDirectory();
      final path = p.join(
        dir.path,
        'voice_${DateTime.now().microsecondsSinceEpoch}.wav',
      );
      final started = await _recorder.start(path);
      if (!started) {
        if (!ref.mounted) return;
        state = state.copyWith(
          error: 'Microphone permission is needed to record your voice.',
        );
        return;
      }
      _recordingPath = path;
      if (!ref.mounted) return;
      state = state.copyWith(
        isRecording: true,
        error: null,
        infoMessage: null,
        audioQueued: false,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        error: 'Could not start recording. Check microphone permission.',
      );
    }
  }

  Future<void> stopRecording() async {
    if (!state.isRecording || state.isTranscribing) return;
    state = state.copyWith(
      isRecording: false,
      isTranscribing: true,
      error: null,
      infoMessage: null,
    );

    String? path;
    try {
      path = await _recorder.stop() ?? _recordingPath;
    } catch (_) {
      path = null;
    }
    _recordingPath = null;
    if (path == null || !await File(path).exists()) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isTranscribing: false,
        error: 'Recording failed. Try again.',
      );
      return;
    }

    try {
      final script =
          ref.read(sttPreferencesProvider).value?.outputScript ??
          SttOutputScript.roman;
      final result = await ref
          .read(localSpeechToTextProvider)
          .transcribeDetailed(path, language: 'auto', outputScript: script);
      await _deleteTemp(path);
      if (!ref.mounted) return;
      _applyTranscript(result.text);
    } on SpeechModelUnavailableException catch (error) {
      await _queueAudio(path, error.message);
    } catch (_) {
      await _queueAudio(
        path,
        'Voice could not be transcribed now. Audio is saved securely on this phone.',
      );
    }
  }

  void _applyTranscript(String transcript) {
    _applyText(transcript);
  }

  Future<void> _queueAudio(String path, String message) async {
    try {
      await ref.read(audioQueueProvider).enqueue(path, context: 'journal');
      await _deleteTemp(path);
      if (!ref.mounted) return;
      ref.invalidate(voiceQueueCountProvider);
      state = state.copyWith(
        isTranscribing: false,
        audioQueued: true,
        infoMessage: message,
        error: null,
      );
    } catch (_) {
      await _deleteTemp(path);
      if (!ref.mounted) return;
      state = state.copyWith(
        isTranscribing: false,
        error: 'Could not save the voice note. Try again.',
      );
    }
  }

  Future<void> _deleteTemp(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Temporary audio is cleaned up by the OS if this fails.
    }
  }

  Future<void> askAi() async {
    if (state.isBusy || state.inputText.trim().isEmpty) return;
    final input = state.inputText.trim();
    final fallback = ref.read(qwenIntentFallbackProvider);

    state = state.copyWith(isAskingAi: true, error: null);

    _aiInFlight = true;
    try {
      if (state.intent == IntentType.journal) {
        final refined = await ref
            .read(journalExtractorProvider)
            .extractWithFallback(input, useLlm: true);
        if (!ref.mounted) return;
        state = state.copyWith(
          journalExtraction: refined,
          isAskingAi: false,
          error: null,
        );
        return;
      }

      if (state.intent == IntentType.reminder) {
        final ai = await fallback
            .parseReminder(input)
            .timeout(const Duration(seconds: 60));
        if (!ref.mounted) return;
        state = state.copyWith(
          reminderTitle:
              state.reminderTitle.trim().isEmpty ||
                  state.reminderTitle == 'Reminder' ||
                  state.reminderTitle == 'Alarm'
              ? (ai?.title ?? state.reminderTitle)
              : state.reminderTitle,
          reminderDueAt: state.reminderDueAt ?? ai?.dueAt,
          reminderRepeat: state.reminderRepeat == 'none' && ai != null
              ? ai.repeatRule
              : state.reminderRepeat,
          isAskingAi: false,
          error: null,
        );
        return;
      }

      final parser = SmartIntentParser(
        fallback: fallback,
        timeout: const Duration(seconds: 60),
      );
      final result = await parser.parse(input, forceFallback: true);
      if (!ref.mounted) return;

      state = state.copyWith(
        intent: result.intent,
        contactName: result.contactName ?? state.contactName,
        amountText: result.amountPaise != null
            ? _rupeeInput(result.amountPaise)
            : state.amountText,
        entryType: result.entryType ?? state.entryType,
        needsHelp: result.needsHelp,
        isAskingAi: false,
        error: null,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isAskingAi: false,
        error: error is OfflineModelMissingException
            ? error.message
            : 'AI could not parse this. Check the fields and save by hand.',
      );
    } finally {
      _aiInFlight = false;
    }
  }

  Future<bool> save() async {
    // This guard is synchronous, so a second tap cannot start a second write.
    if (state.isSaving || state.saved || !state.canSave) return false;
    final intent = state.intent!;
    final note = state.note.trim();

    state = state.copyWith(isSaving: true, error: null);
    try {
      if (intent == IntentType.journal) {
        final extraction =
            state.journalExtraction ??
            ref
                .read(journalExtractorProvider)
                .extractOffline(state.inputText.trim());
        final saved = await ref
            .read(journalServiceProvider)
            .saveWithNextDayPlans(
              extraction: extraction.copyWith(
                rawTranscript: state.inputText.trim(),
              ),
              scheduleMorningAlarm: state.scheduleMorningAlarm,
            );
        if (!ref.mounted) return false;
        final msg = saved.wasMerged
            ? (saved.addedTodos > 0
                  ? 'Merged into today\'s journal + ${saved.addedTodos} new to-do'
                        '${saved.addedTodos == 1 ? '' : 's'}.'
                  : 'Merged into today\'s journal.')
            : (saved.addedTodos > 0
                  ? 'Saved journal + ${saved.addedTodos} next-day to-do'
                        '${saved.addedTodos == 1 ? '' : 's'}.'
                  : 'Saved to today\'s journal.');
        state = state.copyWith(isSaving: false, saved: true, infoMessage: msg);
        return true;
      } else if (intent == IntentType.reminder) {
        final created = await ref
            .read(reminderServiceProvider)
            .create(
              title: state.reminderTitle.trim(),
              dueAt: state.reminderDueAt!,
              repeatRule: state.reminderRepeat,
              isAlarm: state.reminderIsAlarm,
              setInClockApp: state.setInClockApp,
            );
        if (!ref.mounted) return false;
        final clockMsg = created.clockResult == null
            ? null
            : created.clockResult!.ok
            ? 'Clock alarm set for ${_hhmm(state.reminderDueAt!)}.'
            : 'Saved in app (Clock app unavailable: ${created.clockResult!.reason ?? "unknown"}).';
        state = state.copyWith(
          isSaving: false,
          saved: true,
          infoMessage: clockMsg,
        );
        return true;
      } else {
        final type = state.entryType!;
        final amount = state.amountPaise!;
        final contact = state.contactName.trim().isEmpty
            ? (type == EntryType.expense ? 'General' : 'Unknown')
            : state.contactName.trim();
        await ref
            .read(ledgerRepositoryProvider)
            .add(
              contactName: contact,
              type: type,
              amountPaise: amount,
              note: note.isEmpty ? null : note,
            );
      }
      if (!ref.mounted) return false;
      state = state.copyWith(isSaving: false, saved: true);
      return true;
    } catch (_) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isSaving: false,
        error: 'Could not save. Try again.',
      );
      return false;
    }
  }
}

final captureControllerProvider =
    NotifierProvider.autoDispose<CaptureController, CaptureState>(
      CaptureController.new,
    );

String _rupeeInput(int? paise) {
  if (paise == null || paise <= 0) return '';
  final rupees = paise ~/ 100;
  final rest = paise % 100;
  return rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}';
}

String _hhmm(DateTime due) {
  final local = due.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}
