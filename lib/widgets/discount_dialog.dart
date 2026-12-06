import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../utils/format.dart';

/// Asks for a bill discount as a percentage or a rupee amount.
///
/// Returns the new discount, a zero-value discount when the user removes it,
/// or null when they cancel.
Future<Discount?> showDiscountDialog(
  BuildContext context, {
  required double subtotal,
  Discount? current,
}) =>
    showDialog<Discount>(
      context: context,
      builder: (_) => _DiscountDialog(subtotal: subtotal, current: current),
    );

class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog({required this.subtotal, this.current});

  final double subtotal;
  final Discount? current;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<_DiscountDialog> {
  late DiscountType _type = widget.current?.type ?? DiscountType.percent;
  late final _value = TextEditingController(
      text: widget.current == null ? '' : _plain(widget.current!.value));
  late final _reason =
      TextEditingController(text: widget.current?.reason ?? '');

  static const _quickPercents = [5, 10, 15, 20, 25];
  static const _reasons = ['Regular customer', 'Staff', 'Owner', 'Complaint'];

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
    super.dispose();
  }

  double get _number => double.tryParse(_value.text.trim()) ?? 0;

  String? get _error {
    if (_value.text.trim().isEmpty) return null;
    final v = double.tryParse(_value.text.trim());
    if (v == null || v < 0) return 'Enter a number';
    if (_type == DiscountType.percent && v > 100) return 'At most 100%';
    if (_type == DiscountType.flat && v > widget.subtotal) {
      return 'More than the bill (${rupees(widget.subtotal)})';
    }
    return null;
  }

  Discount get _discount =>
      Discount(_type, _number, reason: _reason.text.trim());

  void _apply() {
    if (_error != null || _number <= 0) return;
    Navigator.pop(context, _discount);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final off = _error == null ? _discount.amountOn(widget.subtotal) : 0.0;
    return AlertDialog(
      title: const Text('Discount'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<DiscountType>(
                segments: const [
                  ButtonSegment(
                      value: DiscountType.percent,
                      label: Text('Percent %'),
                      icon: Icon(Icons.percent)),
                  ButtonSegment(
                      value: DiscountType.flat,
                      label: Text('Amount ₹'),
                      icon: Icon(Icons.currency_rupee)),
                ],
                selected: {_type},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _value,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  labelText: _type == DiscountType.percent
                      ? 'Discount %'
                      : 'Discount amount',
                  prefixText: _type == DiscountType.flat ? '₹ ' : null,
                  suffixText: _type == DiscountType.percent ? '%' : null,
                  errorText: _error,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _apply(),
              ),
              if (_type == DiscountType.percent) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _quickPercents)
                      ChoiceChip(
                        label: Text('$p%'),
                        selected: _number == p,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _value.text = '$p'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _reason,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Reason (optional)'),
                onSubmitted: (_) => _apply(),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in _reasons)
                    ActionChip(
                      label: Text(r),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _reason.text = r),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _line('Bill subtotal', rupees(widget.subtotal)),
                    _line('Discount', '− ${rupees(off)}',
                        color: theme.colorScheme.error),
                    _line('After discount', rupees(widget.subtotal - off),
                        bold: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const Discount(DiscountType.flat, 0)),
            child: const Text('Remove discount'),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _error == null && _number > 0 ? _apply : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _line(String label, String value, {Color? color, bool bold = false}) {
    final style = TextStyle(
        color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ]),
    );
  }
}
