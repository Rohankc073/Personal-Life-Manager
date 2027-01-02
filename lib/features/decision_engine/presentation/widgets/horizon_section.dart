import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/app_components.dart';

/// 10-10-10 quick check + Aaj / 1-Year / 5-Year impact horizon simulator.
class HorizonSection extends StatelessWidget {
  const HorizonSection({
    super.key,
    required this.todayController,
    required this.tenMinController,
    required this.tenMonthController,
    required this.tenYearController,
    required this.oneYearController,
    required this.fiveYearController,
  });

  final TextEditingController todayController;
  final TextEditingController tenMinController;
  final TextEditingController tenMonthController;
  final TextEditingController tenYearController;
  final TextEditingController oneYearController;
  final TextEditingController fiveYearController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: AppTheme.goldContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.45)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 20,
                  color: AppTheme.slate,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Aaj, 1 saal baad, aur 5 saal baad is faisle ka kya asar '
                    'hoga? Future view likhne se short-term emotion shaant '
                    'hota hai.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.slate,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _HorizonCard(
          badge: 'Aaj (Today)',
          badgeColor: AppTheme.accentBlue,
          badgeBg: AppTheme.accentBlueBg,
          subtitle: 'Is faisle se aaj mood, time, aur pocket par kya asar?',
          hint: 'e.g. Thoda tension hoga, par clarity milegi…',
          controller: todayController,
        ),
        const SizedBox(height: 10),
        _HorizonCard(
          badge: '1 Saal Baad',
          badgeColor: AppTheme.slate,
          badgeBg: AppTheme.goldContainer,
          subtitle: '1 year later — daily life aur progress kaisa dikhega?',
          hint: 'e.g. Naye skill seekh chuka hunga, budget stable hoga…',
          controller: oneYearController,
        ),
        const SizedBox(height: 10),
        _HorizonCard(
          badge: '5 Saal Baad',
          badgeColor: AppTheme.receivable,
          badgeBg: AppTheme.receivableBg,
          subtitle: '5 years later — kya is faisle par garv ya regret hoga?',
          hint: 'e.g. Family secure hogi aur regret zero hoga…',
          controller: fiveYearController,
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '10-10-10 Rule (Quick Check)',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Faisla lene ke baad aapko kaisa lagega?',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tenMinController,
                  decoration: const InputDecoration(
                    labelText: '10 minutes baad',
                    hintText: 'Instant reaction / feeling',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tenMonthController,
                  decoration: const InputDecoration(
                    labelText: '10 mahine baad',
                    hintText: 'Medium-term reality',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tenYearController,
                  decoration: const InputDecoration(
                    labelText: '10 saal baad',
                    hintText: 'Does this still matter in 10 years?',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HorizonCard extends StatelessWidget {
  const _HorizonCard({
    required this.badge,
    required this.badgeColor,
    required this.badgeBg,
    required this.subtitle,
    required this.hint,
    required this.controller,
  });

  final String badge;
  final Color badgeColor;
  final Color badgeBg;
  final String subtitle;
  final String hint;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill(
              label: badge,
              color: badgeColor,
              backgroundColor: badgeBg,
            ),
            const SizedBox(height: 6),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              maxLines: 3,
              minLines: 2,
              decoration: InputDecoration(hintText: hint),
            ),
          ],
        ),
      ),
    );
  }
}
