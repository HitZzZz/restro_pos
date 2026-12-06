import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../export/receipt_pdf.dart';
import '../export/save_file.dart';
import '../models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/veg_mark.dart';

/// The page a customer opens from the bill link sent to them. Needs no
/// sign-in; shows one bill and lets them download or print it.
class PublicBillApp extends StatelessWidget {
  const PublicBillApp({super.key, required this.load});

  /// Fetches the bill; null if the link is wrong.
  final Future<BillCopy?> Function() load;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Your bill',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: PublicBillScreen(load: load),
    );
  }
}

class PublicBillScreen extends StatefulWidget {
  const PublicBillScreen({super.key, required this.load});

  final Future<BillCopy?> Function() load;

  @override
  State<PublicBillScreen> createState() => _PublicBillScreenState();
}

class _PublicBillScreenState extends State<PublicBillScreen> {
  late Future<BillCopy?> _bill = widget.load();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<BillCopy?>(
        future: _bill,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _Message(
              icon: Icons.cloud_off,
              text:
                  'Could not load this bill. Check your internet and try again.',
              action: FilledButton(
                onPressed: () => setState(() => _bill = widget.load()),
                child: const Text('Try again'),
              ),
            );
          }
          final bill = snap.data;
          if (bill == null) {
            return const _Message(
              icon: Icons.receipt_long_outlined,
              text: 'This bill link is not valid.',
            );
          }
          return _BillView(bill: bill);
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 48, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      );
}

class _BillView extends StatelessWidget {
  const _BillView({required this.bill});

  final BillCopy bill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = bill.restaurant;
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    Widget row(String l, String v, {bool bold = false, Color? color}) {
      final style =
          (bold ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium)
              ?.copyWith(
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
                  color: color);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(l, style: style)),
          Text(v, style: style),
        ]),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(r.name,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        if (r.address.isNotEmpty)
                          Text(r.address,
                              textAlign: TextAlign.center, style: muted),
                        Text(
                          [
                            if (r.phone.isNotEmpty) 'Ph: ${r.phone}',
                            if (r.gstin.isNotEmpty) 'GSTIN: ${r.gstin}',
                            if (r.fssai.isNotEmpty) 'FSSAI: ${r.fssai}',
                          ].join('  ·  '),
                          textAlign: TextAlign.center,
                          style: muted,
                        ),
                        const SizedBox(height: 16),
                        if (bill.cancelled)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('This bill has been cancelled.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: scheme.onErrorContainer,
                                    fontWeight: FontWeight.w600)),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                  'Bill #${bill.number ?? '-'} · ${bill.label}',
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            ),
                            Text('${shortDate(bill.time)}, ${hhmm(bill.time)}',
                                style: muted),
                          ],
                        ),
                        if (bill.customerName != null &&
                            bill.customerName!.isNotEmpty)
                          Text('Customer: ${bill.customerName}', style: muted),
                        const Divider(height: 24),
                        for (final l in bill.lines)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: VegMark(isVeg: l.isVeg, size: 11),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(l.name),
                                      Text('${l.qty} × ${rupees(l.price)}',
                                          style: muted),
                                    ],
                                  ),
                                ),
                                Text(rupees(l.amount)),
                              ],
                            ),
                          ),
                        const Divider(height: 24),
                        row('Subtotal', rupees(bill.bill.subtotal)),
                        if (bill.bill.discount > 0)
                          row('Discount${bill.discountLabel.isEmpty ? '' : ' (${bill.discountLabel})'}',
                              '− ${rupees(bill.bill.discount)}',
                              color: scheme.error),
                        row('CGST 2.5%', rupees(bill.bill.cgst)),
                        row('SGST 2.5%', rupees(bill.bill.sgst)),
                        if (bill.bill.roundOff != 0)
                          row('Round off', rupees(bill.bill.roundOff)),
                        const Divider(height: 20),
                        row('Total', rupees(bill.bill.total), bold: true),
                        if (bill.paymentMode != null)
                          Text('Paid by ${bill.paymentMode!.label}',
                              textAlign: TextAlign.right, style: muted),
                        if (r.footer.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(r.footer,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontStyle: FontStyle.italic)),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async => saveFile(
                            await buildReceiptPdf(bill),
                            fileName: 'bill-${bill.number}.pdf',
                            mimeType: pdfMime),
                        icon: const Icon(Icons.download),
                        label: const Text('Download PDF'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final bytes = await buildReceiptPdf(bill);
                          await Printing.layoutPdf(
                              name: 'Bill-${bill.number}',
                              onLayout: (_) async => bytes);
                        },
                        icon: const Icon(Icons.print_outlined),
                        label: const Text('Print'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Bill by RestroPOS',
                    textAlign: TextAlign.center, style: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
