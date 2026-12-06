import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../state/sales_report.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/bill_actions.dart';
import '../widgets/date_range_bar.dart';

/// Settled bills for any date range, newest first, with search and a
/// payment-mode filter.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  DateRangeChoice _range = DateRangeChoice.today();
  PaymentMode? _mode;
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Order o) {
    if (_mode != null && o.paymentMode != _mode) return false;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final number = q.startsWith('#') ? q.substring(1) : q;
    return '${o.number}' == number ||
        o.label.toLowerCase().contains(q) ||
        (o.customerName?.toLowerCase().contains(q) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
            child: DateRangeBar(
              value: _range,
              onChanged: (r) => setState(() => _range = r),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Bill no., table or customer',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
                for (final m in [null, ...PaymentMode.values])
                  ChoiceChip(
                    label: Text(m?.label ?? 'All modes'),
                    selected: _mode == m,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _mode = m),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: RangeOrders(
              range: _range,
              builder: (context, all, loading) {
                final orders = all.where(_matches).toList().reversed.toList();
                final total = orders
                    .where((o) => !o.voided)
                    .fold<double>(0, (s, o) => s + o.bill.total);
                final multiDay = _range.days > 1;
                final children = <Widget>[];
                DateTime? day;
                for (final o in orders) {
                  if (multiDay && o.day != day) {
                    day = o.day;
                    final dayOrders = orders.where((x) => x.day == day);
                    children.add(_DayHeader(
                      day: day,
                      bills: dayOrders.length,
                      total: dayOrders
                          .where((x) => !x.voided)
                          .fold(0, (s, x) => s + x.bill.total),
                    ));
                  }
                  children.add(_OrderCard(order: o, showDate: multiDay));
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (loading) const LinearProgressIndicator(minHeight: 2),
                    Container(
                      color: theme.colorScheme.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Text('${orders.length} bills',
                              style: theme.textTheme.titleSmall),
                          const Spacer(),
                          Text('Total ${rupees(total)}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.primary)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: orders.isEmpty
                          ? Center(
                              child: Text(loading
                                  ? 'Loading bills…'
                                  : all.isEmpty
                                      ? 'No settled bills in these dates'
                                      : 'No bills match the filters'))
                          : ListView(
                              padding: const EdgeInsets.all(12),
                              children: children,
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(
      {required this.day, required this.bills, required this.total});

  final DateTime day;
  final int bills;
  final double total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(longDate(day),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          Text('$bills bills · ${rupees(total)}', style: muted),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, this.showDate = false});

  final Order order;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bill = order.bill;
    return Card(
      color: order.voided ? theme.colorScheme.surfaceContainerHigh : null,
      child: ExpansionTile(
        shape: const Border(),
        title: Row(
          children: [
            Flexible(
              child: Text('Bill #${order.number} · ${order.label}',
                  overflow: TextOverflow.ellipsis,
                  style: order.voided
                      ? TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: theme.colorScheme.onSurfaceVariant)
                      : null),
            ),
            if (order.voided) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('Cancelled',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.onError)),
              ),
            ],
            if (bill.discount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('${order.discount?.label ?? ''} off'.trim(),
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.onErrorContainer)),
              ),
            ],
          ],
        ),
        subtitle: Text([
          if (showDate) dayMonth(order.time),
          hhmm(order.time),
          order.paymentMode.label,
          '${order.itemCount} items',
          if (order.customerName != null) order.customerName!,
        ].join(' · ')),
        trailing: Text(rupees(bill.total),
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          for (final l in order.lines)
            _Row('${l.item.name} × ${l.qty}', rupees(l.amount)),
          const Divider(),
          _Row('Subtotal', rupees(bill.subtotal)),
          if (bill.discount > 0)
            _Row(
              [
                'Discount',
                if (order.discount != null) '(${order.discount!.label})',
                if (order.discount?.reason.isNotEmpty ?? false)
                  '· ${order.discount!.reason}',
              ].join(' '),
              '− ${rupees(bill.discount)}',
              color: theme.colorScheme.error,
            ),
          _Row('CGST 2.5%', rupees(bill.cgst)),
          _Row('SGST 2.5%', rupees(bill.sgst)),
          _Row('Round off', rupees(bill.roundOff)),
          _Row('Total', rupees(bill.total), bold: true),
          if (order.voided)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'Cancelled${order.voidReason.isEmpty ? '' : ': ${order.voidReason}'}',
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => showBillActions(context, order),
                icon: Icon(
                    PosScope.of(context).profile.sendBills
                        ? Icons.send_outlined
                        : Icons.print_outlined,
                    size: 18),
                label: Text(PosScope.of(context).profile.sendBills
                    ? 'Send / print'
                    : 'Print / save'),
              ),
              if (!order.voided)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error),
                  onPressed: () => confirmVoid(context, order),
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('Cancel bill'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.color, this.bold = false});

  final String label;
  final String value;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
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
