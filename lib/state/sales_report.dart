import '../models.dart';

/// A period of time to report on: [start] inclusive, [end] exclusive, both
/// at midnight local time.
class DateRangeChoice {
  const DateRangeChoice(this.label, this.start, this.end);

  final String label;
  final DateTime start;
  final DateTime end;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime _addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  static DateRangeChoice today() {
    final t = _today();
    return DateRangeChoice('Today', t, _addDays(t, 1));
  }

  static DateRangeChoice yesterday() {
    final t = _today();
    return DateRangeChoice('Yesterday', _addDays(t, -1), t);
  }

  static DateRangeChoice lastDays(int n) {
    final t = _today();
    return DateRangeChoice('Last $n days', _addDays(t, 1 - n), _addDays(t, 1));
  }

  static DateRangeChoice thisMonth() {
    final t = _today();
    return DateRangeChoice(
        'This month', DateTime(t.year, t.month), _addDays(t, 1));
  }

  static DateRangeChoice lastMonth() {
    final t = _today();
    return DateRangeChoice(
        'Last month', DateTime(t.year, t.month - 1), DateTime(t.year, t.month));
  }

  /// [first] to [last], both days included.
  static DateRangeChoice custom(DateTime first, DateTime last) {
    final s = DateTime(first.year, first.month, first.day);
    return DateRangeChoice('Custom', s, _addDays(last, 1));
  }

  static List<DateRangeChoice> presets() => [
        today(),
        yesterday(),
        lastDays(7),
        lastDays(30),
        thisMonth(),
        lastMonth(),
      ];

  /// Number of calendar days covered.
  int get days => DateTime.utc(end.year, end.month, end.day)
      .difference(DateTime.utc(start.year, start.month, start.day))
      .inDays;

  /// The last day included.
  DateTime get lastDay => _addDays(end, -1);

  @override
  bool operator ==(Object other) =>
      other is DateRangeChoice && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Sales of one item or category in a report.
class SalesLine {
  SalesLine(this.name, {this.category = '', this.isVeg = true});

  final String name;
  final String category;
  final bool isVeg;
  int qty = 0;
  double amount = 0;
}

/// Totals for one customer in a report.
class CustomerSales {
  CustomerSales(this.id, this.name);

  final String id;
  final String name;
  int bills = 0;
  double spent = 0;
}

/// Everything the reports screen shows, worked out from a list of bills.
class SalesReport {
  SalesReport(this.allOrders, {required this.range})
      : orders = [
          for (final o in allOrders)
            if (!o.voided) o
        ],
        cancelled = [
          for (final o in allOrders)
            if (o.voided) o
        ] {
    for (final o in orders) {
      final b = o.bill;
      grossSales += b.subtotal;
      discounts += b.discount;
      cgst += b.cgst;
      sgst += b.sgst;
      roundOff += b.roundOff;
      totalCollected += b.total;
      itemsSold += o.itemCount;
      if (b.discount > 0) discountedBills++;

      byMode[o.paymentMode] = byMode[o.paymentMode]! + b.total;
      billsByMode[o.paymentMode] = billsByMode[o.paymentMode]! + 1;

      if (o.isTakeaway) {
        takeawaySales += b.total;
        takeawayBills++;
      } else {
        dineInSales += b.total;
        dineInBills++;
      }

      byDay.update(o.day, (v) => v + b.total, ifAbsent: () => b.total);
      byHour[o.time.hour] += b.total;

      // Item and category amounts are shares of the bill after discount, so
      // they add up to net sales.
      final share = b.subtotal == 0 ? 0.0 : b.taxable / b.subtotal;
      for (final l in o.lines) {
        final item = _items.putIfAbsent(
            l.item.id,
            () => SalesLine(l.item.name,
                category: l.item.category, isVeg: l.item.isVeg));
        item
          ..qty += l.qty
          ..amount += l.amount * share;
        final cat = _categories.putIfAbsent(
            l.item.category, () => SalesLine(l.item.category));
        cat
          ..qty += l.qty
          ..amount += l.amount * share;
      }

      if (o.customerId != null) {
        final c = _customers.putIfAbsent(o.customerId!,
            () => CustomerSales(o.customerId!, o.customerName ?? ''));
        c
          ..bills += 1
          ..spent += b.total;
      }
    }
    // Every day in the range appears, even days with no sales.
    for (var d = range.start;
        d.isBefore(range.end);
        d = DateTime(d.year, d.month, d.day + 1)) {
      byDay.putIfAbsent(d, () => 0);
    }
  }

  /// Every bill in the range, including cancelled ones.
  final List<Order> allOrders;

  /// Bills that count: everything except cancelled bills.
  final List<Order> orders;

  /// Cancelled bills, oldest first.
  final List<Order> cancelled;
  final DateRangeChoice range;

  double get cancelledAmount => cancelled.fold(0, (s, o) => s + o.bill.total);

  double grossSales = 0;
  double discounts = 0;
  double cgst = 0;
  double sgst = 0;
  double roundOff = 0;
  double totalCollected = 0;
  int itemsSold = 0;
  int discountedBills = 0;

  final byMode = {for (final m in PaymentMode.values) m: 0.0};
  final billsByMode = {for (final m in PaymentMode.values) m: 0};

  double dineInSales = 0;
  double takeawaySales = 0;
  int dineInBills = 0;
  int takeawayBills = 0;

  /// Day (midnight) → total collected.
  final byDay = <DateTime, double>{};

  /// Hour of day (0-23) → total collected.
  final byHour = List<double>.filled(24, 0);

  final _items = <String, SalesLine>{};
  final _categories = <String, SalesLine>{};
  final _customers = <String, CustomerSales>{};

  int get bills => orders.length;
  double get netSales => grossSales - discounts;
  double get tax => cgst + sgst;
  double get averageBill => bills == 0 ? 0 : totalCollected / bills;

  /// Items by amount, highest first.
  List<SalesLine> get items =>
      _items.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));

  /// Categories by amount, highest first.
  List<SalesLine> get categories =>
      _categories.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));

  /// Customers by spend, highest first.
  List<CustomerSales> get topCustomers =>
      _customers.values.toList()..sort((a, b) => b.spent.compareTo(a.spent));

  /// Days in order, oldest first.
  List<MapEntry<DateTime, double>> get days =>
      byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

  /// The busiest day, or null if nothing was sold.
  MapEntry<DateTime, double>? get bestDay {
    final d = days.where((e) => e.value > 0).toList();
    if (d.isEmpty) return null;
    return d.reduce((a, b) => b.value > a.value ? b : a);
  }

  /// Bills that had a discount, newest first.
  List<Order> get discountedOrders => [
        for (final o in orders.reversed)
          if (o.bill.discount > 0) o
      ];
}
