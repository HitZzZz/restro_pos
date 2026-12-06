// Writes a sample report PDF and workbook from demo data, to check layout.
// Usage: dart run tool/export_sample.dart <output folder>
import 'dart:io';

import 'package:restro_pos/data/sample_data.dart';
import 'package:restro_pos/export/report_export.dart';
import 'package:restro_pos/state/sales_report.dart';

Future<void> main(List<String> args) async {
  final out = args.isEmpty ? '.' : args.first;
  final range = DateRangeChoice.lastDays(7);
  final report = SalesReport(
    samplePastOrders(days: 10)
        .where((o) => !o.time.isBefore(range.start))
        .toList(),
    range: range,
  );
  await File('$out/${reportFileName(range, 'pdf')}')
      .writeAsBytes(await buildReportPdf(report, restaurant: 'Demo Restaurant'));
  await File('$out/${reportFileName(range, 'xlsx')}')
      .writeAsBytes(buildReportExcel(report, restaurant: 'Demo Restaurant'));
  stdout.writeln('written to $out');
}
