import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import '../state/sales_report.dart';
import '../utils/format.dart';

/// e.g. `sales-report_2026-11-07_to_2026-12-06.xlsx`.
String reportFileName(DateRangeChoice range, String extension) {
  String d(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  final dates = range.days == 1
      ? d(range.start)
      : '${d(range.start)}_to_${d(range.lastDay)}';
  return 'sales-report_$dates.$extension';
}

/// Totals for one day of bills.
class _DayTotals {
  int bills = 0;
  double gross = 0, discount = 0, tax = 0, total = 0;
  double get net => gross - discount;
}

Map<DateTime, _DayTotals> _byDay(SalesReport r) {
  final days = {for (final e in r.days) e.key: _DayTotals()};
  for (final o in r.orders) {
    final d = days.putIfAbsent(o.day, _DayTotals.new);
    d
      ..bills += 1
      ..gross += o.bill.subtotal
      ..discount += o.bill.discount
      ..tax += o.bill.tax
      ..total += o.bill.total;
  }
  return days;
}

double _r2(double v) => (v * 100).roundToDouble() / 100;

// ---------------------------------------------------------------------------
// Excel

/// An .xlsx workbook with sheets: Summary, Daily sales, Items, Categories,
/// Payment modes and Bills.
List<int> buildReportExcel(SalesReport r, {required String restaurant}) {
  final book = Excel.createExcel();
  final defaultSheet = book.getDefaultSheet() ?? 'Sheet1';

  final bold = CellStyle(bold: true);
  final header = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#D32F2F'),
  );
  final title = CellStyle(bold: true, fontSize: 14);

  CellValue t(String s) => TextCellValue(s);
  CellValue n(num v) =>
      v is int ? IntCellValue(v) : DoubleCellValue(_r2(v.toDouble()));

  Sheet sheet(String name, List<String> headers, List<double> widths) {
    final s = book[name];
    s.appendRow([for (final h in headers) t(h)]);
    for (var c = 0; c < headers.length; c++) {
      s
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
          .cellStyle = header;
      s.setColumnWidth(c, widths[c]);
    }
    return s;
  }

  // Summary
  final period = dateSpan(r.range.start, r.range.lastDay);
  final summary = book['Summary'];
  summary.appendRow([t('$restaurant - Sales report')]);
  summary.appendRow([t('Period'), t('$period (${r.range.days} days)')]);
  summary.appendRow([
    t('Generated'),
    t('${shortDate(DateTime.now())} ${hhmm(DateTime.now())}')
  ]);
  summary.appendRow([]);
  final rows = <(String, num)>[
    ('Bills', r.bills),
    ('Items sold', r.itemsSold),
    ('Gross sales', r.grossSales),
    ('Discounts', r.discounts),
    ('Net sales (taxable)', r.netSales),
    ('CGST 2.5%', r.cgst),
    ('SGST 2.5%', r.sgst),
    ('Round off', r.roundOff),
    ('Total collected', r.totalCollected),
    ('Average bill value', r.averageBill),
    ('Bills with discount', r.discountedBills),
    ('Cancelled bills (not counted)', r.cancelled.length),
    ('Cancelled amount', r.cancelledAmount),
    ('Dine-in sales', r.dineInSales),
    ('Takeaway sales', r.takeawaySales),
  ];
  for (final (label, value) in rows) {
    summary.appendRow([t(label), n(value)]);
  }
  summary.cell(CellIndex.indexByString('A1')).cellStyle = title;
  for (var i = 0; i < rows.length; i++) {
    summary
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 4 + i))
        .cellStyle = bold;
  }
  summary.setColumnWidth(0, 24);
  summary.setColumnWidth(1, 30);

  // Daily sales
  final daily = sheet(
      'Daily sales',
      ['Date', 'Day', 'Bills', 'Gross', 'Discount', 'Net', 'GST', 'Total'],
      [14, 8, 8, 14, 12, 14, 12, 14]);
  final days = _byDay(r).entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  for (final e in days) {
    final d = e.value;
    daily.appendRow([
      t(shortDate(e.key)),
      t(longDate(e.key).split(',').first),
      n(d.bills),
      n(d.gross),
      n(d.discount),
      n(d.net),
      n(d.tax),
      n(d.total),
    ]);
  }

  // Items
  final items = sheet(
      'Items',
      ['Item', 'Category', 'Veg', 'Qty', 'Amount', 'Share %'],
      [28, 18, 8, 8, 14, 10]);
  for (final it in r.items) {
    items.appendRow([
      t(it.name),
      t(it.category),
      t(it.isVeg ? 'Veg' : 'Non-veg'),
      n(it.qty),
      n(it.amount),
      n(r.netSales == 0 ? 0.0 : it.amount * 100 / r.netSales),
    ]);
  }

  // Categories
  final cats = sheet(
      'Categories', ['Category', 'Qty', 'Amount', 'Share %'], [22, 8, 14, 10]);
  for (final c in r.categories) {
    cats.appendRow([
      t(c.name),
      n(c.qty),
      n(c.amount),
      n(r.netSales == 0 ? 0.0 : c.amount * 100 / r.netSales),
    ]);
  }

  // Payment modes
  final modes = sheet(
      'Payment modes', ['Mode', 'Bills', 'Amount', 'Share %'], [14, 8, 14, 10]);
  for (final m in PaymentMode.values) {
    modes.appendRow([
      t(m.label),
      n(r.billsByMode[m]!),
      n(r.byMode[m]!),
      n(r.totalCollected == 0 ? 0.0 : r.byMode[m]! * 100 / r.totalCollected),
    ]);
  }

  // Bills
  final bills = sheet('Bills', [
    'Date',
    'Time',
    'Bill no.',
    'Table / type',
    'Customer',
    'Payment',
    'Items',
    'Subtotal',
    'Discount',
    'Discount note',
    'Taxable',
    'CGST',
    'SGST',
    'Round off',
    'Total',
    'Status',
  ], [
    13,
    7,
    8,
    14,
    18,
    9,
    7,
    11,
    10,
    22,
    11,
    9,
    9,
    9,
    11,
    26,
  ]);
  for (final o in r.allOrders) {
    final b = o.bill;
    bills.appendRow([
      t(shortDate(o.time)),
      t(hhmm(o.time)),
      n(o.number),
      t(o.label),
      t(o.customerName ?? ''),
      t(o.paymentMode.label),
      n(o.itemCount),
      n(b.subtotal),
      n(b.discount),
      t([
        if (o.discount != null) o.discount!.label,
        if (o.discount?.reason.isNotEmpty ?? false) o.discount!.reason,
      ].join(' - ')),
      n(b.taxable),
      n(b.cgst),
      n(b.sgst),
      n(b.roundOff),
      n(b.total),
      t(o.voided
          ? 'Cancelled${o.voidReason.isEmpty ? '' : ': ${o.voidReason}'}'
          : 'Paid'),
    ]);
  }

  book.setDefaultSheet('Summary');
  if (defaultSheet != 'Summary') book.delete(defaultSheet);
  return book.encode()!;
}

// ---------------------------------------------------------------------------
// PDF

/// The built-in PDF fonts have no ₹ sign, so amounts use "Rs.".
String _rs(double v) => rupees(v).replaceFirst('₹', 'Rs. ');

/// A printable A4 sales report.
Future<Uint8List> buildReportPdf(SalesReport r, {required String restaurant}) {
  final doc = pw.Document(title: 'Sales report', author: restaurant);
  const brand = PdfColor.fromInt(0xFFD32F2F);
  const grey = PdfColor.fromInt(0xFF666666);
  const light = PdfColor.fromInt(0xFFF5F5F5);
  final period = dateSpan(r.range.start, r.range.lastDay).replaceAll('–', '-');

  pw.Widget heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
        child: pw.Text(text,
            style: pw.TextStyle(
                fontSize: 12, fontWeight: pw.FontWeight.bold, color: brand)),
      );

  // Columns in [textColumns] are left-aligned; the rest (numbers) right.
  pw.Widget table(List<String> headers, List<List<String>> rows,
      {Map<int, pw.TableColumnWidth>? widths,
      Set<int> textColumns = const {0}}) {
    final align = {
      for (var i = 0; i < headers.length; i++)
        i: textColumns.contains(i)
            ? pw.Alignment.centerLeft
            : pw.Alignment.centerRight,
    };
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      columnWidths: widths,
      headerAlignments: align,
      cellAlignments: align,
      headerStyle: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: brand),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      cellHeight: 16,
      oddRowDecoration: const pw.BoxDecoration(color: light),
      border: null,
    );
  }

  pw.Widget kpi(String label, String value) => pw.Container(
        width: 122,
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: grey)),
            pw.SizedBox(height: 3),
            pw.Text(value,
                style:
                    pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          ],
        ),
      );

  final days = _byDay(r).entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: brand, width: 2))),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(restaurant,
                    style: pw.TextStyle(
                        fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.Text('Sales report  ·  $period (${r.range.days} days)',
                    style: const pw.TextStyle(fontSize: 10, color: grey)),
              ],
            ),
          ),
          pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: grey)),
        ],
      ),
    ),
    footer: (ctx) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text(
          'Generated ${shortDate(DateTime.now())} ${hhmm(DateTime.now())} by RestroPOS',
          style: const pw.TextStyle(fontSize: 7, color: grey)),
    ),
    build: (ctx) => [
      pw.SizedBox(height: 12),
      pw.Wrap(spacing: 8, runSpacing: 8, children: [
        kpi('Total collected', _rs(r.totalCollected)),
        kpi('Bills', '${r.bills}'),
        kpi('Average bill', _rs(r.averageBill)),
        kpi('Items sold', '${r.itemsSold}'),
        kpi('Net sales', _rs(r.netSales)),
        kpi('Discounts', _rs(r.discounts)),
        kpi('GST', _rs(r.tax)),
        kpi('Customers', '${r.topCustomers.length}'),
      ]),
      heading('Sales & tax summary'),
      table([
        '',
        'Amount'
      ], [
        ['Gross sales', _rs(r.grossSales)],
        ['Discounts (${r.discountedBills} bills)', '- ${_rs(r.discounts)}'],
        ['Net sales (taxable)', _rs(r.netSales)],
        ['CGST 2.5%', _rs(r.cgst)],
        ['SGST 2.5%', _rs(r.sgst)],
        ['Round off', _rs(r.roundOff)],
        ['Total collected', _rs(r.totalCollected)],
        if (r.cancelled.isNotEmpty)
          [
            'Cancelled bills (${r.cancelled.length}, not counted)',
            _rs(r.cancelledAmount),
          ],
      ]),
      heading('Payment modes and order types'),
      table([
        '',
        'Bills',
        'Amount',
        'Share'
      ], [
        for (final m in PaymentMode.values)
          [
            m.label,
            '${r.billsByMode[m]}',
            _rs(r.byMode[m]!),
            percent(r.byMode[m]!, r.totalCollected),
          ],
        [
          'Dine-in',
          '${r.dineInBills}',
          _rs(r.dineInSales),
          percent(r.dineInSales, r.totalCollected),
        ],
        [
          'Takeaway',
          '${r.takeawayBills}',
          _rs(r.takeawaySales),
          percent(r.takeawaySales, r.totalCollected),
        ],
      ]),
      if (r.range.days > 1) ...[
        heading('Daily sales'),
        table(
          ['Date', 'Bills', 'Gross', 'Discount', 'GST', 'Total'],
          [
            for (final e in days)
              [
                longDate(e.key),
                '${e.value.bills}',
                _rs(e.value.gross),
                _rs(e.value.discount),
                _rs(e.value.tax),
                _rs(e.value.total),
              ],
          ],
          widths: {0: const pw.FlexColumnWidth(2)},
        ),
      ],
      heading('Category-wise sales'),
      table([
        'Category',
        'Qty',
        'Amount',
        'Share'
      ], [
        for (final c in r.categories)
          [c.name, '${c.qty}', _rs(c.amount), percent(c.amount, r.netSales)],
      ], widths: {
        0: const pw.FlexColumnWidth(2)
      }),
      heading('Item-wise sales'),
      table([
        '#',
        'Item',
        'Category',
        'Qty',
        'Amount'
      ], [
        for (final (i, it) in r.items.indexed)
          ['${i + 1}', it.name, it.category, '${it.qty}', _rs(it.amount)],
      ], widths: {
        0: const pw.FixedColumnWidth(24),
        1: const pw.FlexColumnWidth(3),
        2: const pw.FlexColumnWidth(2),
      }, textColumns: const {
        0,
        1,
        2
      }),
      if (r.topCustomers.isNotEmpty) ...[
        heading('Top customers'),
        table([
          'Customer',
          'Bills',
          'Spent'
        ], [
          for (final c in r.topCustomers.take(10))
            [c.name, '${c.bills}', _rs(c.spent)],
        ], widths: {
          0: const pw.FlexColumnWidth(2)
        }),
      ],
      if (r.discountedOrders.isNotEmpty) ...[
        heading('Discounted bills'),
        table([
          'Bill',
          'Date',
          'Discount',
          'Note',
          'Amount'
        ], [
          for (final o in r.discountedOrders)
            [
              '#${o.number} ${o.label}',
              '${dayMonth(o.time)} ${hhmm(o.time)}',
              (o.discount?.label ?? '').replaceFirst('₹', 'Rs. '),
              o.discount?.reason ?? '',
              _rs(o.bill.discount),
            ],
        ], widths: {
          0: const pw.FlexColumnWidth(2),
          3: const pw.FlexColumnWidth(2),
        }, textColumns: const {
          0,
          1,
          2,
          3
        }),
      ],
    ],
  ));
  return doc.save();
}
