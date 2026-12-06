import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'package:printing/printing.dart';

import '../export/receipt_pdf.dart';
import 'bill_actions.dart';
import 'bill_customer.dart';
import 'discount_dialog.dart';
import 'veg_mark.dart';

/// The open bill: customer, items with quantity steppers, GST totals,
/// payment mode, and the KOT / Settle actions.
class CartPanel extends StatefulWidget {
  const CartPanel({
    super.key,
    required this.ticketId,
    required this.label,
    required this.onSettled,
  });

  final String ticketId;
  final String label;
  final ValueChanged<Order> onSettled;

  @override
  State<CartPanel> createState() => _CartPanelState();
}

class _CartPanelState extends State<CartPanel> {
  final _customerKey = GlobalKey<BillCustomerSectionState>();
  PaymentMode _mode = PaymentMode.cash;

  String get _ticketId => widget.ticketId;

  void _sendKot(PosStore store) {
    _customerKey.currentState?.commitDraft();
    final items = [
      for (final l in store.linesFor(_ticketId))
        if (l.pendingKot > 0) (l.item.name, l.pendingKot),
    ];
    final kot = store.sendKot(_ticketId);
    if (kot == null) return;
    final label = widget.label;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('KOT #$kot sent to kitchen · $label'),
        action: SnackBarAction(
          label: 'PRINT KOT',
          onPressed: () async {
            final bytes =
                await buildKotPdf(label: label, kotNumber: kot, items: items);
            await Printing.layoutPdf(
                name: 'KOT-$kot', onLayout: (_) async => bytes);
          },
        ),
      ),
    );
  }

  void _settle(PosStore store) {
    _customerKey.currentState?.commitDraft();
    final order = store.settle(_ticketId, _mode, label: widget.label);
    if (order != null) widget.onSettled(order);
  }

  Future<void> _editDiscount(PosStore store) async {
    final result = await showDiscountDialog(
      context,
      subtotal: store.billFor(_ticketId).subtotal,
      current: store.discountOf(_ticketId),
    );
    if (result != null) store.setTicketDiscount(_ticketId, result);
  }

  Future<void> _confirmClear(PosStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear this order?'),
        content: Text('All items on ${widget.label} will be removed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) store.clearTicket(_ticketId);
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lines = store.linesFor(_ticketId);
    final discount = store.discountOf(_ticketId);
    final bill = store.billFor(_ticketId);
    final pendingKot = lines.fold<int>(0, (s, l) => s + l.pendingKot);
    final itemCount = lines.fold<int>(0, (s, l) => s + l.qty);
    final isTakeaway = _ticketId == takeawayTicket;
    final muted = theme.textTheme.labelSmall
        ?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.4);

    return Material(
      color: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerLow
          : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Flexible(
                  child: Text(widget.label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                _Tag(
                  isTakeaway ? 'Takeaway' : 'Dine-in',
                  isTakeaway ? Icons.takeout_dining : Icons.restaurant,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Print bill (before payment)',
                  onPressed: lines.isEmpty
                      ? null
                      : () => printReceipt(
                          store.preBillOf(_ticketId, label: widget.label)),
                  icon: const Icon(Icons.print_outlined),
                ),
                IconButton(
                  tooltip: 'Clear order',
                  onPressed: lines.isEmpty ? null : () => _confirmClear(store),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: BillCustomerSection(key: _customerKey, ticketId: _ticketId),
          ),
          const Divider(height: 1),
          // Column headings
          Container(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(child: Text('ITEM', style: muted)),
                SizedBox(
                    width: 104,
                    child:
                        Text('QTY', textAlign: TextAlign.center, style: muted)),
                SizedBox(
                    width: 76,
                    child: Text('AMOUNT',
                        textAlign: TextAlign.right, style: muted)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: lines.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            size: 40, color: scheme.outline),
                        const SizedBox(height: 8),
                        Text('Tap menu items to add them',
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: lines.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (context, i) => _LineRow(
                      line: lines[i],
                      onQty: (q) =>
                          store.setQty(_ticketId, lines[i].item.id, q),
                    ),
                  ),
          ),
          // Totals and actions
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryRow(
                    'Subtotal ($itemCount items)', rupees(bill.subtotal)),
                _DiscountRow(
                  discount: discount,
                  amount: bill.discount,
                  onTap: lines.isEmpty ? null : () => _editDiscount(store),
                  onRemove: () => store.setTicketDiscount(_ticketId, null),
                ),
                _SummaryRow('CGST 2.5%', rupees(bill.cgst)),
                _SummaryRow('SGST 2.5%', rupees(bill.sgst)),
                if (bill.roundOff != 0)
                  _SummaryRow('Round off', rupees(bill.roundOff)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('Grand total',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Text(rupees(bill.total),
                        style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary)),
                  ],
                ),
                const SizedBox(height: 10),
                SegmentedButton<PaymentMode>(
                  segments: [
                    for (final m in PaymentMode.values)
                      ButtonSegment(
                        value: m,
                        label: Text(m.label),
                        icon: Icon(switch (m) {
                          PaymentMode.cash => Icons.payments_outlined,
                          PaymentMode.card => Icons.credit_card,
                          PaymentMode.upi => Icons.qr_code_2,
                        }),
                      ),
                  ],
                  selected: {_mode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed:
                            pendingKot == 0 ? null : () => _sendKot(store),
                        icon: const Icon(Icons.soup_kitchen_outlined),
                        label:
                            Text(pendingKot == 0 ? 'KOT' : 'KOT ($pendingKot)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: FilledButton.icon(
                        onPressed: lines.isEmpty ? null : () => _settle(store),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(lines.isEmpty
                            ? 'Settle'
                            : 'Settle ${rupees(bill.total)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.icon);

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(text,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: scheme.onSecondaryContainer)),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.onQty});

  final CartLine line;
  final ValueChanged<int> onQty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: VegMark(isVeg: line.item.isVeg, size: 12),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.item.name,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                Row(
                  children: [
                    Text(rupees(line.item.price),
                        style: theme.textTheme.bodySmall),
                    if (line.pendingKot > 0) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.circle,
                          size: 6, color: AppTheme.running),
                      const SizedBox(width: 3),
                      Text('${line.pendingKot} new',
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: AppTheme.running)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // Quantity stepper
          Container(
            width: 104,
            height: 32,
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                _StepButton(
                  icon: line.qty == 1 ? Icons.delete_outline : Icons.remove,
                  tooltip: line.qty == 1 ? 'Remove' : 'Remove one',
                  onTap: () => onQty(line.qty - 1),
                ),
                Expanded(
                  child: Text('${line.qty}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                _StepButton(
                  icon: Icons.add,
                  tooltip: 'Add one',
                  onTap: () => onQty(line.qty + 1),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 76,
            child: Text(rupees(line.amount),
                textAlign: TextAlign.right,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton(
      {required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon,
              size: 16, color: Theme.of(context).colorScheme.primary),
        ),
      ),
    );
  }
}

/// "Add discount" link, or the discount given with edit and remove.
class _DiscountRow extends StatelessWidget {
  const _DiscountRow({
    required this.discount,
    required this.amount,
    required this.onTap,
    required this.onRemove,
  });

  final Discount? discount;
  final double amount;
  final VoidCallback? onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (discount == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 30),
            visualDensity: VisualDensity.compact,
          ),
          onPressed: onTap,
          icon: const Icon(Icons.local_offer_outlined, size: 16),
          label: const Text('Add discount'),
        ),
      );
    }
    final style = theme.textTheme.bodySmall?.copyWith(
        color: scheme.error, fontSize: 13, fontWeight: FontWeight.w600);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          children: [
            Icon(Icons.local_offer, size: 14, color: scheme.error),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                [
                  'Discount (${discount!.label})',
                  if (discount!.reason.isNotEmpty) discount!.reason,
                ].join(' · '),
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            SizedBox(
              width: 24,
              height: 24,
              child: IconButton(
                tooltip: 'Remove discount',
                padding: EdgeInsets.zero,
                iconSize: 14,
                onPressed: onRemove,
                icon: const Icon(Icons.close),
              ),
            ),
            const Spacer(),
            Text('− ${rupees(amount)}', style: style),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value, style: style),
        ],
      ),
    );
  }
}
