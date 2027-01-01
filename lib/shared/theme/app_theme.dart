import 'package:flutter/material.dart';

/// Refined Slate / Gold / Warm Off-White design system for PLM.
/// Bundles NotoSans with NotoSansDevanagari fallback for crisp Hindi & English.
abstract final class AppTheme {
  static const slate = Color(0xFF182230);
  static const slateSoft = Color(0xFF2B3A4E);
  static const gold = Color(0xFFC9A227);
  static const goldContainer = Color(0xFFF6EFD7);
  static const offWhite = Color(0xFFF8F6F1);
  static const cardWhite = Color(0xFFFFFFFF);
  static const border = Color(0xFFE7E2D8);
  static const mutedText = Color(0xFF647082);

  // Semantic Khata colors (high contrast for Lena / Dena cards).
  static const receivable = Color(0xFF13794A);
  static const receivableBg = Color(0xFFE8F6EE);
  static const receivableBorder = Color(0xFFB7E1C8);

  static const payable = Color(0xFFB42318);
  static const payableBg = Color(0xFFFDECEB);
  static const payableBorder = Color(0xFFF5C2BE);

  // Supporting module accents.
  static const accentBlue = Color(0xFF2E5AA8);
  static const accentBlueBg = Color(0xFFECF2FD);
  static const accentPurple = Color(0xFF6B3FA0);
  static const accentPurpleBg = Color(0xFFF3EEFA);

  static const double radiusMd = 14;
  static const double radiusLg = 20;
  static const double radiusXl = 28;

  static const List<String> fontFallback = ['NotoSansDevanagari'];

  static final ThemeData light = (() {
    final scheme = ColorScheme.fromSeed(
      seedColor: slate,
      primary: slate,
      onPrimary: Colors.white,
      secondary: gold,
      onSecondary: slate,
      surface: offWhite,
      onSurface: slate,
      error: payable,
      outlineVariant: border,
    );

    final baseText = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'NotoSans',
    ).textTheme.apply(
      fontFamily: 'NotoSans',
      fontFamilyFallback: fontFallback,
      bodyColor: slate,
      displayColor: slate,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: offWhite,
      fontFamily: 'NotoSans',
      textTheme: baseText.copyWith(
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        labelLarge: baseText.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        bodySmall: baseText.bodySmall?.copyWith(
          color: mutedText,
          height: 1.35,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: offWhite,
        foregroundColor: slate,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: slate,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: border),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: goldContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? slate : mutedText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? slate : mutedText,
            size: 22,
          );
        }),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: slate,
        unselectedLabelColor: mutedText,
        indicatorColor: gold,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: border,
        labelStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardWhite,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: slate, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: border),
        ),
        selectedColor: goldContainer,
        backgroundColor: cardWhite,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: slate,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: slate,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'NotoSans',
            fontFamilyFallback: fontFallback,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: slate,
          minimumSize: const Size(0, 44),
          side: const BorderSide(color: border),
          backgroundColor: cardWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: const WidgetStatePropertyAll(BorderSide(color: border)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected)
                ? goldContainer
                : cardWhite;
          }),
          foregroundColor: const WidgetStatePropertyAll(slate),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: offWhite,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusXl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: slate,
        contentTextStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontFamilyFallback: fontFallback,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
    );
  })();
}
