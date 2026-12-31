import '../../../core/database/app_database.dart';
import 'journal_models.dart';

/// Pure, deterministic calculator for local weekly and monthly journal insights.
abstract final class JournalInsightsCalculator {
  /// Default chart score (1..5) mapped from mood when energyScore is absent.
  static double scoreForMood(JournalMood mood, int? energyScore) {
    if (energyScore != null && energyScore >= 1 && energyScore <= 5) {
      return energyScore.toDouble();
    }
    return switch (mood) {
      JournalMood.productive => 5.0,
      JournalMood.happy => 4.5,
      JournalMood.calm => 3.5,
      JournalMood.stressed => 2.0,
      JournalMood.tired => 2.0,
    };
  }

  static JournalInsights compute({
    required List<DailyJournal> journals,
    required List<TasksReminder> journalTasks,
    required int periodDays,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final windowStart = today.subtract(Duration(days: periodDays - 1));

    // Distinct active journal dates for streak calculation.
    final activeDays = <DateTime>{};
    for (final j in journals) {
      if (j.isDeleted) continue;
      final parsed = parseJournalDate(j.entryDate);
      if (parsed != null) activeDays.add(parsed);
    }
    final streak = _calculateStreak(activeDays, today);

    // Filter journals within [windowStart, today].
    var totalEntries = 0;
    var totalWins = 0;
    final moodCounts = <JournalMood, int>{};
    final perDayScores = <DateTime, ({JournalMood mood, List<double> scores})>{};

    for (final j in journals) {
      if (j.isDeleted) continue;
      final day = parseJournalDate(j.entryDate);
      if (day == null || day.isBefore(windowStart) || day.isAfter(today)) {
        continue;
      }
      totalEntries++;
      totalWins += JournalExtraction.decodeStringList(j.goodDeedsJson).length;

      final mood = JournalMoodX.fromRaw(j.moodTag);
      if (mood != null) {
        moodCounts[mood] = (moodCounts[mood] ?? 0) + 1;
        final s = scoreForMood(mood, j.energyScore);
        final existing = perDayScores[day];
        if (existing == null) {
          perDayScores[day] = (mood: mood, scores: [s]);
        } else {
          existing.scores.add(s);
        }
      }
    }

    JournalMood? dominantMood;
    var bestCount = 0;
    for (final e in moodCounts.entries) {
      if (e.value > bestCount) {
        bestCount = e.value;
        dominantMood = e.key;
      }
    }

    final trendKeys = perDayScores.keys.toList()..sort();
    final moodTrend = [
      for (final day in trendKeys)
        MoodTrendPoint(
          date: day,
          mood: perDayScores[day]!.mood,
          score:
              perDayScores[day]!.scores.reduce((a, b) => a + b) /
              perDayScores[day]!.scores.length,
        ),
    ];

    // Completed vs carried-over next-day plans within [windowStart, tomorrow].
    final tomorrow = today.add(const Duration(days: 1));
    var completed = 0;
    var carriedOver = 0;
    var upcoming = 0;
    for (final t in journalTasks) {
      if (t.isDeleted || t.sourceType != 'journal') continue;
      final dueLocal = t.dueAt.toLocal();
      final dueDay = DateTime(dueLocal.year, dueLocal.month, dueLocal.day);
      if (dueDay.isBefore(windowStart) || dueDay.isAfter(tomorrow)) continue;
      if (t.isCompleted) {
        completed++;
      } else if (dueDay.isBefore(today)) {
        carriedOver++;
      } else {
        upcoming++;
      }
    }

    return JournalInsights(
      periodDays: periodDays,
      streakDays: streak,
      totalEntries: totalEntries,
      totalWins: totalWins,
      moodCounts: moodCounts,
      dominantMood: dominantMood,
      moodTrend: moodTrend,
      completedPlans: completed,
      carriedOverPlans: carriedOver,
      upcomingPlans: upcoming,
    );
  }

  /// Counts consecutive journal days ending today (or yesterday if today
  /// hasn't been logged yet so morning users keep their active streak).
  static int _calculateStreak(Set<DateTime> activeDays, DateTime today) {
    if (activeDays.isEmpty) return 0;
    var cursor = activeDays.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    var streak = 0;
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
