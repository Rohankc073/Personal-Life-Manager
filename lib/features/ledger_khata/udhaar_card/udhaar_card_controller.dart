import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import 'udhaar_card_exporter.dart';
import 'udhaar_card_models.dart';

/// Immutable UI state driving the live Udhaar card editor and preview.
@immutable
class UdhaarCardState {
  const UdhaarCardState({
    required this.data,
    required this.amountText,
    this.pixelRatio = kUdhaarCardDefaultPixelRatio,
    this.isExporting = false,
    this.lastError,
    this.lastSharedPath,
  });

  final UdhaarCardData data;
  final String amountText;
  final double pixelRatio;
  final bool isExporting;
  final UdhaarCardExportException? lastError;
  final String? lastSharedPath;

  bool get amountInvalid =>
      amountText.trim().isNotEmpty &&
      (parsePaise(amountText) == null || parsePaise(amountText)! < 0);

  bool get canShare =>
      !isExporting &&
      !amountInvalid &&
      data.borrowerName.trim().isNotEmpty &&
      data.amountPaise >= 0;

  UdhaarCardState copyWith({
    UdhaarCardData? data,
    String? amountText,
    double? pixelRatio,
    bool? isExporting,
    Object? lastError = _unset,
    Object? lastSharedPath = _unset,
  }) {
    return UdhaarCardState(
      data: data ?? this.data,
      amountText: amountText ?? this.amountText,
      pixelRatio: pixelRatio ?? this.pixelRatio,
      isExporting: isExporting ?? this.isExporting,
      lastError: identical(lastError, _unset)
          ? this.lastError
          : lastError as UdhaarCardExportException?,
      lastSharedPath: identical(lastSharedPath, _unset)
          ? this.lastSharedPath
          : lastSharedPath as String?,
    );
  }

  static const _unset = Object();
}

/// Decoupled Riverpod controller managing live form edits and guarded export.
class UdhaarCardController extends Notifier<UdhaarCardState> {
  UdhaarCardController(this._initial);

  final UdhaarCardData _initial;

  @override
  UdhaarCardState build() => UdhaarCardState(
    data: _initial,
    amountText: _paiseToInput(_initial.amountPaise),
  );

  void setBorrowerName(String value) {
    state = state.copyWith(
      data: state.data.copyWith(borrowerName: value),
      lastError: null,
    );
  }

  void setAmountText(String value) {
    final parsed = parsePaise(value);
    state = state.copyWith(
      amountText: value,
      data: parsed != null && parsed >= 0
          ? state.data.copyWith(amountPaise: parsed)
          : state.data,
      lastError: null,
    );
  }

  void setCurrency(String currency) {
    state = state.copyWith(
      data: state.data.copyWith(currency: currency),
      lastError: null,
    );
  }

  void setDueDate(DateTime? dueDate) {
    state = state.copyWith(
      data: state.data.copyWith(dueDate: dueDate),
      lastError: null,
    );
  }

  void setNote(String value) {
    state = state.copyWith(
      data: state.data.copyWith(note: value),
      lastError: null,
    );
  }

  void setPreset(UdhaarCardPreset preset) {
    state = state.copyWith(
      data: state.data.copyWith(preset: preset),
      lastError: null,
    );
  }

  void setPixelRatio(double ratio) {
    state = state.copyWith(
      pixelRatio: ratio.clamp(1.0, kUdhaarCardMaxPixelRatio),
      lastError: null,
    );
  }

  void clearError() {
    if (state.lastError != null) state = state.copyWith(lastError: null);
  }

  /// Synchronous double-tap guard + mounted check + typed error capture.
  Future<bool> exportAndShare({
    required GlobalKey boundaryKey,
    required bool Function() isMounted,
  }) async {
    if (state.isExporting) return false;
    if (!isMounted()) return false;

    state = state.copyWith(isExporting: true, lastError: null);
    try {
      final exporter = ref.read(udhaarCardExporterProvider);
      final file = await exporter.exportAndShare(
        boundaryKey: boundaryKey,
        data: state.data,
        pixelRatio: state.pixelRatio,
        isMounted: isMounted,
      );
      if (!ref.mounted) return false;
      state = state.copyWith(
        isExporting: false,
        lastError: null,
        lastSharedPath: file.path,
      );
      return true;
    } on UdhaarCardExportException catch (error) {
      if (!ref.mounted) return false;
      state = state.copyWith(isExporting: false, lastError: error);
      return false;
    } catch (error) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isExporting: false,
        lastError: UdhaarCardExportException(
          UdhaarCardExportError.shareFailed,
          'Unexpected error while sharing the card.',
          cause: error,
        ),
      );
      return false;
    }
  }

  static String _paiseToInput(int paise) {
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final rest = abs % 100;
    return rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}';
  }
}

/// Family provider keyed by initial [UdhaarCardData] so each screen instance
/// has its own isolated live-editing state.
final udhaarCardControllerProvider = NotifierProvider.autoDispose
    .family<UdhaarCardController, UdhaarCardState, UdhaarCardData>(
      UdhaarCardController.new,
    );
