import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../data/journal_repository.dart';
import '../domain/journal_models.dart';

class JournalInsightsTab extends ConsumerStatefulWidget {
  const JournalInsightsTab({super.key});

  @override
  ConsumerState<JournalInsightsTab> createState() => _JournalInsightsTabState();
}

class _JournalInsightsTabState extends ConsumerState<JournalInsightsTab> {
  int _periodDays = 7;

  @override
  Widget build(BuildContext context) {
    final insightsAsync = ref.watch(journalInsightsProvider(_periodDays));
    final theme = Theme.of(context);

    return insightsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Insights error: $e')),
      data: (insights) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Center(
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('Weekly (7d)')),
                ButtonSegment(value: 30, label: Text('Monthly (30d)')),
              ],
              selected: {_periodDays},
              onSelectionChanged: (set) =>
                  setState(() => _periodDays = set.first),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.local_fire_department_rounded,
                  label: 'Streak',
                  value: '${insights.streakDays}d',
                  color: const Color(0xFFD9531E),
                  background: const Color(0xFFFEF0EA),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.emoji_events_rounded,
                  label: 'Wins',
                  value: '${insights.totalWins}',
                  color: AppTheme.receivable,
                  background: AppTheme.receivableBg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.menu_book_rounded,
                  label: 'Days',
                  value: '${insights.totalEntries}',
                  color: AppTheme.slate,
                  background: AppTheme.goldContainer,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Next-day plans',
                        style: theme.textTheme.titleMedium,
                      ),
                      const Spacer(),
                      Text(
                        '${(insights.completionRate * 100).round()}%',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppTheme.receivable,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: insights.completionRate,
                      minHeight: 8,
                      backgroundColor: AppTheme.border,
                      valueColor: const AlwaysStoppedAnimation(
                        AppTheme.receivable,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      StatusPill(
                        label: 'Completed: ${insights.completedPlans}',
                        color: AppTheme.receivable,
                        backgroundColor: AppTheme.receivableBg,
                      ),
                      StatusPill(
                        label: 'Carried over: ${insights.carriedOverPlans}',
                        color: AppTheme.payable,
                        backgroundColor: AppTheme.payableBg,
                      ),
                      StatusPill(
                        label: 'Upcoming: ${insights.upcomingPlans}',
                        color: AppTheme.slate,
                        backgroundColor: AppTheme.goldContainer,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Mood trend',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (insights.dominantMood != null)
                        StatusPill(
                          label: insights.dominantMood!.label,
                          icon: insights.dominantMood!.icon,
                          color: insights.dominantMood!.color,
                          backgroundColor: insights.dominantMood!.color
                              .withValues(alpha: 0.12),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (insights.moodCounts.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in insights.moodCounts.entries)
                          StatusPill(
                            label: '${e.key.label} (${e.value})',
                            icon: e.key.icon,
                            color: e.key.color,
                            backgroundColor: e.key.color.withValues(
                              alpha: 0.12,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (insights.moodTrend.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Log mood tags in your reflections to see trends here.',
                        style: TextStyle(color: AppTheme.mutedText),
                      ),
                    )
                  else
                    Semantics(
                      label:
                          'Mood trend chart over ${insights.moodTrend.length} days'
                          '${insights.dominantMood != null ? ', dominant mood ${insights.dominantMood!.label}' : ''}',
                      child: SizedBox(
                        height: 185,
                        child: LineChart(
                          LineChartData(
                            minY: 1,
                            maxY: 5,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              getDrawingHorizontalLine: (_) => const FlLine(
                                color: AppTheme.border,
                                strokeWidth: 1,
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: const AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: 1,
                                  reservedSize: 28,
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 28,
                                  interval: (insights.moodTrend.length / 4)
                                      .ceilToDouble()
                                      .clamp(1, 30),
                                  getTitlesWidget: (value, meta) {
                                    final idx = value.round();
                                    if (idx < 0 ||
                                        idx >= insights.moodTrend.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        DateFormat('dd/MM').format(
                                          insights.moodTrend[idx].date,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppTheme.mutedText,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            lineBarsData: [
                              LineChartBarData(
                                spots: [
                                  for (
                                    var i = 0;
                                    i < insights.moodTrend.length;
                                    i++
                                  )
                                    FlSpot(
                                      i.toDouble(),
                                      insights.moodTrend[i].score,
                                    ),
                                ],
                                isCurved: true,
                                barWidth: 3,
                                color: AppTheme.slate,
                                dotData: const FlDotData(show: true),
                                belowBarData: BarAreaData(
                                  show: true,
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      AppTheme.gold.withValues(alpha: 0.30),
                                      AppTheme.gold.withValues(alpha: 0.02),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
