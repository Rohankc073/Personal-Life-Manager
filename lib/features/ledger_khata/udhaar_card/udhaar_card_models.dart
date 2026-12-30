import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/money/money.dart';

/// Fixed logical export size (4:5 portrait — crisp in WhatsApp previews).
/// At `pixelRatio: 3.0`, exports at exactly 1080 × 1350 px.
const double kUdhaarCardLogicalWidth = 360.0;
const double kUdhaarCardLogicalHeight = 450.0;
const double kUdhaarCardDefaultPixelRatio = 3.0;
const double kUdhaarCardMaxPixelRatio = 3.0;
const String kUdhaarCardFooter =
    'Sent via PLM — Apna Hisab & Din Bol Kar Likhein';

/// Visual and semantic preset for the shareable Udhaar card.
enum UdhaarCardPreset { politeReminder, overdue, settledReceipt }

/// Immutable styling tokens derived from a [UdhaarCardPreset].
class UdhaarCardThemeSpec {
  const UdhaarCardThemeSpec({
    required this.presetLabel,
    required this.badgeLabel,
    required this.badgeIcon,
    required this.amountHeading,
    required this.dueDateLabel,
    required this.subtitle,
    required this.gradientColors,
    required this.borderColor,
    required this.accentColor,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.surfaceColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.watermarkColor,
  });

  final String presetLabel;
  final String badgeLabel;
  final IconData badgeIcon;
  final String amountHeading;
  final String dueDateLabel;
  final String subtitle;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color accentColor;
  final Color badgeBackground;
  final Color badgeForeground;
  final Color surfaceColor;
  final Color textPrimary;
  final Color textSecondary;
  final Color watermarkColor;
}

extension UdhaarCardPresetSpec on UdhaarCardPreset {
  UdhaarCardThemeSpec get theme => switch (this) {
    UdhaarCardPreset.politeReminder => const UdhaarCardThemeSpec(
      presetLabel: 'Polite',
      badgeLabel: 'POLITE REMINDER',
      badgeIcon: Icons.handshake_outlined,
      amountHeading: 'Pending balance',
      dueDateLabel: 'Due date',
      subtitle: 'Friendly reminder regarding our khata entry.',
      gradientColors: [Color(0xFFF3FBF7), Color(0xFFE3F5EC)],
      borderColor: Color(0xFF9AD3B8),
      accentColor: Color(0xFF0F6B4B),
      badgeBackground: Color(0xFFD2EFE0),
      badgeForeground: Color(0xFF0C563C),
      surfaceColor: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF102A20),
      textSecondary: Color(0xFF476357),
      watermarkColor: Color(0x140F6B4B),
    ),
    UdhaarCardPreset.overdue => const UdhaarCardThemeSpec(
      presetLabel: 'Overdue',
      badgeLabel: 'PAYMENT OVERDUE',
      badgeIcon: Icons.schedule_outlined,
      amountHeading: 'Overdue amount',
      dueDateLabel: 'Was due on',
      subtitle: 'Kindly settle this balance at your earliest convenience.',
      gradientColors: [Color(0xFFFFF6F3), Color(0xFFFCE6E0)],
      borderColor: Color(0xFFE9A89B),
      accentColor: Color(0xFFB33225),
      badgeBackground: Color(0xFFF9D8D1),
      badgeForeground: Color(0xFF8C2117),
      surfaceColor: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF2D1210),
      textSecondary: Color(0xFF6B423D),
      watermarkColor: Color(0x12B33225),
    ),
    UdhaarCardPreset.settledReceipt => const UdhaarCardThemeSpec(
      presetLabel: 'Settled',
      badgeLabel: 'SETTLED RECEIPT',
      badgeIcon: Icons.verified_outlined,
      amountHeading: 'Amount settled',
      dueDateLabel: 'Settled on',
      subtitle: 'Thank you! This balance is marked as cleared.',
      gradientColors: [Color(0xFFF3F8FF), Color(0xFFE2EEFD)],
      borderColor: Color(0xFF9DC0EE),
      accentColor: Color(0xFF1B4F9C),
      badgeBackground: Color(0xFFD5E6FB),
      badgeForeground: Color(0xFF153D7A),
      surfaceColor: Color(0xFFFFFFFF),
      textPrimary: Color(0xFF102038),
      textSecondary: Color(0xFF445A7A),
      watermarkColor: Color(0x121B4F9C),
    ),
  };
}

/// Supported display currency prefixes for the card amount.
const List<String> kUdhaarCurrencies = ['₹', 'Rs.', 'NPR'];

/// Immutable payload rendered inside the shareable Udhaar card.
@immutable
class UdhaarCardData {
  const UdhaarCardData({
    required this.borrowerName,
    required this.amountPaise,
    this.currency = '₹',
    this.dueDate,
    this.note,
    this.preset = UdhaarCardPreset.politeReminder,
    this.locale = const Locale('en', 'IN'),
    this.textDirection = TextDirection.ltr,
  });

  final String borrowerName;
  final int amountPaise;
  final String currency;
  final DateTime? dueDate;
  final String? note;
  final UdhaarCardPreset preset;
  final Locale locale;
  final TextDirection textDirection;

  String get displayName {
    final trimmed = borrowerName.trim();
    return trimmed.isEmpty ? '—' : trimmed;
  }

  String? get displayNote {
    final trimmed = note?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Formats integer paise using Indian digit grouping and the selected
  /// currency/unit without floating-point rounding.
  String get formattedAmount {
    final safePaise = amountPaise < 0 ? amountPaise.abs() : amountPaise;
    final inr = formatPaise(safePaise); // e.g. ₹12,34,567.50
    if (currency == '₹') return inr;
    return '$currency ${inr.substring(1)}';
  }

  /// Deterministic date string using the card's explicit locale.
  String get formattedDueDate {
    final date = dueDate;
    if (date == null) return 'Not specified';
    final local = date.toLocal();
    final localeName = locale.countryCode == null
        ? locale.languageCode
        : '${locale.languageCode}_${locale.countryCode}';
    try {
      return DateFormat('dd MMM yyyy', localeName).format(local);
    } catch (_) {
      return DateFormat('dd MMM yyyy').format(local);
    }
  }

  /// Plain-text companion message passed alongside the PNG in `ShareParams`.
  String get shareCaption {
    final theme = preset.theme;
    final lines = <String>[
      '${theme.badgeLabel}: $formattedAmount ($displayName)',
      if (dueDate != null) '${theme.dueDateLabel}: $formattedDueDate',
      if (displayNote != null) 'Note: $displayNote',
      '',
      kUdhaarCardFooter,
    ];
    return lines.join('\n');
  }

  /// Deterministic 64-bit FNV-1a hex hash used to name the temp PNG file.
  String get cacheKey {
    final raw = [
      borrowerName.trim(),
      amountPaise.toString(),
      currency,
      dueDate?.toIso8601String() ?? '',
      note?.trim() ?? '',
      preset.name,
      locale.toLanguageTag(),
      textDirection.name,
    ].join('|');
    var hash = 0x811c9dc5;
    for (final code in raw.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  UdhaarCardData copyWith({
    String? borrowerName,
    int? amountPaise,
    String? currency,
    Object? dueDate = _unset,
    Object? note = _unset,
    UdhaarCardPreset? preset,
    Locale? locale,
    TextDirection? textDirection,
  }) {
    return UdhaarCardData(
      borrowerName: borrowerName ?? this.borrowerName,
      amountPaise: amountPaise ?? this.amountPaise,
      currency: currency ?? this.currency,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      note: identical(note, _unset) ? this.note : note as String?,
      preset: preset ?? this.preset,
      locale: locale ?? this.locale,
      textDirection: textDirection ?? this.textDirection,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UdhaarCardData &&
          other.displayName == displayName &&
          other.amountPaise == amountPaise &&
          other.currency == currency &&
          other.dueDate == dueDate &&
          other.displayNote == displayNote &&
          other.preset == preset &&
          other.locale == locale &&
          other.textDirection == textDirection;

  @override
  int get hashCode => Object.hash(
    displayName,
    amountPaise,
    currency,
    dueDate,
    displayNote,
    preset,
    locale,
    textDirection,
  );

  static const _unset = Object();
}

/// Typed failure categories surfaced by the export/share pipeline.
enum UdhaarCardExportError {
  alreadyBusy,
  disposed,
  boundaryMissing,
  notPainted,
  encodeFailed,
  ioFailed,
  shareFailed,
}

/// Typed exception thrown by [UdhaarCardExporter] on export or share failures.
class UdhaarCardExportException implements Exception {
  const UdhaarCardExportException(this.error, this.message, {this.cause});

  final UdhaarCardExportError error;
  final String message;
  final Object? cause;

  @override
  String toString() => 'UdhaarCardExportException(${error.name}): $message';
}
