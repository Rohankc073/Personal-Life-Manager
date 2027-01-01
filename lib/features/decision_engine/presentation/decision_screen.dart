import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';

class DecisionScreen extends StatelessWidget {
  const DecisionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Faisla')),
      body: const ComingSoonView(
        icon: Icons.balance_rounded,
        accentColor: AppTheme.accentPurple,
        accentBackground: AppTheme.accentPurpleBg,
        title: 'Decision Engine (Faisla)',
        subtitle:
            'Think through big life and money choices calmly with structured '
            'scores, timelines, and blind-spot checks.',
        highlights: [
          (
            icon: Icons.tune_outlined,
            title: 'Weighted scorecard',
            detail:
                'Compare options side-by-side by adjusting what matters most '
                'to you with instant totals.',
          ),
          (
            icon: Icons.help_outline_rounded,
            title: 'Guided clarifying questions',
            detail:
                'Unpack assumptions in Hindi, Hinglish, or English before '
                'committing to a choice.',
          ),
          (
            icon: Icons.schedule_outlined,
            title: '10-10-10 & 1/5-year lens',
            detail:
                'Check how your decision feels in 10 minutes, 10 months, and '
                '5 years ahead.',
          ),
          (
            icon: Icons.warning_amber_outlined,
            title: 'Blind-spot & risk check',
            detail:
                'Log downsides and revisit saved choices directly inside your '
                'Daily Journal timeline.',
          ),
        ],
        footerNote: 'Speak any dilemma anytime using the mic button below.',
      ),
    );
  }
}
