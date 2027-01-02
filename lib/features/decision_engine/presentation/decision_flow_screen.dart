import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/intent_fallback.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../data/decision_service.dart';
import '../domain/decision_models.dart';
import 'widgets/blind_spot_section.dart';
import 'widgets/horizon_section.dart';
import 'widgets/scorecard_section.dart';

/// Guided 4-step Faisla wizard:
/// 1. Intake & Clarifying Qs  2. Weighted Scorecard  3. Horizon  4. Risk Radar
class DecisionFlowScreen extends ConsumerStatefulWidget {
  const DecisionFlowScreen({super.key, this.initialDraft});

  final DecisionDraft? initialDraft;

  @override
  ConsumerState<DecisionFlowScreen> createState() => _DecisionFlowScreenState();
}

class _DecisionFlowScreenState extends ConsumerState<DecisionFlowScreen> {
  static const _stepLabels = ['Intake', 'Scorecard', 'Horizon', 'Radar'];

  int _step = 0;
  bool _isParsing = false;
  bool _isSaving = false;
  String? _statusMessage;

  late DecisionDraft _draft;
  late final TextEditingController _dilemmaController;
  late final TextEditingController _titleController;
  late final TextEditingController _todayController;
  late final TextEditingController _tenMinController;
  late final TextEditingController _tenMonthController;
  late final TextEditingController _tenYearController;
  late final TextEditingController _oneYearController;
  late final TextEditingController _fiveYearController;
  late final TextEditingController _mitigationController;
  late final TextEditingController _budgetController;
  final TextEditingController _optionInputController = TextEditingController();
  final List<TextEditingController> _qaControllers = [];

  @override
  void initState() {
    super.initState();
    final incoming = widget.initialDraft;
    final advisor = ref.read(decisionAdvisorProvider);

    final baseWeights = incoming != null && incoming.weights.isNotEmpty
        ? Map<String, double>.from(incoming.weights)
        : DecisionDraft.defaultWeights();
    final baseOptions = incoming != null && incoming.options.isNotEmpty
        ? List<String>.from(incoming.options)
        : <String>[];
    final initialQa = advisor.generateClarifyingQuestions(
      incoming?.dilemmaText ?? '',
      existing: incoming?.clarifyingQa ?? const [],
    );

    _draft = (incoming ?? const DecisionDraft()).copyWith(
      weights: baseWeights,
      options: baseOptions,
      clarifyingQa: initialQa,
    );

    _dilemmaController = TextEditingController(text: _draft.dilemmaText);
    _titleController = TextEditingController(text: _draft.title);
    _todayController = TextEditingController(text: _draft.horizon.todayNote);
    _tenMinController = TextEditingController(text: _draft.horizon.tenMinNote);
    _tenMonthController = TextEditingController(
      text: _draft.horizon.tenMonthNote,
    );
    _tenYearController = TextEditingController(
      text: _draft.horizon.tenYearNote,
    );
    _oneYearController = TextEditingController(
      text: _draft.horizon.oneYearNote,
    );
    _fiveYearController = TextEditingController(
      text: _draft.horizon.fiveYearNote,
    );
    _mitigationController = TextEditingController(text: _draft.mitigationPlan);
    _budgetController = TextEditingController(
      text: _draft.budgetAvailable == null
          ? ''
          : _draft.budgetAvailable!.round().toString(),
    );
    _syncQaControllers(initialQa);
  }

  void _syncQaControllers(List<ClarifyingQa> qa) {
    while (_qaControllers.length < qa.length) {
      _qaControllers.add(TextEditingController());
    }
    for (var i = 0; i < qa.length; i++) {
      if (_qaControllers[i].text != qa[i].answer) {
        _qaControllers[i].text = qa[i].answer;
      }
    }
  }

  @override
  void dispose() {
    _dilemmaController.dispose();
    _titleController.dispose();
    _todayController.dispose();
    _tenMinController.dispose();
    _tenMonthController.dispose();
    _tenYearController.dispose();
    _oneYearController.dispose();
    _fiveYearController.dispose();
    _mitigationController.dispose();
    _budgetController.dispose();
    _optionInputController.dispose();
    for (final c in _qaControllers) {
      c.dispose();
    }
    super.dispose();
  }

  DecisionDraft _snapshotDraft() {
    final qa = [
      for (var i = 0; i < _draft.clarifyingQa.length; i++)
        _draft.clarifyingQa[i].copyWith(
          answer: i < _qaControllers.length ? _qaControllers[i].text.trim() : '',
        ),
    ];
    return _draft.copyWith(
      title: _titleController.text.trim(),
      dilemmaText: _dilemmaController.text.trim(),
      clarifyingQa: qa,
      horizon: DecisionHorizon(
        todayNote: _todayController.text.trim(),
        tenMinNote: _tenMinController.text.trim(),
        tenMonthNote: _tenMonthController.text.trim(),
        tenYearNote: _tenYearController.text.trim(),
        oneYearNote: _oneYearController.text.trim(),
        fiveYearNote: _fiveYearController.text.trim(),
      ),
      mitigationPlan: _mitigationController.text.trim(),
    );
  }

  Future<void> _parseIntake({required bool useLlm}) async {
    final text = _dilemmaController.text.trim();
    if (text.isEmpty || _isParsing) return;
    setState(() {
      _isParsing = true;
      _statusMessage = null;
    });
    Object? llmError;
    try {
      final parser = ref.read(decisionParserProvider);
      final advisor = ref.read(decisionAdvisorProvider);
      final parsed = await parser.parseWithFallback(
        text,
        useLlm: useLlm,
        onLlmError: (e) => llmError = e,
      );
      if (!mounted) return;
      if (_dilemmaController.text.trim() != text) {
        setState(() {
          _isParsing = false;
          _statusMessage = 'Text changed while parsing — tap Parse again.';
        });
        return;
      }

      final current = _snapshotDraft();
      final nextOptions = parsed.options.isNotEmpty
          ? parsed.options
          : current.options;
      final nextWeights = Map<String, double>.from(current.weights);
      for (final c in parsed.criteria) {
        nextWeights.putIfAbsent(c, () => 5.0);
      }
      final nextQa = advisor.generateClarifyingQuestions(
        text,
        existing: current.clarifyingQa,
      );
      _syncQaControllers(nextQa);
      if (parsed.title.isNotEmpty) _titleController.text = parsed.title;

      final String msg;
      if (useLlm && !parsed.usedLlm) {
        msg = llmError is OfflineModelMissingException
            ? '${(llmError as OfflineModelMissingException).message} Used offline rules.'
            : 'Qwen unavailable — used offline rules.';
      } else if (parsed.usedLlm) {
        msg = 'Parsed with Qwen AI (offline) & refreshed questions.';
      } else {
        msg = 'Parsed offline & updated clarifying questions.';
      }

      setState(() {
        _draft = current.copyWith(
          title: _titleController.text.trim(),
          options: nextOptions,
          weights: nextWeights,
          clarifyingQa: nextQa,
          usedLlm: parsed.usedLlm,
        );
        _isParsing = false;
        _statusMessage = msg;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _statusMessage = 'Could not parse dilemma. Add options manually.';
      });
    }
  }

  void _addOption(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return;
    if (_draft.options.any((o) => o.toLowerCase() == clean.toLowerCase())) {
      return;
    }
    setState(() {
      _draft = _snapshotDraft().copyWith(options: [..._draft.options, clean]);
    });
    _optionInputController.clear();
  }

  void _onBudgetChanged(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('₹', '');
    final value = cleaned.isEmpty ? null : double.tryParse(cleaned);
    setState(() {
      _draft = _snapshotDraft().copyWith(
        budgetAvailable: value != null && value >= 0 ? value : null,
      );
    });
  }

  void _onOptionCostChanged(String option, String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('₹', '');
    final value = double.tryParse(cleaned);
    final nextCosts = Map<String, double>.from(_draft.optionCosts);
    if (cleaned.isEmpty || value == null || value < 0) {
      nextCosts.remove(option);
    } else {
      nextCosts[option] = value;
    }
    setState(() {
      _draft = _snapshotDraft().copyWith(optionCosts: nextCosts);
    });
  }

  void _autoScoreMoney() {
    final budget = _draft.budgetAvailable;
    if (budget == null || budget <= 0) return;
    final nextWeights = Map<String, double>.from(_draft.weights)
      ..putIfAbsent('Money', () => 5.0);
    final nextScores = {
      for (final e in _draft.scores.entries)
        e.key: Map<String, double>.from(e.value),
    };
    for (final option in _draft.options) {
      final cost = _draft.optionCosts[option];
      if (cost == null) continue;
      (nextScores[option] ??= {})['Money'] = suggestedMoneyScore(budget, cost);
    }
    setState(() {
      _draft = _snapshotDraft().copyWith(
        weights: nextWeights,
        scores: nextScores,
      );
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('Updated Money scores from your budget & costs.'),
      ),
    );
  }

  void _removeOption(String option) {
    final nextScores = Map<String, Map<String, double>>.from(_draft.scores)
      ..remove(option);
    final nextCosts = Map<String, double>.from(_draft.optionCosts)
      ..remove(option);
    final nextChosen = _draft.chosenOption == option
        ? null
        : _draft.chosenOption;
    setState(() {
      _draft = _snapshotDraft().copyWith(
        options: _draft.options.where((o) => o != option).toList(),
        scores: nextScores,
        optionCosts: nextCosts,
        chosenOption: nextChosen,
      );
    });
  }

  void _addCriterion(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return;
    if (_draft.weights.keys.any((k) => k.toLowerCase() == clean.toLowerCase())) {
      return;
    }
    final nextWeights = Map<String, double>.from(_draft.weights)
      ..[clean] = 5.0;
    setState(() {
      _draft = _snapshotDraft().copyWith(weights: nextWeights);
    });
  }

  void _removeCriterion(String criterion) {
    if (_draft.weights.length <= 1) return;
    final nextWeights = Map<String, double>.from(_draft.weights)
      ..remove(criterion);
    setState(() {
      _draft = _snapshotDraft().copyWith(weights: nextWeights);
    });
  }

  Future<void> _pickReviewDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.reviewDueAt ?? now.add(const Duration(days: 7)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draft = _snapshotDraft().copyWith(
        reviewDueAt: DateTime(picked.year, picked.month, picked.day, 9, 0),
      );
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final snap = _snapshotDraft();
    if (snap.dilemmaText.isEmpty && snap.title.isEmpty) {
      setState(() {
        _step = 0;
        _statusMessage = 'Please describe your dilemma or add a title first.';
      });
      return;
    }
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(decisionServiceProvider).saveDecision(snap);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            snap.id == null ? 'Faisla saved.' : 'Faisla updated.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _statusMessage = 'Could not save Faisla. Try again.';
      });
    }
  }

  void _goToStep(int next) {
    setState(() {
      _draft = _snapshotDraft();
      _step = next.clamp(0, _stepLabels.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final advisor = ref.read(decisionAdvisorProvider);
    final snapshot = _snapshotDraft();
    final domain = advisor.detectDomain(snapshot.dilemmaText);
    final flags = advisor.detectBlindSpots(snapshot);
    final evaluations = snapshot.evaluateOptions();
    final topOption = evaluations.isNotEmpty
        ? (option: evaluations.first.option, score: evaluations.first.score)
        : null;
    final topEvaluation = evaluations.isNotEmpty ? evaluations.first : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_draft.id == null ? 'New Faisla' : 'Edit Faisla'),
      ),
      body: Column(
        children: [
          // Step indicator chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                for (var i = 0; i < _stepLabels.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _goToStep(i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _step == i
                              ? AppTheme.slate
                              : (i < _step
                                    ? AppTheme.goldContainer
                                    : AppTheme.cardWhite),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _step == i
                                ? AppTheme.slate
                                : AppTheme.border,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}. ${_stepLabels[i]}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _step == i ? Colors.white : AppTheme.slate,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              children: [
                if (_step == 0) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                'What is the dilemma?',
                                style: theme.textTheme.titleMedium,
                              ),
                              const Spacer(),
                              StatusPill(
                                label: domain.label,
                                color: AppTheme.accentPurple,
                                backgroundColor: AppTheme.accentPurpleBg,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _dilemmaController,
                            maxLines: 4,
                            minLines: 3,
                            decoration: const InputDecoration(
                              hintText:
                                  'e.g. Job badlu ya startup karu, salary aur '
                                  'family stability important hai',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _isParsing
                                    ? null
                                    : () => _parseIntake(useLlm: false),
                                icon: const Icon(Icons.bolt_outlined, size: 17),
                                label: const Text('Parse (rules)'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _isParsing
                                    ? null
                                    : () => _parseIntake(useLlm: true),
                                icon: _isParsing
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.auto_awesome_outlined,
                                        size: 17,
                                      ),
                                label: const Text('Refine (Qwen AI)'),
                              ),
                            ],
                          ),
                          if (_statusMessage != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _statusMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppTheme.accentPurple,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: _titleController,
                            decoration: const InputDecoration(
                              labelText: 'Short title',
                              hintText: 'e.g. Job vs Startup',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Options to compare',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _optionInputController,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  decoration: const InputDecoration(
                                    hintText: 'Add an option…',
                                  ),
                                  onSubmitted: _addOption,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: () =>
                                    _addOption(_optionInputController.text),
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                          if (_draft.options.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final option in _draft.options)
                                  InputChip(
                                    label: Text(option),
                                    onDeleted: () => _removeOption(option),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              ActionChip(
                                avatar: const Icon(Icons.add, size: 15),
                                label: const Text('Add "Wait & review"'),
                                onPressed: () => _addOption('Wait & review'),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.add, size: 15),
                                label: const Text('Add "Hybrid / small test"'),
                                onPressed: () =>
                                    _addOption('Hybrid / small test'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '5 Clarifying Questions (${domain.label})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _draft.clarifyingQa.length; i++) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i + 1}. ${_draft.clarifyingQa[i].question}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _draft.clarifyingQa[i].subtitle,
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _qaControllers[i],
                              maxLines: 2,
                              minLines: 1,
                              decoration: const InputDecoration(
                                hintText: 'Your quick thought (optional)…',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ] else if (_step == 1) ...[
                  ScorecardSection(
                    draft: snapshot,
                    budgetController: _budgetController,
                    onBudgetChanged: _onBudgetChanged,
                    onOptionCostChanged: _onOptionCostChanged,
                    onAutoScoreMoney: _autoScoreMoney,
                    onWeightChanged: (criterion, value) => setState(() {
                      final w = Map<String, double>.from(_draft.weights)
                        ..[criterion] = value;
                      _draft = _snapshotDraft().copyWith(weights: w);
                    }),
                    onScoreChanged: (option, criterion, value) => setState(() {
                      final s = {
                        for (final e in _draft.scores.entries)
                          e.key: Map<String, double>.from(e.value),
                      };
                      (s[option] ??= {})[criterion] = value;
                      _draft = _snapshotDraft().copyWith(scores: s);
                    }),
                    onAddCriterion: _addCriterion,
                    onRemoveCriterion: _removeCriterion,
                    onAddOption: _addOption,
                    onRemoveOption: _removeOption,
                    onChooseOption: (option) => setState(() {
                      _draft = _snapshotDraft().copyWith(
                        chosenOption: _draft.chosenOption == option
                            ? null
                            : option,
                      );
                    }),
                  ),
                ] else if (_step == 2) ...[
                  HorizonSection(
                    todayController: _todayController,
                    tenMinController: _tenMinController,
                    tenMonthController: _tenMonthController,
                    tenYearController: _tenYearController,
                    oneYearController: _oneYearController,
                    fiveYearController: _fiveYearController,
                  ),
                ] else ...[
                  BlindSpotSection(
                    flags: flags,
                    mitigationController: _mitigationController,
                    status: _draft.status,
                    reviewDueAt: _draft.reviewDueAt,
                    chosenOption: _draft.chosenOption,
                    topOption: topOption,
                    topEvaluation: topEvaluation,
                    onStatusChanged: (status) => setState(() {
                      _draft = _snapshotDraft().copyWith(status: status);
                    }),
                    onPickReviewDate: _pickReviewDate,
                    onClearReviewDate: () => setState(() {
                      _draft = _snapshotDraft().copyWith(reviewDueAt: null);
                    }),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: ColoredBox(
        color: AppTheme.cardWhite,
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: Row(
              children: [
                if (_step > 0)
                  OutlinedButton(
                    onPressed: _isSaving ? null : () => _goToStep(_step - 1),
                    child: const Text('Back'),
                  )
                else
                  TextButton(
                    onPressed: _isSaving ? null : _save,
                    child: const Text('Save draft'),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isSaving
                        ? null
                        : (_step < _stepLabels.length - 1
                              ? () => _goToStep(_step + 1)
                              : _save),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _step < _stepLabels.length - 1
                                ? Icons.arrow_forward_rounded
                                : Icons.check_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _isSaving
                          ? 'Saving…'
                          : (_step < _stepLabels.length - 1
                                ? 'Next: ${_stepLabels[_step + 1]}'
                                : 'Save Faisla'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
