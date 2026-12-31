import 'dart:convert';

import 'package:flutter/material.dart';

/// Canonical mood tags for end-of-day journal reflections.
enum JournalMood { calm, happy, productive, stressed, tired }

extension JournalMoodX on JournalMood {
  String get label => switch (this) {
    JournalMood.calm => 'Calm',
    JournalMood.happy => 'Happy',
    JournalMood.productive => 'Productive',
    JournalMood.stressed => 'Stressed',
    JournalMood.tired => 'Tired',
  };

  IconData get icon => switch (this) {
    JournalMood.calm => Icons.spa_outlined,
    JournalMood.happy => Icons.sentiment_satisfied_alt_outlined,
    JournalMood.productive => Icons.bolt_outlined,
    JournalMood.stressed => Icons.warning_amber_outlined,
    JournalMood.tired => Icons.bedtime_outlined,
  };

  Color get color => switch (this) {
    JournalMood.calm => const Color(0xFF0E7490),
    JournalMood.happy => const Color(0xFF15803D),
    JournalMood.productive => const Color(0xFF1D4ED8),
    JournalMood.stressed => const Color(0xFFB91C1C),
    JournalMood.tired => const Color(0xFF6D28D9),
  };

  /// Maps free-text mood words (English/Hinglish/Devanagari) to [JournalMood].
  static JournalMood? fromRaw(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return null;
    return switch (clean) {
      'calm' || 'peaceful' || 'shant' || 'shaant' || 'relaxed' || 'शांत' =>
        JournalMood.calm,
      'happy' || 'good' || 'great' || 'khush' || 'accha' || 'achha' ||
      'खुश' || 'अच्छा' => JournalMood.happy,
      'productive' || 'focused' || 'busy' || 'accomplished' ||
      'mehnat' || 'kaam' || 'प्रोडक्टिव' => JournalMood.productive,
      'stressed' || 'anxious' || 'tension' || 'tensed' || 'angry' || 'sad' ||
      'worried' || 'तनाव' || 'परेशान' => JournalMood.stressed,
      'tired' || 'exhausted' || 'sleepy' || 'thaka' || 'thakan' ||
      'थका' || 'थकान' => JournalMood.tired,
      _ => null,
    };
  }
}

/// Structured output extracted from a voice or text journal reflection.
@immutable
class JournalExtraction {
  const JournalExtraction({
    required this.rawTranscript,
    this.events = const [],
    this.goodDeeds = const [],
    this.mood,
    this.energyScore,
    this.nextDayPlan = const [],
    this.usedLlm = false,
  });

  final String rawTranscript;
  final List<String> events;
  final List<String> goodDeeds;
  final JournalMood? mood;

  /// Optional self-reported energy level (1..5).
  final int? energyScore;
  final List<String> nextDayPlan;
  final bool usedLlm;

  bool get hasStructuredContent =>
      events.isNotEmpty ||
      goodDeeds.isNotEmpty ||
      mood != null ||
      energyScore != null ||
      nextDayPlan.isNotEmpty;

  JournalExtraction copyWith({
    String? rawTranscript,
    List<String>? events,
    List<String>? goodDeeds,
    Object? mood = _unset,
    Object? energyScore = _unset,
    List<String>? nextDayPlan,
    bool? usedLlm,
  }) {
    return JournalExtraction(
      rawTranscript: rawTranscript ?? this.rawTranscript,
      events: events ?? this.events,
      goodDeeds: goodDeeds ?? this.goodDeeds,
      mood: identical(mood, _unset) ? this.mood : mood as JournalMood?,
      energyScore: identical(energyScore, _unset)
          ? this.energyScore
          : energyScore as int?,
      nextDayPlan: nextDayPlan ?? this.nextDayPlan,
      usedLlm: usedLlm ?? this.usedLlm,
    );
  }

  /// Safely decodes a JSON array string stored in Drift (`summaryEvents`,
  /// `goodDeedsJson`, `nextDayPlanJson`). Handles plain text fallback too.
  static List<String> decodeStringList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return [
          for (final item in decoded)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
      if (decoded is String && decoded.trim().isNotEmpty) {
        return [decoded.trim()];
      }
    } catch (_) {
      return [raw.trim()];
    }
    return const [];
  }

  static String encodeStringList(List<String> items) => jsonEncode([
    for (final item in items)
      if (item.trim().isNotEmpty) item.trim(),
  ]);

  static const _unset = Object();
}

/// Formats a [DateTime] as local `YYYY-MM-DD` matching `daily_journals.entry_date`.
String formatJournalDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

/// Parses a `YYYY-MM-DD` entry date string safely.
DateTime? parseJournalDate(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// Canonical comparison key for deduplicating events, wins, and next-day To-Dos.
String normalizeJournalItemKey(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[.,!?;:()\[\]{}।]+'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Category of an item inside the unified daily timeline.
enum TimelineItemType { journal, expense, bill, decision, todo }

/// One chronological row in the unified daily timeline.
@immutable
class TimelineItem {
  const TimelineItem({
    required this.id,
    required this.type,
    required this.timestamp,
    required this.title,
    this.subtitle,
    this.mood,
    this.energyScore,
    this.events = const [],
    this.goodDeeds = const [],
    this.nextDayPlan = const [],
    this.isCompleted,
    this.amountPaise,
    this.rawId,
  });

  final String id;
  final TimelineItemType type;
  final DateTime timestamp;
  final String title;
  final String? subtitle;
  final JournalMood? mood;
  final int? energyScore;
  final List<String> events;
  final List<String> goodDeeds;
  final List<String> nextDayPlan;
  final bool? isCompleted;
  final int? amountPaise;
  final String? rawId;
}

/// One data point for the local mood trend chart.
@immutable
class MoodTrendPoint {
  const MoodTrendPoint({
    required this.date,
    required this.mood,
    required this.score,
  });

  final DateTime date;
  final JournalMood mood;

  /// Numeric positivity/energy score (1..5) for trend plotting.
  final double score;
}

/// Locally computed weekly or monthly journal insights.
@immutable
class JournalInsights {
  const JournalInsights({
    required this.periodDays,
    required this.streakDays,
    required this.totalEntries,
    required this.totalWins,
    required this.moodCounts,
    required this.dominantMood,
    required this.moodTrend,
    required this.completedPlans,
    required this.carriedOverPlans,
    required this.upcomingPlans,
  });

  final int periodDays;
  final int streakDays;
  final int totalEntries;
  final int totalWins;
  final Map<JournalMood, int> moodCounts;
  final JournalMood? dominantMood;
  final List<MoodTrendPoint> moodTrend;
  final int completedPlans;
  final int carriedOverPlans;
  final int upcomingPlans;

  int get totalPlans => completedPlans + carriedOverPlans + upcomingPlans;
  double get completionRate {
    final actionable = completedPlans + carriedOverPlans;
    if (actionable == 0) return 0;
    return completedPlans / actionable;
  }
}
