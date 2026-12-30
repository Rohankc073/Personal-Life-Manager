import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:personal_life_manager/core/ai/intent_fallback.dart';
import 'package:personal_life_manager/core/ai/intent_prompts.dart';
import 'package:personal_life_manager/core/ai/intent_router.dart';
import 'package:personal_life_manager/core/ai/model_compatibility.dart';
import 'package:personal_life_manager/core/ai/model_config.dart';
import 'package:personal_life_manager/core/encryption/vault_cipher.dart';
import 'package:personal_life_manager/core/money/money.dart';
import 'package:personal_life_manager/core/voice/akshar_stt.dart';
import 'package:personal_life_manager/core/voice/devanagari_romanizer.dart';
import 'package:personal_life_manager/core/voice/lazy_model.dart';
import 'package:personal_life_manager/core/voice/local_speech_to_text.dart';
import 'package:personal_life_manager/core/voice/stt_model_config.dart';
import 'package:personal_life_manager/core/voice/stt_preferences.dart';
import 'package:personal_life_manager/core/voice/voice_queue.dart';
import 'package:personal_life_manager/core/voice/whisper_stt.dart';
import 'package:personal_life_manager/features/decision_engine/domain/scorecard.dart';
import 'package:personal_life_manager/features/reminders/domain/reminder_parser.dart';

void main() {
  test('money is exact paise', () {
    expect(parsePaise('1,500.5'), 150050);
    expect(parsePaise('१५००'), 150000);
    expect(parsePaise('abc'), null);
    expect(formatPaise(123456750), '₹12,34,567.50');
  });

  test('lending gives a receivable', () {
    final r = IntentRouter.parse('Ramesh ko 1500 diye');
    expect(r.intent, IntentType.ledger);
    expect(r.amountPaise, 150000);
    expect(r.contactName, 'Ramesh');
    expect(r.entryType, EntryType.lena);
  });

  test('money amounts parse digits, decimals and word forms', () {
    int? amount(String sentence) => IntentRouter.parse(sentence).amountPaise;

    expect(amount('Ramesh ko 100 diye'), 10000);
    expect(amount('Ramesh ko 200 diye'), 20000);
    expect(amount('Ramesh ko 1,500 diye'), 150000);
    expect(amount('Ramesh ko 12.5 diye'), 1250);
    expect(amount('Ramesh ko 15k diye'), 1500000);
    expect(amount('Ramesh ko sau diye'), 10000);
    expect(amount('Ramesh ko do sau diye'), 20000);
    expect(amount('Ramesh ko three hundred diye'), 30000);
    expect(amount('Ramesh ko sabah sau diye'), 12500);
    expect(amount('Ramesh ko ek sau paanch diye'), 10500);
    expect(amount('Ramesh ko one hundred fifty diye'), 15000);
    expect(amount('Ramesh ko paune do sau diye'), 17500);
    expect(amount('Ramesh ko sawa do sau diye'), 22500);
    expect(amount('Ramesh ko 2 hazaar paanch sau diye'), 250000);
    expect(amount('Ramesh ko do hazaar paanch sau diye'), 250000);
    expect(amount('Ramesh ko 500 200 diye'), 50000);
    expect(amount('Ramesh ko ek sau do rupaye diye'), 10200);
  });

  test('Sabah can still be a contact name before a number', () {
    final r = IntentRouter.parse('Sabah ko 500 diye');
    expect(r.amountPaise, 50000);
    expect(r.contactName, 'Sabah');
  });

  test('outstanding amount is payable', () {
    final r = IntentRouter.parse('Doodh wale ka 600 baki');
    expect(r.entryType, EntryType.dena);
  });

  test('direction follows who gave and who took', () {
    EntryType? type(String sentence) => IntentRouter.parse(sentence).entryType;

    // Giving by me, including return of money.
    expect(type('mene bikas ke 50 lautadiya'), EntryType.lena);
    expect(type('maine Ramesh ko 50 lauta diya'), EntryType.lena);
    expect(type('maine Ramesh ko 50 lautaye'), EntryType.lena);
    expect(type('Ramesh ko 500 diye'), EntryType.lena);
    expect(type('bikas ko 50 dediya'), EntryType.lena);
    expect(type('me bikas ko 500 diye'), EntryType.lena);
    expect(type('I gave Ramesh 500'), EntryType.lena);
    expect(type('maine Ramesh ko 500 udhaar diya'), EntryType.lena);
    expect(type('maine Ramesh ko 500 paid kiye'), EntryType.lena);

    // Taking by me, or someone giving me money.
    expect(type('Ramesh ne 500 diye'), EntryType.dena);
    expect(type('Ramesh ne mujhe 500 diye'), EntryType.dena);
    expect(type('Ramesh ne 500 wapas kardiya'), EntryType.dena);
    expect(type('Ramesh ne mujhe 500 wapas diya'), EntryType.dena);
    expect(type('Ramesh ne 50 lautaye'), EntryType.dena);
    expect(type('Ramesh ne 500 liye'), EntryType.lena);
    expect(type('maine Ramesh se 500 liye'), EntryType.dena);
    expect(type('maine Ramesh se 50 wapas liye'), EntryType.dena);
    expect(type('Ramesh se 500 liye'), EntryType.dena);
    expect(type('Ramesh se 500 mila'), EntryType.dena);
    expect(type('Ramesh se 500 udhaar liya'), EntryType.dena);
    expect(type('mujhe 500 diye'), EntryType.dena);
    expect(type('Ramesh gave me 500'), EntryType.dena);
    expect(type('Ramesh ne mujhse 500 liye'), EntryType.lena);
    expect(type('mujhse 500 liye'), EntryType.lena);
    expect(type('mujhe Ramesh se 500 mile'), EntryType.dena);

    // Future promises and loans.
    expect(type('Ramesh ko 500 dene hain'), EntryType.dena);
    expect(type('Ramesh se 500 lena hai'), EntryType.lena);
    expect(type('Ramesh ne mujhe 500 dene hain'), EntryType.lena);
    expect(type('Ramesh ne mujhse 500 lene hain'), EntryType.dena);
    expect(type('mujhse 500 lena hai'), EntryType.dena);
    expect(type('Ramesh ko 500 udhaar dena hai'), EntryType.lena);
    expect(type('Ramesh se 500 udhaar lena hai'), EntryType.dena);

    // The exact sentence from the bug report keeps its contact and amount.
    final r = IntentRouter.parse('mene bikas ke 50 lautadiya');
    expect(r.intent, IntentType.ledger);
    expect(r.entryType, EntryType.lena);
    expect(r.contactName, 'Bikas');
    expect(r.amountPaise, 5000);
    expect(r.needsHelp, isFalse);
  });

  test('expense formats never ask the AI fallback for a contact', () {
    void checkExpense(String sentence, int paise) {
      final r = IntentRouter.parse(sentence);
      expect(r.intent, IntentType.ledger, reason: sentence);
      expect(r.entryType, EntryType.expense, reason: sentence);
      expect(r.amountPaise, paise, reason: sentence);
      expect(r.needsHelp, isFalse, reason: sentence);
    }

    checkExpense('500 kharcha kiya', 50000);
    checkExpense('maine 500 kharch kar diya', 50000);
    checkExpense('chai 20', 2000);
    checkExpense('petrol 500 diya', 50000);
    checkExpense('maine 500 ka khana khaya', 50000);
    checkExpense('500 bill bhara', 50000);
    checkExpense('500 recharge kiya', 50000);
    checkExpense('maine 500 paid kiye', 50000);
    checkExpense('500 ki grocery', 50000);
    checkExpense('maine 200 ka petrol bhara', 20000);
  });

  test('other intents', () {
    expect(
      IntentRouter.parse('kal 5 baje bill bharna hai').intent,
      IntentType.reminder,
    );
    expect(IntentRouter.parse('kal 5 baje bill bharna hai').amountPaise, null);
    expect(
      IntentRouter.parse('job vs startup kya karun').intent,
      IntentType.decision,
    );
    expect(IntentRouter.parse('aaj din achha tha').intent, IntentType.journal);
  });

  test('scorecard ranks by weighted average', () {
    final ranked = rankOptions(
      {'money': 3, 'peace': 1},
      {
        'job': {'money': 6, 'peace': 8},
        'startup': {'money': 8, 'peace': 4},
      },
    );
    expect(ranked.first.option, 'startup');
    expect(ranked.first.score, 7.0);
    expect(() => rankOptions({'money': 0}, {}), throwsArgumentError);
  });

  test('device OS version and RAM choose the compatible model', () {
    expect(parseOsVersion('16.4'), (major: 16, minor: 4));
    expect(parseOsVersion('Version 17.5 (Build 21F79)'), (major: 17, minor: 5));

    const oldIos = DeviceProfile(
      osName: 'ios',
      osVersion: '16.3',
      ramBytes: 6 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(preferredModelFor(oldIos), null);

    const lowRamIos = DeviceProfile(
      osName: 'ios',
      osVersion: '16.4',
      ramBytes: 4 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(preferredModelFor(lowRamIos), qwenLiteModel);

    const sixGbAndroid = DeviceProfile(
      osName: 'android',
      osVersion: '13',
      sdkInt: 33,
      ramBytes: 6 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(preferredModelFor(sixGbAndroid), qwenFastModel);

    const oldAndroid = DeviceProfile(
      osName: 'android',
      osVersion: '6',
      sdkInt: 23,
      ramBytes: 6 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(preferredModelFor(oldAndroid), null);

    const nonArm64Android = DeviceProfile(
      osName: 'android',
      osVersion: '13',
      sdkInt: 33,
      ramBytes: 6 * 1024 * 1024 * 1024,
      isArm64: false,
    );
    expect(preferredModelFor(nonArm64Android), null);
  });

  test('model JSON maps to khata entry types', () {
    ParsedIntent? parsed(Map<String, dynamic> json) =>
        QwenIntentFallback.parseJson(json);

    expect(
      parsed({
        'person': 'Sagar',
        'amount': 50,
        'direction': 'LENA',
        'transaction_type': 'REPAYMENT_RECEIVED',
        'confidence': 0.95,
      })?.entryType,
      EntryType.dena,
    );
    expect(
      parsed({
        'person': 'Rahul',
        'amount': 500,
        'direction': 'LENA',
        'transaction_type': 'LOAN_GIVEN',
        'confidence': 0.95,
      })?.entryType,
      EntryType.lena,
    );
    expect(
      parsed({
        'person': 'Ramesh',
        'amount': 500,
        'direction': 'DENA',
        'transaction_type': 'REPAYMENT_PAID',
        'confidence': 0.95,
      })?.entryType,
      EntryType.lena,
    );
    expect(
      parsed({
        'person': 'Amit',
        'amount': 200,
        'direction': 'DENA',
        'transaction_type': 'LOAN_RECEIVED',
        'confidence': 0.95,
      })?.entryType,
      EntryType.dena,
    );
    expect(
      parsed({
        'person': null,
        'amount': 20,
        'direction': 'NONE',
        'transaction_type': 'EXPENSE',
        'confidence': 0.95,
      })?.entryType,
      EntryType.expense,
    );
    expect(
      parsed({
        'person': null,
        'amount': 20000,
        'direction': 'NONE',
        'transaction_type': 'INCOME',
        'confidence': 0.9,
      })?.entryType,
      isNull,
    );
    expect(
      parsed({
        'person': 'Ramesh',
        'amount': 500,
        'direction': 'UNCLEAR',
        'transaction_type': 'UNCLEAR',
        'confidence': 0.2,
      }),
      isNull,
    );

    final r = parsed({
      'person': 'Sagar',
      'amount': 50,
      'direction': 'LENA',
      'transaction_type': 'REPAYMENT_RECEIVED',
      'confidence': 0.95,
    });
    expect(r?.contactName, 'Sagar');
    expect(r?.amountPaise, 5000);
  });

  test('speech models match RAM and AksharSTT runs before Whisper', () async {
    const sixGb = DeviceProfile(
      osName: 'android',
      osVersion: '15',
      sdkInt: 35,
      ramBytes: 6 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(compatibleAksharModels(sixGb).first, aksharV4Model);
    expect(compatibleWhisperModels(sixGb).first, whisperBaseModel);

    const lowRam = DeviceProfile(
      osName: 'android',
      osVersion: '13',
      sdkInt: 33,
      ramBytes: 1200 * 1024 * 1024,
      isArm64: true,
    );
    expect(compatibleAksharModels(lowRam), [aksharLiteV4Model]);

    const fourGb = DeviceProfile(
      osName: 'android',
      osVersion: '13',
      sdkInt: 33,
      ramBytes: 4 * 1024 * 1024 * 1024,
      isArm64: true,
    );
    expect(compatibleWhisperModels(fourGb), [whisperTinyModel]);

    final primary = LocalSpeechToText(
      akshar: const _FakeAkshar('कल सुबह आठ बजे दूध लाना है'),
      whisper: const _FailingWhisper(),
      resolver: () async => const ResolvedSttModels(
        akshar: [ResolvedAksharModel(aksharV4Model, '/akshar-v4.cact')],
        whisper: [ResolvedWhisperModel(whisperBaseModel, '/base.bin')],
      ),
    );
    final aksharResult = await primary.transcribeDetailed('voice.wav');
    expect(aksharResult.engine, SttEngine.akshar);
    expect(aksharResult.text, 'कल सुबह आठ बजे दूध लाना है');

    final fallback = LocalSpeechToText(
      akshar: const _FailingAkshar(),
      whisper: const _FakeWhisper('aaj accha din tha'),
      resolver: () async => const ResolvedSttModels(
        akshar: [ResolvedAksharModel(aksharV4Model, '/akshar-v4.cact')],
        whisper: [ResolvedWhisperModel(whisperBaseModel, '/base.bin')],
      ),
    );
    final whisperResult = await fallback.transcribeDetailed('voice.wav');
    expect(whisperResult.engine, SttEngine.whisper);
    expect(whisperResult.text, 'aaj accha din tha');

    final none = LocalSpeechToText(
      resolver: () async => const ResolvedSttModels.empty(),
    );
    expect(
      () => none.transcribeDetailed('voice.wav'),
      throwsA(isA<SpeechModelUnavailableException>()),
    );

    expect(
      AksharSttTranscriber.parseTranscriptJson(
        '{"text":" workspace में  पांच tabs ","language":"hi"}',
      ),
      'workspace में पांच tabs',
    );
    expect(AksharSttTranscriber.parseTranscriptJson('not json'), '');

    // Verify 16-bit mono WAV decoding to normalized float32.
    final wav = ByteData(48);
    wav.setUint32(0, 0x46464952, Endian.little); // RIFF
    wav.setUint32(4, 40, Endian.little);
    wav.setUint32(8, 0x45564157, Endian.little); // WAVE
    wav.setUint32(12, 0x20746d66, Endian.little); // fmt 
    wav.setUint32(16, 16, Endian.little);
    wav.setUint16(20, 1, Endian.little); // PCM
    wav.setUint16(22, 1, Endian.little); // mono
    wav.setUint32(24, 16000, Endian.little);
    wav.setUint32(28, 32000, Endian.little);
    wav.setUint16(32, 2, Endian.little);
    wav.setUint16(34, 16, Endian.little);
    wav.setUint32(36, 0x61746164, Endian.little); // data
    wav.setUint32(40, 4, Endian.little);
    wav.setInt16(44, 16384, Endian.little);
    wav.setInt16(46, -16384, Endian.little);
    final pcm = AksharSttTranscriber.decodeWavToFloat32Mono(
      wav.buffer.asUint8List(),
    );
    expect(pcm.length, 2);
    expect(pcm[0], closeTo(0.5, 0.001));
    expect(pcm[1], closeTo(-0.5, 0.001));
  });

  test('unavailable voice audio is queued in encrypted storage', () async {
    final dir = await Directory.systemTemp.createTemp('plm_voice_queue_');
    addTearDown(() => dir.delete(recursive: true));
    final queue = EncryptedAudioQueue(
      root: dir,
      cipher: VaultCipher('00' * 32),
    );
    final raw = [82, 73, 70, 70, 1, 2, 3, 4, 5, 6, 7, 8];
    final wav = File(p.join(dir.path, 'voice.wav'));
    await wav.writeAsBytes(raw);

    final item = await queue.enqueue(wav.path, context: 'journal');
    expect(await queue.pendingCount(), 1);
    final encrypted = File(p.join(dir.path, 'audio', '${item.id}.enc'));
    expect(await encrypted.readAsBytes(), isNot(equals(raw)));
    final index = File(p.join(dir.path, 'index.enc'));
    expect(
      String.fromCharCodes(await index.readAsBytes()),
      isNot(contains('journal')),
    );

    final outDir = Directory(p.join(dir.path, 'out'));
    final restored = await queue.materialize(item, targetDir: outDir);
    expect(await restored.readAsBytes(), raw);
    await queue.remove(item.id);
    expect(await queue.pendingCount(), 0);
    expect(await encrypted.exists(), isFalse);
  });

  test('each intent has its own prompt and schema', () {
    expect(IntentPrompts.ledger.systemPrompt, contains('LOAN_GIVEN'));
    expect(IntentPrompts.reminder.systemPrompt, contains('repeat_rule'));
    expect(IntentPrompts.journal.systemPrompt, contains('raw_transcript'));
    expect(IntentPrompts.decision.systemPrompt, contains('options'));
    expect(
      IntentPrompts.forIntent(IntentType.journal).schema['required'],
      contains('next_day_plan'),
    );
    expect(IntentRouter.parse('Aaj mood accha tha').intent, IntentType.journal);
  });

  test('reminder parser reads Hinglish and English dates and times', () {
    final now = DateTime(2026, 12, 29, 10);

    final tomorrow = ReminderParser.parse(
      'Kal subah 8 baje doodh lana hai',
      now: now,
    );
    expect(tomorrow.dueAt, DateTime(2026, 12, 30, 8));
    expect(tomorrow.title, 'Doodh lana hai');
    expect(tomorrow.repeatRule, 'none');
    expect(tomorrow.isAlarm, isFalse);

    final daily = ReminderParser.parse(
      'Har din raat 9 baje dawai lena hai',
      now: now,
    );
    expect(daily.repeatRule, 'daily');
    expect(daily.dueAt, DateTime(2026, 12, 29, 21));
    expect(daily.title, 'Dawai lena hai');

    final english = ReminderParser.parse(
      'Remind me to call Sagar tomorrow at 6 pm',
      now: now,
    );
    expect(english.title, 'Call Sagar');
    expect(english.dueAt, DateTime(2026, 12, 30, 18));

    final dated = ReminderParser.parse(
      'Ramesh ko 500 wapas karna yaad dilana 5 tarikh',
      now: now,
    );
    expect(dated.title, contains('Ramesh ko 500 wapas karna'));
    expect(dated.dueAt, DateTime(2027, 1, 5, 9));

    final monthly = ReminderParser.parse(
      'Har mahine ki 1 tarikh ko rent dena hai',
      now: now,
    );
    expect(monthly.repeatRule, 'monthly');
    expect(monthly.dueAt, DateTime(2027, 1, 1, 9));
    expect(monthly.title, 'Rent dena hai');

    expect(
      IntentRouter.parse('Kal subah 8 baje doodh lana hai').intent,
      IntentType.reminder,
    );
  });

  test('reminder and alarm parser handles AksharSTT Devanagari and edge cases', () {
    // 2026-12-29 is a Tuesday.
    final now = DateTime(2026, 12, 29, 10, 15);

    // Day words and time-of-day defaults.
    expect(
      ReminderParser.parse('kal shaam 6 baje gym', now: now).dueAt,
      DateTime(2026, 12, 30, 18),
    );
    expect(
      ReminderParser.parse('shaam 6 baje gym', now: now).dueAt,
      DateTime(2026, 12, 29, 18),
    );
    expect(
      ReminderParser.parse('kal shaam gym', now: now).dueAt,
      DateTime(2026, 12, 30, 18),
    );
    expect(
      ReminderParser.parse('shaam gym', now: now).dueAt,
      DateTime(2026, 12, 29, 18),
    );
    expect(
      ReminderParser.parse('8 baje paani bharna', now: now).dueAt,
      DateTime(2026, 12, 30, 8),
    );
    expect(
      ReminderParser.parse('parso subah 7 baje walk', now: now).dueAt,
      DateTime(2026, 12, 31, 7),
    );
    expect(
      ReminderParser.parse('raat 2 baje flight', now: now).dueAt,
      DateTime(2026, 12, 30, 2),
    );
    expect(
      ReminderParser.parse('raat 12 baje wish karna', now: now).dueAt,
      DateTime(2026, 12, 30, 0),
    );

    // am/pm, colon, and spoken minutes.
    expect(
      ReminderParser.parse('Remind me at 6:30 pm to call', now: now).dueAt,
      DateTime(2026, 12, 29, 18, 30),
    );
    expect(
      ReminderParser.parse('remind me at 12:15 am to sleep', now: now).dueAt,
      DateTime(2026, 12, 30, 0, 15),
    );
    expect(
      ReminderParser.parse('call mom at six thirty pm', now: now).dueAt,
      DateTime(2026, 12, 29, 18, 30),
    );

    // Hindi fractions (exact math: paune 9 = 8:45, saade 7 = 7:30, sawa 10 = 10:15).
    expect(
      ReminderParser.parse('subah saade 7 baje jaagna', now: now).dueAt,
      DateTime(2026, 12, 30, 7, 30),
    );
    expect(
      ReminderParser.parse('raat paune 9 baje milna', now: now).dueAt,
      DateTime(2026, 12, 29, 20, 45),
    );
    // 10:15 is not after now (10:15), so with no day word it schedules tomorrow.
    expect(
      ReminderParser.parse('sawa 10 baje meeting', now: now).dueAt,
      DateTime(2026, 12, 30, 10, 15),
    );
    expect(
      ReminderParser.parse('dopahar dedh baje lunch', now: now).dueAt,
      DateTime(2026, 12, 29, 13, 30),
    );
    expect(
      ReminderParser.parse('dhai baje tea', now: now).dueAt,
      DateTime(2026, 12, 30, 2, 30),
    );

    // Weekdays, numeric dates, ISO dates, named months, and ordinals.
    expect(
      ReminderParser.parse('Monday ko 5 baje meeting', now: now).dueAt,
      DateTime(2027, 1, 4, 5),
    );
    expect(
      ReminderParser.parse('5 tarikh ko bhetna', now: now).dueAt,
      DateTime(2027, 1, 5, 9),
    );
    expect(
      ReminderParser.parse('5/1 bhetna', now: now).dueAt,
      DateTime(2027, 1, 5, 9),
    );
    expect(
      ReminderParser.parse('2027-01-15 doctor visit', now: now).dueAt,
      DateTime(2027, 1, 15, 9),
    );
    expect(
      ReminderParser.parse('on 15 jan at 4 pm dentist', now: now).dueAt,
      DateTime(2027, 1, 15, 16),
    );
    expect(
      ReminderParser.parse('Jan 5 2027 renew plan', now: now).dueAt,
      DateTime(2027, 1, 5, 9),
    );
    expect(
      ReminderParser.parse('aaj ka kaam', now: now).dueAt,
      DateTime(2026, 12, 29, 9),
    );

    // Relative durations.
    expect(
      ReminderParser.parse('in 10 minutes turn off gas', now: now).dueAt,
      DateTime(2026, 12, 29, 10, 25),
    );
    expect(
      ReminderParser.parse('10 minute baad gas band karna', now: now).dueAt,
      DateTime(2026, 12, 29, 10, 25),
    );
    expect(
      ReminderParser.parse('aadhe ghante baad call', now: now).dueAt,
      DateTime(2026, 12, 29, 10, 45),
    );
    expect(
      ReminderParser.parse('in half an hour check oven', now: now).dueAt,
      DateTime(2026, 12, 29, 10, 45),
    );

    // Alarms.
    final alarm = ReminderParser.parse(
      'Subah 6 baje ka alarm lagao',
      now: now,
    );
    expect(alarm.isAlarm, isTrue);
    expect(alarm.dueAt, DateTime(2026, 12, 30, 6));
    expect(alarm.title, 'Alarm');

    final wakeAlarm = ReminderParser.parse(
      'wake me up at 6:30 am',
      now: now,
    );
    expect(wakeAlarm.isAlarm, isTrue);
    expect(wakeAlarm.dueAt, DateTime(2026, 12, 30, 6, 30));

    // AksharSTT Devanagari + mixed Hinglish word-number transcripts!
    final akshar1 = ReminderParser.parse('कल सुबह आठ बजे दूध लाना है', now: now);
    expect(akshar1.dueAt, DateTime(2026, 12, 30, 8));
    expect(akshar1.title, 'दूध लाना है');
    expect(
      IntentRouter.parse('कल सुबह आठ बजे दूध लाना है').intent,
      IntentType.reminder,
    );

    final akshar2 = ReminderParser.parse(
      'हर दिन रात नौ बजे दवाई लेना है',
      now: now,
    );
    expect(akshar2.repeatRule, 'daily');
    expect(akshar2.dueAt, DateTime(2026, 12, 29, 21));
    expect(akshar2.title, 'दवाई लेना है');

    final aksharAlarm = ReminderParser.parse(
      'सुबह साढ़े छह बजे अलार्म लगाओ',
      now: now,
    );
    expect(aksharAlarm.isAlarm, isTrue);
    expect(aksharAlarm.dueAt, DateTime(2026, 12, 30, 6, 30));
    expect(
      IntentRouter.parse('सुबह साढ़े छह बजे अलार्म लगाओ').intent,
      IntentType.reminder,
    );

    final aksharPaune = ReminderParser.parse('पौने नौ बजे meeting है', now: now);
    expect(aksharPaune.dueAt, DateTime(2026, 12, 30, 8, 45));

    final aksharDur = ReminderParser.parse(
      'दस मिनट बाद पानी बंद करना',
      now: now,
    );
    expect(aksharDur.dueAt, DateTime(2026, 12, 29, 10, 25));
    expect(
      IntentRouter.parse('दस मिनट बाद पानी बंद करना').intent,
      IntentType.reminder,
    );

    final aksharHalf = ReminderParser.parse('आधे घंटे बाद call करना', now: now);
    expect(aksharHalf.dueAt, DateTime(2026, 12, 29, 10, 45));

    final aksharBajkar = ReminderParser.parse(
      'आठ बजकर पंद्रह मिनट पर निकलना है',
      now: now,
    );
    expect(aksharBajkar.dueAt, DateTime(2026, 12, 30, 8, 15));

    final aksharMonthly = ReminderParser.parse(
      'हर महीने की एक तारीख को rent देना है',
      now: now,
    );
    expect(aksharMonthly.repeatRule, 'monthly');
    expect(aksharMonthly.dueAt, DateTime(2027, 1, 1, 9));
    expect(aksharMonthly.title, 'Rent देना है');

    // Repeat rules survive with a date/time.
    final weekly = ReminderParser.parse('har hafta shaam 7 baje khana', now: now);
    expect(weekly.repeatRule, 'weekly');
    expect(weekly.dueAt, DateTime(2026, 12, 29, 19));
    expect(weekly.title, 'Khana');

    final harSubah = ReminderParser.parse('har subah 6 baje yoga', now: now);
    expect(harSubah.repeatRule, 'daily');
    expect(harSubah.dueAt, DateTime(2026, 12, 30, 6));
    expect(harSubah.title, 'Yoga');

    // Qwen reminder JSON mapping.
    final qwenRem = QwenIntentFallback.parseReminderJson({
      'title': 'Call Sagar',
      'due_at': 'tomorrow 18:00',
      'repeat_rule': 'none',
      'confidence': 0.95,
    }, now: now);
    expect(qwenRem?.title, 'Call Sagar');
    expect(qwenRem?.dueAt, DateTime(2026, 12, 30, 18));
    expect(qwenRem?.repeatRule, 'none');
  });

  test('STT Roman transliteration and script preference work offline', () async {
    expect(
      DevanagariRomanizer.transliterate('कल सुबह आठ बजे meeting है'),
      'kal subah aath baje meeting hai',
    );
    expect(
      DevanagariRomanizer.transliterate('रमेश को 500 रुपये दिए'),
      'ramesh ko 500 rupaye diye',
    );
    expect(
      DevanagariRomanizer.transliterate('workspace में पांच tabs हैं'),
      'workspace mein paanch tabs hain',
    );
    expect(
      DevanagariRomanizer.transliterate('Remind me to call Sagar tomorrow'),
      'Remind me to call Sagar tomorrow',
    );

    final stt = LocalSpeechToText(
      akshar: const _FakeAkshar('कल सुबह आठ बजे दूध लाना है'),
      resolver: () async => const ResolvedSttModels(
        akshar: [ResolvedAksharModel(aksharV4Model, '/akshar-v4.cact')],
        whisper: [],
      ),
    );
    final roman = await stt.transcribeDetailed(
      'voice.wav',
      outputScript: SttOutputScript.roman,
    );
    expect(roman.text, 'kal subah aath baje doodh lana hai');
    final mixed = await stt.transcribeDetailed(
      'voice.wav',
      outputScript: SttOutputScript.mixed,
    );
    expect(mixed.text, 'कल सुबह आठ बजे दूध लाना है');

    final tmp = await Directory.systemTemp.createTemp('plm_stt_prefs_');
    addTearDown(() => tmp.delete(recursive: true));
    final store = SttPreferencesStore(
      fileOverride: File(p.join(tmp.path, 'stt_settings.json')),
    );
    expect((await store.load()).hasChosenScript, isFalse);
    await store.save(
      const SttSettings(
        outputScript: SttOutputScript.mixed,
        hasChosenScript: true,
      ),
    );
    final loaded = await store.load();
    expect(loaded.hasChosenScript, isTrue);
    expect(loaded.outputScript, SttOutputScript.mixed);
  });

  test('alarm and reminder titles strip boilerplate cleanly', () {
    final now = DateTime(2026, 12, 29, 10, 15);

    expect(
      ReminderParser.parse('Kal subah 6 baje uthne ka alarm lagao', now: now)
          .title,
      'Uthne',
    );
    expect(
      ReminderParser.parse(
        'Subah 6 baje gym jaane ke liye alarm lagao',
        now: now,
      ).title,
      'Gym jaane',
    );
    expect(
      ReminderParser.parse(
        'Ek alarm laga do kal subah 6 baje yoga ka',
        now: now,
      ).title,
      'Yoga',
    );
    expect(
      ReminderParser.parse(
        '7 baje office jaane ka reminder laga do',
        now: now,
      ).title,
      'Office jaane',
    );
    expect(
      ReminderParser.parse(
        'Remind me tomorrow at 5 pm about electricity bill',
        now: now,
      ).title,
      'Electricity bill',
    );
    expect(
      ReminderParser.parse(
        'Wake me up at 6:30 tomorrow for flight',
        now: now,
      ).title,
      'Flight',
    );
    expect(
      ReminderParser.parse(
        'Set an alarm labeled college at 7 am',
        now: now,
      ).title,
      'College',
    );
    expect(
      ReminderParser.parse(
        'Mujhe kal subah 8 baje doodh lene ka yaad dila dena',
        now: now,
      ).title,
      'Doodh lene',
    );
    expect(
      ReminderParser.parse(
        'कल सुबह छह बजे जिम जाने के लिए अलार्म लगाओ',
        now: now,
      ).title,
      'जिम जाने',
    );
    expect(
      ReminderParser.parse('Subah 6 baje ka alarm lagao', now: now).title,
      'Alarm',
    );
  });

  test('model loads once and unloads on dispose', () async {
    var loads = 0, unloads = 0;
    final model = LazyModel<int>(
      load: () async => ++loads,
      unload: (_) async => unloads++,
    );
    await model.use((m) async => m);
    await model.use((m) async => m);
    await model.dispose();
    expect([loads, unloads], [1, 1]);
  });
}

class _FakeAkshar implements AksharTranscriber {
  const _FakeAkshar(this.text);

  final String text;

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required String language,
  }) async => text;
}

class _FailingAkshar implements AksharTranscriber {
  const _FailingAkshar();

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required String language,
  }) async {
    throw Exception('AksharSTT model failed');
  }
}

class _FailingWhisper implements WhisperTranscriber {
  const _FailingWhisper();

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required WhisperModelConfig config,
    required String language,
  }) async {
    throw Exception('Whisper model failed');
  }
}

class _FakeWhisper implements WhisperTranscriber {
  const _FakeWhisper(this.text);

  final String text;

  @override
  Future<String> transcribe(
    String wavPath, {
    required String modelPath,
    required WhisperModelConfig config,
    required String language,
  }) async => text;
}
