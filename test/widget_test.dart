import 'package:flutter_test/flutter_test.dart';
import 'package:personal_life_manager/core/ai/intent_router.dart';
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

  test('outstanding amount is payable', () {
    final r = IntentRouter.parse('Doodh wale ka 600 baki');
    expect(r.entryType, EntryType.dena);
  });

  test('unclear direction is left to the user', () {
    expect(IntentRouter.parse('Ramesh ne 500 diye').entryType, null);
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
