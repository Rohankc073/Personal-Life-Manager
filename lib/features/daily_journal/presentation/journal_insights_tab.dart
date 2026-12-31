import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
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
                  icon: Icons.local_fire_department_outlined,
                  label: 'Streak',
                  value: '${insights.streakDays}d',
                  color: Colors.deepOrange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.emoji_events_outlined,
                  label: 'Wins',
                  value: '${insights.totalWins}',
                  color: Colors.green.shade700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.menu_book_outlined,
                  label: 'Days',
                  value: '${insights.totalEntries}',
                  color: theme.colorScheme.primary,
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
                  Text('Next-day plans', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: insights.completionRate,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text('Completed: ${insights.completedPlans}'),
                      Text('Carried over: ${insights.carriedOverPlans}'),
                      Text('Upcoming: ${insights.upcomingPlans}'),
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
                        Chip(
                          avatar: Icon(insights.dominantMood!.icon, size: 16),
                          label: Text(insights.dominantMood!.label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (insights.moodCounts.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final e in insights.moodCounts.entries)
                          Chip(
                            avatar: Icon(
                              e.key.icon,
                              size: 15,
                              color: e.key.color,
                            ),
                            label: Text('${e.key.label} (${e.value})'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (insights.moodTrend.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Log mood tags in your reflections to see trends here.',
                      ),
                    )
                  else
                    Semantics(
                      label:
                          'Mood trend chart over ${insights.moodTrend.length} days'
                          '${insights.dominantMood != null ? ', dominant mood ${insights.dominantMood!.label}' : ''}',
                      child: SizedBox(
                        height: 180,
                        child: LineChart(
                          LineChartData(
                            minY: 1,
                            maxY: 5,
                            gridData: const FlGridData(show: true),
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
                                        style: const TextStyle(fontSize: 10),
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
                                color: theme.colorScheme.primary,
                                dotData: const FlDotData(show: true),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.12,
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
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}
