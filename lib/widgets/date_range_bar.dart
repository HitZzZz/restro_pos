import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../state/sales_report.dart';
import '../utils/format.dart';

/// Date filter: Today, Yesterday, Last 7 days, … and a Custom range picker,
/// with the dates the current choice covers.
class DateRangeBar extends StatelessWidget {
  const DateRangeBar({super.key, required this.value, required this.onChanged});

  final DateRangeChoice value;
  final ValueChanged<DateRangeChoice> onChanged;

  Future<void> _pickCustom(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: DateTimeRange(start: value.start, end: value.lastDay),
      helpText: 'Select dates',
      saveText: 'Apply',
    );
    if (picked != null) {
      onChanged(DateRangeChoice.custom(picked.start, picked.end));
    }
  }

  void _step(int direction) {
    // Move the same-length window back or forward in time.
    final days = value.days * direction;
    DateTime shift(DateTime d) => DateTime(d.year, d.month, d.day + days);
    onChanged(DateRangeChoice.custom(shift(value.start), shift(value.lastDay)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presets = DateRangeChoice.presets();
    final isPreset = presets.contains(value);
    final now = DateTime.now();
    final canGoForward =
        value.end.isBefore(DateTime(now.year, now.month, now.day + 1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in presets)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(p.label),
                    selected: p == value,
                    showCheckmark: false,
                    onSelected: (_) => onChanged(p),
                  ),
                ),
              ChoiceChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: const Text('Custom'),
                selected: !isPreset,
                showCheckmark: false,
                onSelected: (_) => _pickCustom(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous period',
              visualDensity: VisualDensity.compact,
              onPressed: () => _step(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _pickCustom(context),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(
                    value.days == 1
                        ? longDate(value.start)
                        : '${dateSpan(value.start, value.lastDay)} · ${value.days} days',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next period',
              visualDensity: VisualDensity.compact,
              onPressed: canGoForward ? () => _step(1) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }
}

/// Loads the bills in [range] and rebuilds with them. Today's bills are
/// taken live from the store, so new bills appear straight away.
class RangeOrders extends StatefulWidget {
  const RangeOrders({super.key, required this.range, required this.builder});

  final DateRangeChoice range;
  final Widget Function(BuildContext context, List<Order> orders, bool loading)
      builder;

  @override
  State<RangeOrders> createState() => _RangeOrdersState();
}

class _RangeOrdersState extends State<RangeOrders> {
  List<Order> _past = const [];
  bool _loading = true;
  Object? _error;
  int _request = 0;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  int? _ordersVersion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load at first, and again when a past bill changes (e.g. is cancelled).
    final version = PosScope.of(context).ordersVersion;
    if (version != _ordersVersion) {
      _ordersVersion = version;
      _load();
    }
  }

  @override
  void didUpdateWidget(RangeOrders oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range != widget.range) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    final r = widget.range;
    final pastEnd = r.end.isAfter(_today) ? _today : r.end;
    // Called from didChangeDependencies / didUpdateWidget, which rebuild
    // anyway, so no setState here.
    _loading = true;
    _error = null;
    try {
      final past = r.start.isBefore(pastEnd)
          ? await PosScope.of(context).ordersBetween(r.start, pastEnd)
          : const <Order>[];
      if (!mounted || request != _request) return;
      setState(() {
        _past = past;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _past = const [];
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final r = widget.range;
    final today = _today;
    final includesToday = !r.start.isAfter(today) && r.end.isAfter(today);
    final orders = [
      ..._past.where((o) => o.day != today),
      if (includesToday) ...store.orders,
    ]..sort((a, b) => a.time.compareTo(b.time));

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40),
              const SizedBox(height: 8),
              const Text('Could not load bills for these dates.'),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () {
                  _load();
                  setState(() {});
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    return widget.builder(context, orders, _loading);
  }
}
