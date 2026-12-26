import 'package:flutter/material.dart';

/// Slate / Gold / Off-white, per the blueprint.
abstract final class AppTheme {
  static const slate = Color(0xFF1F2A37);
  static const gold = Color(0xFFC9A227);
  static const offWhite = Color(0xFFFAF8F3);
  static const receivable = Color(0xFF1B7F4B);
  static const payable = Color(0xFFB3261E);

  static final light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: slate,
      secondary: gold,
      surface: offWhite,
    ),
    scaffoldBackgroundColor: offWhite,
  );
}
