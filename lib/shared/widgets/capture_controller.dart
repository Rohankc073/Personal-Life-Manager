import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/intent_fallback.dart';
import '../../core/ai/intent_router.dart';
import '../../core/money/money.dart';
import '../../features/ledger_khata/data/ledger_repository.dart';

class CaptureState {
  const CaptureState({
    this.inputText = '',
    this.intent,
    this.contactName = '',
    this.amountText = '',
    this.entryType,
    this.note = '',
    this.needsHelp = false,
    this.isAskingAi = false,
    this.isSaving = false,
    this.saved = false,
    this.error,
    this.downloadProgress,
    this.downloadReceivedBytes = 0,
    this.downloadTotalBytes,
  });

  final String inputText;
  final IntentType? intent;
  final String contactName;
  final String amountText;
  final EntryType? entryType;
  final String note;
  final bool needsHelp;
  final bool isAskingAi;
  final bool isSaving;
  final bool saved;
  final String? error;
  final double? downloadProgress;
  final int downloadReceivedBytes;
  final int? downloadTotalBytes;

  int? get amountPaise => parsePaise(amountText);

  bool get amountInvalid =>
      amountText.trim().isNotEmpty && (amountPaise == null || amountPaise! <= 0);

  bool get canSave =>
      intent == IntentType.ledger &&
      amountPaise != null &&
      amountPaise! > 0 &&
      entryType != null &&
      !isSaving &&
      !saved;

  bool get isDownloading =>
      isAskingAi &&
      downloadProgress != null &&
      downloadProgress! < 0.999 &&
      (downloadTotalBytes == null ||
          downloadReceivedBytes < (downloadTotalBytes ?? 0));

  bool get isBusy => isAskingAi || isSaving;

  static const _unset = Object();

  CaptureState copyWith({
    String? inputText,
    Object? intent = _unset,
    String? contactName,
    String? amountText,
    Object? entryType = _unset,
    String? note,
    bool? needsHelp,
    bool? isAskingAi,
    bool? isSaving,
    bool? saved,
    Object? error = _unset,
    Object? downloadProgress = _unset,
    int? downloadReceivedBytes,
    Object? downloadTotalBytes = _unset,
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
      isAskingAi: isAskingAi ?? this.isAskingAi,
      isSaving: isSaving ?? this.isSaving,
      saved: saved ?? this.saved,
      error: identical(error, _unset) ? this.error : error as String?,
      downloadProgress: identical(downloadProgress, _unset)
          ? this.downloadProgress
          : downloadProgress as double?,
      downloadReceivedBytes:
          downloadReceivedBytes ?? this.downloadReceivedBytes,
      downloadTotalBytes: identical(downloadTotalBytes, _unset)
          ? this.downloadTotalBytes
          : downloadTotalBytes as int?,
    );
  }
}

class CaptureController extends Notifier<CaptureState> {
  QwenIntentFallback? _fallback;
  bool _aiInFlight = false;

  @override
  CaptureState build() {
    _fallback = ref.watch(qwenIntentFallbackProvider);
    ref.onDispose(() {
      final fallback = _fallback;
      if (fallback == null) return;
      if (_aiInFlight) {
        // Do not dispose the engine while generation is running. Cancelling
        // the download is safe; the idle timer frees the engine after use.
        fallback.cancelDownload();
      } else {
        unawaited(fallback.release());
      }
    });
    return const CaptureState();
  }

  void onInputChanged(String text) {
    if (state.isSaving) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      state = CaptureState(inputText: text);
      return;
    }
    final parsed = IntentRouter.parse(text);
    state = CaptureState(
      inputText: text,
      intent: parsed.intent,
      contactName: parsed.contactName ?? '',
      amountText: _rupeeInput(parsed.amountPaise),
      entryType: parsed.entryType,
      note: trimmed,
      needsHelp: parsed.needsHelp,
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

  void cancelDownload() {
    _fallback?.cancelDownload();
  }

  Future<void> askAi() async {
    if (state.isBusy || state.inputText.trim().isEmpty) return;
    final input = state.inputText.trim();
    final fallback = ref.read(qwenIntentFallbackProvider);

    state = state.copyWith(
      isAskingAi: true,
      error: null,
      downloadProgress: null,
      downloadReceivedBytes: 0,
      downloadTotalBytes: null,
    );

    fallback.onDownloadProgress = (fraction, receivedBytes, totalBytes) {
      if (!ref.mounted) return;
      state = state.copyWith(
        downloadProgress: fraction,
        downloadReceivedBytes: receivedBytes,
        downloadTotalBytes: totalBytes,
      );
    };

    _aiInFlight = true;
    try {
      final parser = SmartIntentParser(
        fallback: fallback,
        // Long enough for a slow first download; the cancel button can stop it.
        timeout: const Duration(minutes: 20),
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
        downloadProgress: null,
        downloadReceivedBytes: 0,
        downloadTotalBytes: null,
        error: null,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isAskingAi: false,
        downloadProgress: null,
        downloadReceivedBytes: 0,
        downloadTotalBytes: null,
        error: 'AI could not parse this. Check the fields and save by hand.',
      );
    } finally {
      _aiInFlight = false;
      fallback.onDownloadProgress = null;
    }
  }

  Future<bool> save() async {
    // This guard is synchronous, so a second tap cannot start a second write.
    if (state.isSaving || state.saved || !state.canSave) return false;
    final type = state.entryType!;
    final amount = state.amountPaise!;
    final contact = state.contactName.trim().isEmpty
        ? (type == EntryType.expense ? 'General' : 'Unknown')
        : state.contactName.trim();
    final note = state.note.trim();

    state = state.copyWith(isSaving: true, error: null);
    try {
      await ref
          .read(ledgerRepositoryProvider)
          .add(
            contactName: contact,
            type: type,
            amountPaise: amount,
            note: note.isEmpty ? null : note,
          );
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
