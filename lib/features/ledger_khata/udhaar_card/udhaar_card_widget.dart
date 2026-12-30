import 'package:flutter/material.dart';

import 'udhaar_card_models.dart';

/// Primary Latin font + bundled Devanagari/Nepali fallback registered in
/// `pubspec.yaml`. Ensures crisp, identical shaping on all devices and tests.
const String kUdhaarFontFamily = 'NotoSans';
const List<String> kUdhaarFontFallbacks = ['NotoSansDevanagari'];

/// Wraps [UdhaarCardWidget] at fixed logical export dimensions inside a
/// [RepaintBoundary] ready for high-DPI PNG capture.
class UdhaarCardCaptureFrame extends StatelessWidget {
  const UdhaarCardCaptureFrame({
    super.key,
    required this.boundaryKey,
    required this.data,
  });

  final GlobalKey boundaryKey;
  final UdhaarCardData data;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundaryKey,
      child: SizedBox(
        width: kUdhaarCardLogicalWidth,
        height: kUdhaarCardLogicalHeight,
        child: UdhaarCardWidget(data: data),
      ),
    );
  }
}

/// Pure, side-effect-free WhatsApp Udhaar card widget.
///
/// Zero database, provider, network, or platform-plugin dependencies. Uses
/// fixed logical dimensions, [FittedBox], [maxLines], and [TextOverflow.ellipsis]
/// so extreme names, long notes, or huge balances never overflow.
class UdhaarCardWidget extends StatelessWidget {
  const UdhaarCardWidget({super.key, required this.data});

  final UdhaarCardData data;

  TextStyle _style({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => TextStyle(
    fontFamily: kUdhaarFontFamily,
    fontFamilyFallback: kUdhaarFontFallbacks,
    locale: data.locale,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  @override
  Widget build(BuildContext context) {
    final spec = data.preset.theme;
    final note = data.displayNote;

    return Directionality(
      textDirection: data.textDirection,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: kUdhaarCardLogicalWidth,
          height: kUdhaarCardLogicalHeight,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: spec.gradientColors,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: spec.borderColor, width: 1.5),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -38,
                top: -38,
                child: _DecorCircle(size: 136, color: spec.watermarkColor),
              ),
              Positioned(
                left: -28,
                bottom: 36,
                child: _DecorCircle(size: 92, color: spec.watermarkColor),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeaderRow(spec: spec, styleBuilder: _style),
                    const SizedBox(height: 18),
                    Text(
                      'TO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _style(
                        size: 11,
                        weight: FontWeight.w700,
                        color: spec.textSecondary,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      data.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _style(
                        size: 22,
                        weight: FontWeight.w700,
                        color: spec.textPrimary,
                        height: 1.18,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _AmountPanel(
                      spec: spec,
                      amountText: data.formattedAmount,
                      styleBuilder: _style,
                    ),
                    const SizedBox(height: 14),
                    _MetaRow(
                      icon: Icons.event_outlined,
                      label: spec.dueDateLabel,
                      value: data.formattedDueDate,
                      spec: spec,
                      styleBuilder: _style,
                    ),
                    if (note != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: spec.surfaceColor.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: spec.borderColor.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          note,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: _style(
                            size: 12.5,
                            color: spec.textPrimary,
                            height: 1.32,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      spec.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _style(
                        size: 11.5,
                        color: spec.textSecondary,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: spec.borderColor.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        kUdhaarCardFooter,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: _style(
                          size: 10.5,
                          weight: FontWeight.w700,
                          color: spec.textSecondary,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _StyleFn =
    TextStyle Function({
      double size,
      FontWeight weight,
      Color? color,
      double? height,
      double? letterSpacing,
    });

class _DecorCircle extends StatelessWidget {
  const _DecorCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.spec, required this.styleBuilder});

  final UdhaarCardThemeSpec spec;
  final _StyleFn styleBuilder;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: spec.badgeBackground,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(spec.badgeIcon, size: 14, color: spec.badgeForeground),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    spec.badgeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: styleBuilder(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: spec.badgeForeground,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'PLM',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: styleBuilder(
            size: 13,
            weight: FontWeight.w700,
            color: spec.accentColor,
            letterSpacing: 1.0,
          ),
        ),
      ],
    );
  }
}

class _AmountPanel extends StatelessWidget {
  const _AmountPanel({
    required this.spec,
    required this.amountText,
    required this.styleBuilder,
  });

  final UdhaarCardThemeSpec spec;
  final String amountText;
  final _StyleFn styleBuilder;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: spec.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: spec.borderColor.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            spec.amountHeading.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: styleBuilder(
              size: 10.5,
              weight: FontWeight.w700,
              color: spec.textSecondary,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                amountText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: styleBuilder(
                  size: 36,
                  weight: FontWeight.w700,
                  color: spec.accentColor,
                  height: 1.05,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.spec,
    required this.styleBuilder,
  });

  final IconData icon;
  final String label;
  final String value;
  final UdhaarCardThemeSpec spec;
  final _StyleFn styleBuilder;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: spec.accentColor),
        const SizedBox(width: 8),
        Text(
          '$label:',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: styleBuilder(
            size: 12.5,
            weight: FontWeight.w700,
            color: spec.textSecondary,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: styleBuilder(
              size: 12.5,
              weight: FontWeight.w700,
              color: spec.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
