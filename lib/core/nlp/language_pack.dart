import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

/// One repeat-rule entry loaded from a language pack JSON.
class RepeatRuleEntry {
  const RepeatRuleEntry({
    required this.phrase,
    required this.rule,
    required this.consumeCount,
  });

  final String phrase;
  final String rule;
  final int consumeCount;
}

/// Typed, immutable view of a language pack JSON file under `assets/nlp/`.
///
/// Phase 2 languages (Marathi, Gujarati, Tamil, Telugu, etc.) only need a new
/// JSON file matching the schema in `docs/NLP_LANGUAGE_PACKS.md` — no new
/// parser Dart files required.
class LanguagePack {
  LanguagePack._({
    required this.locale,
    required this.integers,
    required this.englishTens,
    required this.moneyPaise,
    required this.multipliers,
    required this.quarterLess,
    required this.quarterMore,
    required this.connectors,
    required this.timeFractionMinutes,
    required this.standaloneFractionTimes,
    required this.durationFractions,
    required this.today,
    required this.tomorrow,
    required this.dayAfter,
    required this.nextPrefix,
    required this.thisPrefix,
    required this.weekdays,
    required this.months,
    required this.dateSuffixes,
    required this.weekUnits,
    required this.monthUnits,
    required this.dayUnits,
    required this.hourUnits,
    required this.minuteUnits,
    required this.durationPrefix,
    required this.durationSuffix,
    required this.timeSuffixes,
    required this.bajkar,
    required this.amPm,
    required this.defaultHours,
    required this.morning,
    required this.night,
    required this.afternoonEvening,
    required this.repeatRules,
    required this.alarmPhrases,
    required this.triggerPhrases,
    required this.fillerPhrases,
    required this.fillerWords,
    required this.decision,
    required this.strongReminder,
    required this.dateWords,
    required this.gave,
    required this.took,
    required this.toTake,
    required this.toGive,
    required this.owed,
    required this.clearExpense,
    required this.udhaar,
    required this.repaid,
    required this.firstSubject,
    required this.firstObject,
    required this.firstSource,
    required this.thirdSubject,
    required this.englishPast,
    required this.paid,
    required this.negation,
    required this.money,
    required this.rupee,
    required this.timeWords,
    required this.markers,
    required this.markersAfter,
    required this.notName,
    required this.fusedPrefixes,
    required this.fusedTails,
    required this.romanizerLexicon,
  }) : spent = [...clearExpense, 'paid', 'pay'],
       ledger = [
         ...gave,
         ...took,
         ...toTake,
         ...toGive,
         ...owed,
         ...clearExpense,
         'paid',
         'pay',
         ...udhaar,
         ...repaid,
         ...rupee,
       ];

  static const defaultAssetPath = 'assets/nlp/hi_en.json';
  static LanguagePack? _current;

  /// Active language pack. Call [loadFromAsset] once in `main.dart`.
  /// In plain Dart tests or CLI tools where Flutter assets aren't initialized,
  /// falls back to reading `assets/nlp/hi_en.json` directly from disk.
  static LanguagePack get current {
    final loaded = _current;
    if (loaded != null) return loaded;
    final file = File(defaultAssetPath);
    if (!file.existsSync()) {
      throw StateError(
        'LanguagePack not loaded and $defaultAssetPath not found on disk. '
        'Call LanguagePack.loadFromAsset() at app startup.',
      );
    }
    final pack = LanguagePack.fromJsonString(file.readAsStringSync());
    _current = pack;
    return pack;
  }

  /// Loads and activates a language pack from Flutter assets.
  static Future<LanguagePack> loadFromAsset([
    String assetPath = defaultAssetPath,
  ]) async {
    final raw = await rootBundle.loadString(assetPath);
    final pack = LanguagePack.fromJsonString(raw);
    _current = pack;
    return pack;
  }

  /// Allows tests or Phase 2 language switching to install a pack explicitly.
  static void setCurrent(LanguagePack pack) {
    _current = pack;
  }

  factory LanguagePack.fromJsonString(String raw) =>
      LanguagePack.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  factory LanguagePack.fromJson(Map<String, dynamic> json) {
    Map<String, int> intMap(Object? raw) => {
      for (final e in (raw as Map).entries)
        e.key.toString(): (e.value as num).toInt(),
    };
    Map<String, double> doubleMap(Object? raw) => {
      for (final e in (raw as Map).entries)
        e.key.toString(): (e.value as num).toDouble(),
    };
    Map<String, String> strMap(Object? raw) => {
      for (final e in (raw as Map).entries)
        e.key.toString(): e.value.toString(),
    };
    List<String> strList(Object? raw) =>
        (raw as List).map((e) => e.toString()).toList(growable: false);
    Set<String> strSet(Object? raw) => strList(raw).toSet();

    final numbers = json['numbers'] as Map<String, dynamic>;
    final calendar = json['calendar'] as Map<String, dynamic>;
    final time = json['time'] as Map<String, dynamic>;
    final reminders = json['reminders'] as Map<String, dynamic>;
    final intents = json['intents'] as Map<String, dynamic>;

    final standaloneRaw = numbers['standaloneFractionTimes'] as Map;
    final standalone = <String, ({int hour, int minute})>{
      for (final e in standaloneRaw.entries)
        e.key.toString(): (
          hour: ((e.value as Map)['hour'] as num).toInt(),
          minute: ((e.value as Map)['minute'] as num).toInt(),
        ),
    };

    final repeatsRaw = reminders['repeatRules'] as List;
    final repeats = [
      for (final item in repeatsRaw)
        RepeatRuleEntry(
          phrase: (item as Map)['phrase'].toString(),
          rule: item['rule'].toString(),
          consumeCount: (item['consumeCount'] as num).toInt(),
        ),
    ];

    return LanguagePack._(
      locale: json['locale'].toString(),
      integers: intMap(numbers['integers']),
      englishTens: strSet(numbers['englishTens']),
      moneyPaise: intMap(numbers['moneyPaise']),
      multipliers: intMap(numbers['multipliers']),
      quarterLess: strSet(numbers['quarterLess']),
      quarterMore: strSet(numbers['quarterMore']),
      connectors: strSet(numbers['connectors']),
      timeFractionMinutes: intMap(numbers['timeFractionMinutes']),
      standaloneFractionTimes: standalone,
      durationFractions: doubleMap(numbers['durationFractions']),
      today: strSet(calendar['today']),
      tomorrow: strSet(calendar['tomorrow']),
      dayAfter: strSet(calendar['dayAfter']),
      nextPrefix: strSet(calendar['nextPrefix']),
      thisPrefix: strSet(calendar['thisPrefix']),
      weekdays: intMap(calendar['weekdays']),
      months: intMap(calendar['months']),
      dateSuffixes: strSet(calendar['dateSuffixes']),
      weekUnits: strSet(calendar['weekUnits']),
      monthUnits: strSet(calendar['monthUnits']),
      dayUnits: strSet(calendar['dayUnits']),
      hourUnits: strSet(calendar['hourUnits']),
      minuteUnits: strSet(calendar['minuteUnits']),
      durationPrefix: strSet(calendar['durationPrefix']),
      durationSuffix: strSet(calendar['durationSuffix']),
      timeSuffixes: strSet(time['suffixes']),
      bajkar: strSet(time['bajkar']),
      amPm: strSet(time['amPm']),
      defaultHours: intMap(time['defaultHours']),
      morning: strSet(time['morning']),
      night: strSet(time['night']),
      afternoonEvening: strSet(time['afternoonEvening']),
      repeatRules: repeats,
      alarmPhrases: strList(reminders['alarmPhrases']),
      triggerPhrases: strList(reminders['triggerPhrases']),
      fillerPhrases: strList(reminders['fillerPhrases']),
      fillerWords: strSet(reminders['fillerWords']),
      decision: strList(intents['decision']),
      strongReminder: strList(intents['strongReminder']),
      dateWords: strList(intents['dateWords']),
      gave: strList(intents['gave']),
      took: strList(intents['took']),
      toTake: strList(intents['toTake']),
      toGive: strList(intents['toGive']),
      owed: strList(intents['owed']),
      clearExpense: strList(intents['clearExpense']),
      udhaar: strList(intents['udhaar']),
      repaid: strList(intents['repaid']),
      firstSubject: strList(intents['firstSubject']),
      firstObject: strList(intents['firstObject']),
      firstSource: strList(intents['firstSource']),
      thirdSubject: strList(intents['thirdSubject']),
      englishPast: strList(intents['englishPast']),
      paid: strList(intents['paid']),
      negation: strList(intents['negation']),
      money: strList(intents['money']),
      rupee: strList(intents['rupee']),
      timeWords: strList(intents['timeWords']),
      markers: strList(intents['markers']),
      markersAfter: strList(intents['markersAfter']),
      notName: strList(intents['notName']),
      fusedPrefixes: strList(intents['fusedPrefixes']),
      fusedTails: strList(intents['fusedTails']),
      romanizerLexicon: strMap(json['romanizerLexicon']),
    );
  }

  final String locale;
  final Map<String, int> integers;
  final Set<String> englishTens;
  final Map<String, int> moneyPaise;
  final Map<String, int> multipliers;
  final Set<String> quarterLess;
  final Set<String> quarterMore;
  final Set<String> connectors;
  final Map<String, int> timeFractionMinutes;
  final Map<String, ({int hour, int minute})> standaloneFractionTimes;
  final Map<String, double> durationFractions;

  final Set<String> today;
  final Set<String> tomorrow;
  final Set<String> dayAfter;
  final Set<String> nextPrefix;
  final Set<String> thisPrefix;
  final Map<String, int> weekdays;
  final Map<String, int> months;
  final Set<String> dateSuffixes;
  final Set<String> weekUnits;
  final Set<String> monthUnits;
  final Set<String> dayUnits;
  final Set<String> hourUnits;
  final Set<String> minuteUnits;
  final Set<String> durationPrefix;
  final Set<String> durationSuffix;

  final Set<String> timeSuffixes;
  final Set<String> bajkar;
  final Set<String> amPm;
  final Map<String, int> defaultHours;
  final Set<String> morning;
  final Set<String> night;
  final Set<String> afternoonEvening;

  final List<RepeatRuleEntry> repeatRules;
  final List<String> alarmPhrases;
  final List<String> triggerPhrases;
  final List<String> fillerPhrases;
  final Set<String> fillerWords;

  final List<String> decision;
  final List<String> strongReminder;
  final List<String> dateWords;
  final List<String> gave;
  final List<String> took;
  final List<String> toTake;
  final List<String> toGive;
  final List<String> owed;
  final List<String> clearExpense;
  final List<String> spent;
  final List<String> udhaar;
  final List<String> repaid;
  final List<String> ledger;
  final List<String> firstSubject;
  final List<String> firstObject;
  final List<String> firstSource;
  final List<String> thirdSubject;
  final List<String> englishPast;
  final List<String> paid;
  final List<String> negation;
  final List<String> money;
  final List<String> rupee;
  final List<String> timeWords;
  final List<String> markers;
  final List<String> markersAfter;
  final List<String> notName;
  final List<String> fusedPrefixes;
  final List<String> fusedTails;

  final Map<String, String> romanizerLexicon;
}
