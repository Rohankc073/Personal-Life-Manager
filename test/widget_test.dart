import 'package:flutter_test/flutter_test.dart';
import 'package:personal_life_manager/core/ai/intent_fallback.dart';
import 'package:personal_life_manager/core/ai/intent_router.dart';
import 'package:personal_life_manager/core/ai/model_compatibility.dart';
import 'package:personal_life_manager/core/ai/model_config.dart';
import 'package:personal_life_manager/core/money/money.dart';
import 'package:personal_life_manager/core/voice/lazy_model.dart';
import 'package:personal_life_manager/features/decision_engine/domain/scorecard.dart';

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
    EntryType? type(String sentence) =>
        IntentRouter.parse(sentence).entryType;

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
