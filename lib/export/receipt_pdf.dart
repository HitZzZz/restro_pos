import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import '../utils/format.dart';

/// The built-in PDF fonts have no ₹ sign.
String _rs(double v) => rupees(v).replaceFirst('₹', 'Rs.');

/// 80 mm thermal roll; also prints fine on A4 printers.
final _roll = PdfPageFormat.roll80.copyWith(
  marginLeft: 4 * PdfPageFormat.mm,
  marginRight: 4 * PdfPageFormat.mm,
  marginTop: 4 * PdfPageFormat.mm,
  marginBottom: 6 * PdfPageFormat.mm,
);

pw.Widget _dashes() => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Text('-' * 48,
          maxLines: 1, style: const pw.TextStyle(fontSize: 7)),
    );

pw.Widget _row(String left, String right,
    {bool bold = false, double size = 8}) {
  final style = pw.TextStyle(
      fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null);
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Text(left, style: style)),
      pw.Text(right, style: style),
    ]),
  );
}

/// A customer receipt. For an unsettled bill it prints as a pre-bill
/// ("not paid").
Future<Uint8List> buildReceiptPdf(BillCopy b) {
  final r = b.restaurant;
  final doc = pw.Document(title: 'Bill ${b.number ?? ''}');
  const small = pw.TextStyle(fontSize: 7.5);
  doc.addPage(pw.Page(
    pageFormat: _roll,
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text(r.name.isEmpty ? 'Restaurant' : r.name,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        if (r.address.isNotEmpty)
          pw.Text(r.address, textAlign: pw.TextAlign.center, style: small),
        if (r.phone.isNotEmpty)
          pw.Text('Ph: ${r.phone}',
              textAlign: pw.TextAlign.center, style: small),
        if (r.gstin.isNotEmpty)
          pw.Text('GSTIN: ${r.gstin}',
              textAlign: pw.TextAlign.center, style: small),
        if (r.fssai.isNotEmpty)
          pw.Text('FSSAI: ${r.fssai}',
              textAlign: pw.TextAlign.center, style: small),
        _dashes(),
        pw.Text(
          b.cancelled
              ? 'CANCELLED BILL'
              : b.isSettled
                  ? 'TAX INVOICE'
                  : 'BILL (NOT PAID)',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 3),
        _row(b.isSettled ? 'Bill No: ${b.number}' : b.label,
            '${shortDate(b.time)} ${hhmm(b.time)}'),
        if (b.isSettled) _row(b.label, b.paymentMode?.label ?? ''),
        if (b.customerName != null && b.customerName!.isNotEmpty)
          _row('Customer: ${b.customerName}', ''),
        _dashes(),
        pw.Row(children: [
          pw.Expanded(
              child: pw.Text('Item',
                  style: pw.TextStyle(
                      fontSize: 8, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(
              width: 22,
              child: pw.Text('Qty',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                      fontSize: 8, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(
              width: 52,
              child: pw.Text('Amount',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                      fontSize: 8, fontWeight: pw.FontWeight.bold))),
        ]),
        pw.SizedBox(height: 2),
        for (final l in b.lines)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(l.name, style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('@ ${_rs(l.price)}',
                          style: const pw.TextStyle(
                              fontSize: 6.5, color: PdfColors.grey700)),
                    ],
                  ),
                ),
                pw.SizedBox(
                    width: 22,
                    child: pw.Text('${l.qty}',
                        textAlign: pw.TextAlign.right,
                        style: const pw.TextStyle(fontSize: 8))),
                pw.SizedBox(
                    width: 52,
                    child: pw.Text(_rs(l.amount),
                        textAlign: pw.TextAlign.right,
                        style: const pw.TextStyle(fontSize: 8))),
              ],
            ),
          ),
        _dashes(),
        _row('Subtotal (${b.itemCount} items)', _rs(b.bill.subtotal)),
        if (b.bill.discount > 0)
          _row(
              'Discount${b.discountLabel.isEmpty ? '' : ' (${b.discountLabel.replaceFirst('₹', 'Rs.')})'}',
              '- ${_rs(b.bill.discount)}'),
        _row('CGST 2.5%', _rs(b.bill.cgst)),
        _row('SGST 2.5%', _rs(b.bill.sgst)),
        if (b.bill.roundOff != 0) _row('Round off', _rs(b.bill.roundOff)),
        _dashes(),
        _row('TOTAL', _rs(b.bill.total), bold: true, size: 11),
        _dashes(),
        if (r.footer.isNotEmpty)
          pw.Text(r.footer,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  ));
  return doc.save();
}

/// A kitchen order ticket: table, KOT number, time and the items to cook.
Future<Uint8List> buildKotPdf({
  required String label,
  required int kotNumber,
  required List<(String name, int qty)> items,
  DateTime? time,
}) {
  final t = time ?? DateTime.now();
  final doc = pw.Document(title: 'KOT $kotNumber');
  doc.addPage(pw.Page(
    pageFormat: _roll,
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text('KOT #$kotNumber',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.Text(label,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.Text('${shortDate(t)} ${hhmm(t)}',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8)),
        _dashes(),
        for (final (name, qty) in items)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                    width: 26,
                    child: pw.Text('$qty x',
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold))),
                pw.Expanded(
                    child: pw.Text(name,
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold))),
              ],
            ),
          ),
        _dashes(),
        pw.Text('${items.fold<int>(0, (s, i) => s + i.$2)} items',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  ));
  return doc.save();
}
