import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../export/report_export.dart';
import '../export/save_file.dart';
import '../models.dart';
import '../state/pos_store.dart';
import '../state/session.dart';
import '../state/sales_report.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/date_range_bar.dart';
import '../widgets/veg_mark.dart';

/// Sales reports for any date range: totals, trend, payment modes, order
/// types, categories, items, tax, customers and discounts.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

enum _Export { excel, pdf, print }

class _ReportsScreenState extends State<ReportsScreen> {
  DateRangeChoice _range = DateRangeChoice.today();

  /// The report currently on screen, for exporting.
  SalesReport? _shown;
  bool _exporting = false;

  Future<void> _export(_Export kind) async {
    final report = _shown;
    if (report == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final profileName = PosScope.of(context).profile.name;
    final restaurant = profileName.isNotEmpty
        ? profileName
        : SessionScope.of(context).restaurantName ?? 'Restaurant';
    setState(() => _exporting = true);
    try {
      switch (kind) {
        case _Export.excel:
          final name = reportFileName(report.range, 'xlsx');
          await saveFile(
            Uint8List.fromList(
                buildReportExcel(report, restaurant: restaurant)),
            fileName: name,
            mimeType: xlsxMime,
          );
          messenger.showSnackBar(SnackBar(content: Text('Saved $name')));
        case _Export.pdf:
          final name = reportFileName(report.range, 'pdf');
          await saveFile(
            await buildReportPdf(report, restaurant: restaurant),
            fileName: name,
            mimeType: pdfMime,
          );
          messenger.showSnackBar(SnackBar(content: Text('Saved $name')));
        case _Export.print:
          final bytes = await buildReportPdf(report, restaurant: restaurant);
          await Printing.layoutPdf(
            name: reportFileName(report.range, 'pdf'),
            onLayout: (_) async => bytes,
          );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            PopupMenuButton<_Export>(
              tooltip: 'Export report',
              onSelected: _export,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _Export.excel,
                  child: ListTile(
                    leading: Icon(Icons.table_view_outlined),
                    title: Text('Excel (.xlsx)'),
                    subtitle: Text('Summary, daily, items, bills'),
                  ),
                ),
                PopupMenuItem(
                  value: _Export.pdf,
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('PDF report'),
                  ),
                ),
                PopupMenuItem(
                  value: _Export.print,
                  child: ListTile(
                    leading: Icon(Icons.print_outlined),
                    title: Text('Print'),
                  ),
                ),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Chip(
                  avatar: Icon(Icons.file_download_outlined, size: 18),
                  label: Text('Export'),
                ),
              ),
            ),
          const ThemeToggleButton(),
          const SizedBox(width: 8),
        ],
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
          const Divider(height: 1),
          Expanded(
            child: RangeOrders(
              range: _range,
              builder: (context, orders, loading) => Stack(
                children: [
                  _ReportBody(
                      report: _shown = SalesReport(orders, range: _range)),
                  if (loading)
                    const Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final kpis = _KpiGrid(report: r, width: constraints.maxWidth - 32);
      final trend = _TrendCard(report: r);
      final modes = _PaymentModesCard(report: r);
      final types = _OrderTypeCard(report: r);
      final tax = _TaxCard(report: r);
      final categories = _CategoryCard(report: r);
      final items = _ItemsCard(report: r);
      final customers = _CustomersCard(report: r);
      final discounts = _DiscountsCard(report: r);

      if (r.bills == 0) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            kpis,
            const SizedBox(height: 48),
            const _Empty('No bills in these dates'),
          ],
        );
      }

      if (!wide) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            kpis,
            for (final w in [
              trend,
              modes,
              types,
              categories,
              items,
              tax,
              customers,
              discounts
            ]) ...[const SizedBox(height: 16), w],
          ],
        );
      }

      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          kpis,
          const SizedBox(height: 16),
          trend,
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: modes),
              const SizedBox(width: 16),
              Expanded(child: types),
              const SizedBox(width: 16),
              Expanded(child: tax),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: items),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: Column(
                  children: [
                    categories,
                    const SizedBox(height: 16),
                    customers,
                    const SizedBox(height: 16),
                    discounts,
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    });
  }
}

// ---------------------------------------------------------------------------
// Building blocks

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.insert_chart_outlined, size: 40, color: scheme.outline),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// A label, an amount and a thin bar showing its share of [whole].
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.label,
    required this.value,
    required this.whole,
    this.detail,
    this.color,
    this.leading,
  });

  final String label;
  final double value;
  final double whole;
  final String? detail;
  final Color? color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = whole == 0 ? 0.0 : (value / whole).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 8)],
              Expanded(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w500)),
              ),
              if (detail != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(detail!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              Text(rupees(value),
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              SizedBox(
                width: 44,
                child: Text(percent(value, whole),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: color ?? scheme.primary,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.bold = false, this.color});

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style =
        (bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)
            ?.copyWith(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sections

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.report, required this.width});

  final SalesReport report;
  final double width;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final best = r.bestDay;
    int? peakHour;
    for (var h = 0; h < 24; h++) {
      if (r.byHour[h] > 0 &&
          (peakHour == null || r.byHour[h] > r.byHour[peakHour])) {
        peakHour = h;
      }
    }
    final tiles = [
      _Kpi('Total sales', rupees(r.totalCollected), Icons.currency_rupee,
          highlight: true, note: 'incl. GST'),
      _Kpi('Bills', '${r.bills}', Icons.receipt_long_outlined,
          note: '${r.itemsSold} items sold'),
      _Kpi('Avg bill value', rupees(r.averageBill), Icons.trending_up),
      _Kpi('Net sales', rupees(r.netSales),
          Icons.account_balance_wallet_outlined,
          note: 'after discount, before GST'),
      _Kpi('Discounts', rupees(r.discounts), Icons.local_offer_outlined,
          note: '${r.discountedBills} bills'),
      _Kpi('GST collected', rupees(r.tax), Icons.account_balance_outlined),
      if (r.range.days > 1)
        _Kpi('Best day', best == null ? '—' : rupees(best.value),
            Icons.emoji_events_outlined,
            note: best == null ? null : longDate(best.key))
      else
        _Kpi('Peak hour', peakHour == null ? '—' : hourLabel(peakHour),
            Icons.schedule,
            note: peakHour == null ? null : rupees(r.byHour[peakHour])),
      _Kpi('Customers', '${r.topCustomers.length}', Icons.people_outline,
          note: 'with a saved profile'),
    ];
    final columns = width >= 1100
        ? 4
        : width >= 700
            ? 4
            : 2;
    final tileWidth = (width - (columns - 1) * 12) / columns;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final t in tiles) SizedBox(width: tileWidth, child: t),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.title, this.value, this.icon,
      {this.note, this.highlight = false});

  final String title;
  final String value;
  final IconData icon;
  final String? note;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = highlight ? scheme.onPrimary : scheme.onSurface;
    final muted = highlight
        ? scheme.onPrimary.withOpacity(0.85)
        : scheme.onSurfaceVariant;
    return Card(
      margin: EdgeInsets.zero,
      color: highlight ? scheme.primary : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                ),
                Icon(icon, size: 18, color: highlight ? fg : scheme.primary),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800, color: fg)),
            ),
            const SizedBox(height: 2),
            Text(note ?? ' ',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final List<(String, String, double)> bars;
    final String title;
    if (r.range.days > 1) {
      title = 'Sales by day';
      bars = [
        for (final e in r.days) (dayMonth(e.key), longDate(e.key), e.value),
      ];
    } else {
      title = 'Sales by hour';
      // From the first to the last hour with sales, at least 10 AM-11 PM.
      var first = 10, last = 23;
      for (var h = 0; h < 24; h++) {
        if (r.byHour[h] > 0) {
          first = math.min(first, h);
          last = math.max(last, h);
        }
      }
      bars = [
        for (var h = first; h <= last; h++)
          (hourLabel(h).replaceAll(' ', ''), hourLabel(h), r.byHour[h]),
      ];
    }
    return _Section(
      title: title,
      icon: Icons.bar_chart,
      child: _BarChart(bars: bars),
    );
  }
}

/// Simple vertical bars: (axis label, tooltip label, value).
class _BarChart extends StatelessWidget {
  const _BarChart({required this.bars});

  final List<(String, String, double)> bars;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxValue = bars.fold<double>(0, (m, b) => math.max(m, b.$3));
    const chartHeight = 160.0;
    final labelStyle =
        theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);

    return LayoutBuilder(builder: (context, constraints) {
      const minBar = 22.0;
      final fits = bars.length * minBar <= constraints.maxWidth;
      final slot = fits ? constraints.maxWidth / bars.length : minBar;
      // Show every nth axis label so they don't overlap.
      final every = math.max(1, (44 / slot).ceil());

      final chart = SizedBox(
        width: slot * bars.length,
        child: Column(
          children: [
            SizedBox(
              height: chartHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in bars)
                    SizedBox(
                      width: slot,
                      child: Tooltip(
                        message: '${b.$2}\n${rupees(b.$3)}',
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: math.min(slot * 0.65, 36),
                            height: maxValue == 0
                                ? 2
                                : math.max(2, chartHeight * b.$3 / maxValue),
                            decoration: BoxDecoration(
                              color: b.$3 == maxValue && maxValue > 0
                                  ? scheme.primary
                                  : scheme.primary.withOpacity(0.45),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4)),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final (i, b) in bars.indexed)
                  SizedBox(
                    width: slot,
                    child: Text(i % every == 0 ? b.$1 : '',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: labelStyle),
                  ),
              ],
            ),
          ],
        ),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Highest: ${rupeesShort(maxValue)}', style: labelStyle),
          const SizedBox(height: 8),
          fits
              ? chart
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true, // start at the latest
                  child: chart,
                ),
        ],
      );
    });
  }
}

class _PaymentModesCard extends StatelessWidget {
  const _PaymentModesCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final colors = {
      PaymentMode.cash: AppTheme.free,
      PaymentMode.card: const Color(0xFF1E88E5),
      PaymentMode.upi: const Color(0xFF8E24AA),
    };
    return _Section(
      title: 'Payment modes',
      icon: Icons.payments_outlined,
      child: Column(
        children: [
          for (final m in PaymentMode.values)
            _ShareRow(
              label: m.label,
              value: r.byMode[m]!,
              whole: r.totalCollected,
              detail: '${r.billsByMode[m]} bills',
              color: colors[m],
            ),
        ],
      ),
    );
  }
}

class _OrderTypeCard extends StatelessWidget {
  const _OrderTypeCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return _Section(
      title: 'Order types',
      icon: Icons.restaurant,
      child: Column(
        children: [
          _ShareRow(
            label: 'Dine-in',
            value: r.dineInSales,
            whole: r.totalCollected,
            detail: '${r.dineInBills} bills',
            leading: const Icon(Icons.table_restaurant_outlined, size: 18),
          ),
          _ShareRow(
            label: 'Takeaway',
            value: r.takeawaySales,
            whole: r.totalCollected,
            detail: '${r.takeawayBills} bills',
            color: AppTheme.running,
            leading: const Icon(Icons.takeout_dining_outlined, size: 18),
          ),
        ],
      ),
    );
  }
}

class _TaxCard extends StatelessWidget {
  const _TaxCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final scheme = Theme.of(context).colorScheme;
    return _Section(
      title: 'Sales & tax summary',
      icon: Icons.summarize_outlined,
      child: Column(
        children: [
          _AmountRow('Gross sales', rupees(r.grossSales)),
          _AmountRow('Discounts', '− ${rupees(r.discounts)}',
              color: r.discounts > 0 ? scheme.error : null),
          _AmountRow('Net sales (taxable)', rupees(r.netSales)),
          _AmountRow('CGST 2.5%', rupees(r.cgst)),
          _AmountRow('SGST 2.5%', rupees(r.sgst)),
          _AmountRow('Round off', rupees(r.roundOff)),
          const Divider(),
          _AmountRow('Total collected', rupees(r.totalCollected), bold: true),
          if (r.cancelled.isNotEmpty)
            _AmountRow('Cancelled bills (${r.cancelled.length}, not counted)',
                rupees(r.cancelledAmount),
                color: scheme.error),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return _Section(
      title: 'Category-wise sales',
      icon: Icons.category_outlined,
      child: Column(
        children: [
          for (final c in r.categories)
            _ShareRow(
              label: c.name,
              value: c.amount,
              whole: r.netSales,
              detail: '${c.qty} qty',
            ),
        ],
      ),
    );
  }
}

class _ItemsCard extends StatefulWidget {
  const _ItemsCard({required this.report});

  final SalesReport report;

  @override
  State<_ItemsCard> createState() => _ItemsCardState();
}

enum _ItemSort { amount, qty, name }

class _ItemsCardState extends State<_ItemsCard> {
  static const _collapsed = 10;
  bool _showAll = false;
  _ItemSort _sort = _ItemSort.amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = widget.report.items;
    switch (_sort) {
      case _ItemSort.amount:
        break; // already by amount
      case _ItemSort.qty:
        items.sort((a, b) => b.qty.compareTo(a.qty));
      case _ItemSort.name:
        items.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    final shown = _showAll ? items : items.take(_collapsed).toList();
    final head = theme.textTheme.labelSmall
        ?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.4);

    return _Section(
      title: 'Item-wise sales (${items.length} items)',
      icon: Icons.restaurant_menu,
      trailing: PopupMenuButton<_ItemSort>(
        tooltip: 'Sort items',
        initialValue: _sort,
        onSelected: (s) => setState(() => _sort = s),
        itemBuilder: (_) => const [
          PopupMenuItem(value: _ItemSort.amount, child: Text('By amount')),
          PopupMenuItem(value: _ItemSort.qty, child: Text('By quantity')),
          PopupMenuItem(value: _ItemSort.name, child: Text('By name')),
        ],
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort, size: 18, color: scheme.primary),
            const SizedBox(width: 4),
            Text(
                switch (_sort) {
                  _ItemSort.amount => 'Amount',
                  _ItemSort.qty => 'Quantity',
                  _ItemSort.name => 'Name',
                },
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: scheme.primary)),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                SizedBox(width: 28, child: Text('#', style: head)),
                Expanded(child: Text('ITEM', style: head)),
                SizedBox(
                    width: 48,
                    child:
                        Text('QTY', textAlign: TextAlign.right, style: head)),
                SizedBox(
                    width: 96,
                    child: Text('AMOUNT',
                        textAlign: TextAlign.right, style: head)),
              ],
            ),
          ),
          for (final (i, it) in shown.indexed)
            Container(
              decoration: BoxDecoration(
                border: Border(
                    bottom:
                        BorderSide(color: scheme.outlineVariant, width: 0.5)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                      width: 28,
                      child:
                          Text('${i + 1}', style: theme.textTheme.bodySmall)),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: VegMark(isVeg: it.isVeg, size: 11),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(it.name,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500)),
                        Text(it.category,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  SizedBox(
                      width: 48,
                      child: Text('${it.qty}', textAlign: TextAlign.right)),
                  SizedBox(
                    width: 96,
                    child: Text(rupees(it.amount),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          if (items.length > _collapsed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton.icon(
                onPressed: () => setState(() => _showAll = !_showAll),
                icon: Icon(_showAll ? Icons.expand_less : Icons.expand_more),
                label:
                    Text(_showAll ? 'Show fewer' : 'Show all ${items.length}'),
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomersCard extends StatelessWidget {
  const _CustomersCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final top = report.topCustomers.take(5).toList();
    return _Section(
      title: 'Top customers',
      icon: Icons.people_outline,
      child: top.isEmpty
          ? const Text('No bills with a customer in these dates')
          : Column(
              children: [
                for (final c in top)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 16,
                      child: Text(c.name.isEmpty
                          ? '?'
                          : c.name.characters.first.toUpperCase()),
                    ),
                    title: Text(c.name),
                    subtitle: Text('${c.bills} bill${c.bills == 1 ? '' : 's'}'),
                    trailing: Text(rupees(c.spent),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
    );
  }
}

class _DiscountsCard extends StatelessWidget {
  const _DiscountsCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final list = r.discountedOrders.take(6).toList();
    final theme = Theme.of(context);
    return _Section(
      title: 'Discounts',
      icon: Icons.local_offer_outlined,
      trailing: Text(
          '${r.discountedBills} bills · ${percent(r.discounts, r.grossSales)} of gross',
          style: theme.textTheme.labelSmall),
      child: list.isEmpty
          ? const Text('No discounts given in these dates')
          : Column(
              children: [
                for (final o in list)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('Bill #${o.number} · ${o.label}'),
                    subtitle: Text([
                      '${dayMonth(o.time)} ${hhmm(o.time)}',
                      if (o.discount != null) o.discount!.label,
                      if (o.discount?.reason.isNotEmpty ?? false)
                        o.discount!.reason,
                      if (o.customerName != null) o.customerName!,
                    ].join(' · ')),
                    trailing: Text('− ${rupees(o.bill.discount)}',
                        style: TextStyle(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
    );
  }
}
