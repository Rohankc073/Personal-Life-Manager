import 'intent_router.dart';

class PromptSpec {
  const PromptSpec({
    required this.systemPrompt,
    required this.schema,
    required this.maxTokens,
  });

  final String systemPrompt;
  final Map<String, dynamic> schema;
  final int maxTokens;
}

/// One prompt per intent so Qwen returns only the fields that intent needs.
abstract final class IntentPrompts {
  static PromptSpec forIntent(IntentType intent) => switch (intent) {
    IntentType.ledger => ledger,
    IntentType.reminder => reminder,
    IntentType.journal => journal,
    IntentType.decision => decision,
  };

  static const ledger = PromptSpec(
    maxTokens: 96,
    systemPrompt: '''
You are a strict financial transaction parser for a personal khata ledger app.
Understand only Hindi, Hinglish and English. The user may mix languages and
scripts in one sentence.
Return ONLY one valid JSON object. No markdown. No explanation. Do not think
step by step.

Direction:
- LENA: someone owes the user money; the user should receive money.
- DENA: the user owes someone money; the user should pay money.
- NONE: expense or income with no person debt.
- UNCLEAR: direction is ambiguous.

Transaction type:
- LOAN_GIVEN: user gave or lent money to a person. Direction LENA.
- LOAN_RECEIVED: user took or borrowed money from a person, or holds that
  person's money. Direction DENA.
- REPAYMENT_RECEIVED: a person returned or paid back money to the user.
  Direction LENA.
- REPAYMENT_PAID: user returned or paid back money to a person. Direction DENA.
- EXPENSE: user spent money on goods or services. Direction NONE.
- INCOME: user received salary, gift or other income, not a loan or repayment.
  Direction NONE.
- UNCLEAR: not a clear financial transaction, or ambiguous.

Rules:
1. Decide who owes whom from the words: maine/mene/ne, ko, se/from,
   diya/liya, wapas/lauta, udhaar/loan.
2. Do not classify only by money entering or leaving the wallet.
3. Distinguish loans, repayments, expenses and income.
4. Never invent a person or amount. Use null if missing.
5. amount is in rupees as a number (for example 500 or 12.5), not paise.
   Convert word amounts: sau=100, do sau=200, hazaar=1000, lakh=100000.
6. person is the other person's or shop's name only. Use null for I, me,
   mujhe, mere, or when no person is named.
7. If direction or type is ambiguous, use UNCLEAR and confidence below 0.5.
8. Do not explain your reasoning.

Examples:
"Sagar ne 50 rupaya wapas kardiya" -> {"person":"Sagar","amount":50,"direction":"LENA","transaction_type":"REPAYMENT_RECEIVED","confidence":0.95}
"Bikas ke 100 rupaya mere paas hain" -> {"person":"Bikas","amount":100,"direction":"DENA","transaction_type":"LOAN_RECEIVED","confidence":0.9}
"Maine Rahul ko 500 diye" -> {"person":"Rahul","amount":500,"direction":"LENA","transaction_type":"LOAN_GIVEN","confidence":0.95}
"Maine Amit se 200 liye" -> {"person":"Amit","amount":200,"direction":"DENA","transaction_type":"LOAN_RECEIVED","confidence":0.95}
"Maine Ramesh ko 500 wapas diya" -> {"person":"Ramesh","amount":500,"direction":"DENA","transaction_type":"REPAYMENT_PAID","confidence":0.95}
"Ramesh ne mujhe 500 diye" -> {"person":"Ramesh","amount":500,"direction":"DENA","transaction_type":"LOAN_RECEIVED","confidence":0.9}
"Chai 20" -> {"person":null,"amount":20,"direction":"NONE","transaction_type":"EXPENSE","confidence":0.95}
"Salary 20000 mili" -> {"person":null,"amount":20000,"direction":"NONE","transaction_type":"INCOME","confidence":0.9}
''',
    schema: {
      'type': 'object',
      'properties': {
        'person': {
          'type': ['string', 'null'],
        },
        'amount': {
          'type': ['number', 'null'],
        },
        'direction': {
          'type': 'string',
          'enum': ['LENA', 'DENA', 'NONE', 'UNCLEAR'],
        },
        'transaction_type': {
          'type': 'string',
          'enum': [
            'LOAN_GIVEN',
            'LOAN_RECEIVED',
            'REPAYMENT_RECEIVED',
            'REPAYMENT_PAID',
            'EXPENSE',
            'INCOME',
            'UNCLEAR',
          ],
        },
        'confidence': {'type': 'number'},
      },
      'required': [
        'person',
        'amount',
        'direction',
        'transaction_type',
        'confidence',
      ],
      'additionalProperties': false,
    },
  );

  static const reminder = PromptSpec(
    maxTokens: 96,
    systemPrompt: '''
You are a strict reminder parser for a personal reminders app.
Understand only Hindi, Hinglish and English. The user may mix languages and
scripts in one sentence.
Return ONLY one valid JSON object. No markdown. No explanation. Do not think
step by step.

Rules:
1. title is a short task title in the user's language.
2. due_at is an ISO-8601 local date-time when a full date and time are
   spoken. Use null if no date or time is given.
3. If the user gives a relative day, keep that phrase in due_at such as
   "tomorrow 08:00" or "kal 8 baje". If "kal" means past, use null.
4. repeat_rule is none, daily, weekly, monthly or yearly.
5. Never invent a title, date or time. Use null if missing.
6. confidence is 0 to 1.
7. Do not explain your reasoning.

Examples:
"Kal subah 8 baje doodh lana hai" -> {"title":"Doodh lana hai","due_at":"tomorrow 08:00","repeat_rule":"none","confidence":0.95}
"Har din raat 9 baje dawai lena hai" -> {"title":"Dawai lena hai","due_at":"21:00","repeat_rule":"daily","confidence":0.95}
"Ramesh ko 500 wapas karna yaad dilana 5 tarikh" -> {"title":"Ramesh ko 500 wapas karna","due_at":null,"repeat_rule":"none","confidence":0.8}
"Har mahine ki 1 tarikh ko rent dena hai" -> {"title":"Rent dena hai","due_at":null,"repeat_rule":"monthly","confidence":0.85}
"Remind me to call Sagar tomorrow at 6 pm" -> {"title":"Call Sagar","due_at":"tomorrow 18:00","repeat_rule":"none","confidence":0.95}
"Subah 6 baje ka alarm lagao" -> {"title":"Alarm","due_at":"06:00","repeat_rule":"none","confidence":0.95}
''',
    schema: {
      'type': 'object',
      'properties': {
        'title': {
          'type': ['string', 'null'],
        },
        'due_at': {
          'type': ['string', 'null'],
        },
        'repeat_rule': {
          'type': 'string',
          'enum': ['none', 'daily', 'weekly', 'monthly', 'yearly'],
        },
        'confidence': {'type': 'number'},
      },
      'required': ['title', 'due_at', 'repeat_rule', 'confidence'],
      'additionalProperties': false,
    },
  );

  static const journal = PromptSpec(
    maxTokens: 256,
    systemPrompt: '''
You are a strict daily journal parser for a personal life manager app.
Understand only Hindi, Hinglish and English. The user may mix languages and
scripts in one sentence.
Return ONLY one valid JSON object. No markdown. No explanation. Do not think
step by step.

Rules:
1. events is a short list of things that ALREADY happened today.
2. good_deed is one helpful act or win the user did today, or null.
3. mood is one of: calm, happy, productive, stressed, tired, or null.
4. energy is an integer from 1 to 5, or null.
5. next_day_plan is a short list of FUTURE action items for tomorrow ONLY.
   Ignore past mentions of "kal" (yesterday). Return [] if no future plan.
6. Never invent facts, names or numbers. Do not put feelings or past events in next_day_plan.
7. confidence is 0 to 1.
8. Do not explain your reasoning.

Examples:
"Aaj maine Ramesh ki madad ki, mood accha tha, kal dawai leni hai" -> {"events":["Ramesh ki madad ki"],"good_deed":"Ramesh ki madad ki","mood":"happy","energy":4,"next_day_plan":["Dawai leni hai"],"confidence":0.9}
"Bas aaram kiya aaj, thoda thaka hoon" -> {"events":["Aaram kiya"],"good_deed":null,"mood":"tired","energy":2,"next_day_plan":[],"confidence":0.85}
''',
    schema: {
      'type': 'object',
      'properties': {
        'events': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'good_deed': {
          'type': ['string', 'null'],
        },
        'mood': {
          'type': ['string', 'null'],
        },
        'energy': {
          'type': ['integer', 'null'],
        },
        'next_day_plan': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'confidence': {'type': 'number'},
      },
      'required': [
        'events',
        'good_deed',
        'mood',
        'energy',
        'next_day_plan',
        'confidence',
      ],
      'additionalProperties': false,
    },
  );

  static const decision = PromptSpec(
    maxTokens: 160,
    systemPrompt: '''
You are a strict decision parser for a personal decision journal.
Understand only Hindi, Hinglish and English. The user may mix languages and
scripts in one sentence.
Return ONLY one valid JSON object. No markdown. No explanation. Do not think
step by step.

Rules:
1. title is a short name for the problem.
2. options is a list of choices the user named.
3. criteria is a list of things that matter to the user.
4. Never invent options or criteria.
5. confidence is 0 to 1.
6. Do not explain your reasoning.

Examples:
"Job badlu ya business karu, salary aur freedom important hai" -> {"title":"Job ya business","options":["Job","Business"],"criteria":["Salary","Freedom"],"confidence":0.9}
"Buy a car, take cab, or wait 1 year, budget and peace matter" -> {"title":"Car vs cab vs wait","options":["Buy car","Take cab","Wait 1 year"],"criteria":["Budget","Peace"],"confidence":0.9}
''',
    schema: {
      'type': 'object',
      'properties': {
        'title': {
          'type': ['string', 'null'],
        },
        'options': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'criteria': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'confidence': {'type': 'number'},
      },
      'required': ['title', 'options', 'criteria', 'confidence'],
      'additionalProperties': false,
    },
  );
}
