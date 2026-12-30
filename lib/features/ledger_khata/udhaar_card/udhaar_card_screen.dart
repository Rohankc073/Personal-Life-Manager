import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'udhaar_card_controller.dart';
import 'udhaar_card_models.dart';
import 'udhaar_card_widget.dart';

/// Live editor and one-tap high-DPI PNG share screen for WhatsApp Udhaar cards.
///
/// The preview subtree watches only `data` via `.select(...)`, so toggling
/// export spinners or typing errors never rebuilds the card unnecessarily.
class UdhaarCardScreen extends ConsumerStatefulWidget {
  const UdhaarCardScreen({super.key, required this.initialData});

  final UdhaarCardData initialData;

  @override
  ConsumerState<UdhaarCardScreen> createState() => _UdhaarCardScreenState();
}

class _UdhaarCardScreenState extends ConsumerState<UdhaarCardScreen> {
  final _boundaryKey = GlobalKey();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialData.borrowerName,
    );
    final paise = widget.initialData.amountPaise.abs();
    final rupees = paise ~/ 100;
    final rest = paise % 100;
    _amountController = TextEditingController(
      text: rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}',
    );
    _noteController = TextEditingController(text: widget.initialData.note ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate(DateTime? current) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null || !mounted) return;
    ref
        .read(udhaarCardControllerProvider(widget.initialData).notifier)
        .setDueDate(picked);
  }

  Future<void> _share() async {
    final notifier = ref.read(
      udhaarCardControllerProvider(widget.initialData).notifier,
    );
    final ok = await notifier.exportAndShare(
      boundaryKey: _boundaryKey,
      isMounted: () => mounted,
    );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Udhaar card ready to share.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = udhaarCardControllerProvider(widget.initialData);
    final notifier = ref.read(provider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Share Udhaar Card')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Isolated preview subtree: only rebuilds when card data changes.
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Consumer(
                  builder: (_, ref, _) {
                    final data = ref.watch(provider.select((s) => s.data));
                    return UdhaarCardCaptureFrame(
                      boundaryKey: _boundaryKey,
                      data: data,
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),
            // Preset selector.
            Consumer(
              builder: (_, ref, _) {
                final preset = ref.watch(provider.select((s) => s.data.preset));
                return Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final option in UdhaarCardPreset.values)
                      ChoiceChip(
                        label: Text(option.theme.presetLabel),
                        avatar: Icon(option.theme.badgeIcon, size: 16),
                        selected: preset == option,
                        onSelected: (_) => notifier.setPreset(option),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Borrower / contact name',
                hintText: 'e.g. Ramesh Ji / रमेश जी',
                border: OutlineInputBorder(),
              ),
              onChanged: notifier.setBorrowerName,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Consumer(
                    builder: (_, ref, _) {
                      final currency = ref.watch(
                        provider.select((s) => s.data.currency),
                      );
                      return DropdownButtonFormField<String>(
                        initialValue: currency,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final c in kUdhaarCurrencies)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (value) {
                          if (value != null) notifier.setCurrency(value);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Consumer(
                    builder: (_, ref, _) {
                      final invalid = ref.watch(
                        provider.select((s) => s.amountInvalid),
                      );
                      return TextField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount',
                          hintText: '1500 or 1500.50',
                          errorText: invalid ? 'Enter a valid amount' : null,
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: notifier.setAmountText,
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Consumer(
              builder: (_, ref, _) {
                final dueDate = ref.watch(
                  provider.select((s) => s.data.dueDate),
                );
                return InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Due / settled date',
                    border: OutlineInputBorder(),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          dueDate == null
                              ? 'Not specified'
                              : DateFormat('dd MMM yyyy').format(dueDate),
                        ),
                      ),
                      if (dueDate != null)
                        IconButton(
                          tooltip: 'Clear date',
                          icon: const Icon(Icons.clear),
                          onPressed: () => notifier.setDueDate(null),
                        ),
                      TextButton.icon(
                        onPressed: () => _pickDueDate(dueDate),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: const Text('Pick'),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Ledger note (optional)',
                hintText: 'e.g. Doodh & grocery bill / दूध का हिसाब',
                border: OutlineInputBorder(),
              ),
              onChanged: notifier.setNote,
            ),
            const SizedBox(height: 12),
            Consumer(
              builder: (_, ref, _) {
                final ratio = ref.watch(provider.select((s) => s.pixelRatio));
                return Row(
                  children: [
                    const Text('Export DPI:'),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('2× (Low RAM)'),
                      selected: ratio == 2.0,
                      onSelected: (_) => notifier.setPixelRatio(2.0),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('3× (HD 1080p)'),
                      selected: ratio == 3.0,
                      onSelected: (_) => notifier.setPixelRatio(3.0),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Consumer(
              builder: (_, ref, _) {
                final error = ref.watch(provider.select((s) => s.lastError));
                if (error == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: MaterialBanner(
                    content: Text(error.message),
                    leading: Icon(
                      Icons.error_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    actions: [
                      TextButton(
                        onPressed: notifier.clearError,
                        child: const Text('Dismiss'),
                      ),
                    ],
                  ),
                );
              },
            ),
            Consumer(
              builder: (_, ref, _) {
                final isExporting = ref.watch(
                  provider.select((s) => s.isExporting),
                );
                final canShare = ref.watch(provider.select((s) => s.canShare));
                return FilledButton.icon(
                  onPressed: canShare ? _share : null,
                  icon: isExporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share_outlined),
                  label: Text(
                    isExporting
                        ? 'Preparing high-DPI PNG...'
                        : 'Share on WhatsApp / Apps',
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
