import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../export/receipt_pdf.dart';
import '../export/save_file.dart';
import '../models.dart';
import '../state/pos_store.dart';
import '../utils/format.dart';

/// Where the app is hosted; bill links point here.
const appBaseUrl = 'https://restro-pos-oihu.web.app';

/// The online bill page for a settled bill.
String billLink(String publicId) => '$appBaseUrl/b/$publicId';

/// The message sent to the customer with their bill.
String billMessage(BillCopy b, {String? link}) {
  final name = b.restaurant.name.isEmpty ? 'us' : b.restaurant.name;
  final who = (b.customerName ?? '').trim().isEmpty
      ? ''
      : ' ${b.customerName!.trim().split(' ').first}';
  return [
    'Hi$who, thank you for dining at $name!',
    'Bill #${b.number} · ${rupees(b.bill.total)}'
        '${b.paymentMode == null ? '' : ' (${b.paymentMode!.label})'}',
    if (link != null) 'View your bill: $link',
  ].join('\n');
}

/// A phone number in the international form WhatsApp wants (91XXXXXXXXXX),
/// or null if [phone] doesn't look like one.
String? whatsAppNumber(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (d.length == 10) return '91$d';
  if (d.length >= 11 && d.length <= 15) return d;
  return null;
}

Future<void> _open(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the app for that')));
  }
}

Future<void> printReceipt(BillCopy copy) async {
  final bytes = await buildReceiptPdf(copy);
  await Printing.layoutPdf(
    name: copy.isSettled ? 'Bill-${copy.number}' : 'Bill-${copy.label}',
    onLayout: (_) async => bytes,
  );
}

/// Asks for a reason and cancels a settled bill. Returns the cancelled
/// bill, or null if the user backed out.
Future<Order?> confirmVoid(BuildContext context, Order order) async {
  final store = PosScope.of(context);
  final reason = TextEditingController();
  const reasons = [
    'Wrong order',
    'Duplicate bill',
    'Customer left',
    'Payment issue',
  ];
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Cancel bill #${order.number}?'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${rupees(order.bill.total)} will be taken out of sales. '
                  'The bill stays on record, marked cancelled.'),
              const SizedBox(height: 16),
              TextField(
                controller: reason,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Reason'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in reasons)
                    ActionChip(
                      label: Text(r),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => reason.text = r),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep bill')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: reason.text.trim().isEmpty
                ? null
                : () => Navigator.pop(ctx, true),
            child: const Text('Cancel bill'),
          ),
        ],
      ),
    ),
  );
  final text = reason.text;
  reason.dispose();
  if (ok != true) return null;
  return store.voidOrder(order, text);
}

/// Send, print or cancel a settled bill. Shown right after settling
/// ([justSettled]) and from the Orders screen.
Future<void> showBillActions(BuildContext context, Order order,
    {bool justSettled = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _BillActionsSheet(order: order, justSettled: justSettled),
  );
}

class _BillActionsSheet extends StatefulWidget {
  const _BillActionsSheet({required this.order, required this.justSettled});

  final Order order;
  final bool justSettled;

  @override
  State<_BillActionsSheet> createState() => _BillActionsSheetState();
}

class _BillActionsSheetState extends State<_BillActionsSheet> {
  late Order _order = widget.order;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final copy = store.billCopyOf(_order);
    final customer = store.customerById(_order.customerId);
    final phone = customer?.phone ?? '';
    final email = customer?.email ?? '';
    final link = _order.publicId == null ? null : billLink(_order.publicId!);
    final message = billMessage(copy, link: link);
    final waNumber = whatsAppNumber(phone);
    final canSend = store.profile.sendBills;

    Widget action(IconData icon, String label, VoidCallback? onTap,
            {Color? color, String? hint}) =>
        SizedBox(
          width: 104,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Opacity(
              opacity: onTap == null ? 0.4 : 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor:
                          (color ?? scheme.primary).withOpacity(0.15),
                      foregroundColor: color ?? scheme.primary,
                      child: Icon(icon),
                    ),
                    const SizedBox(height: 6),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium),
                    if (hint != null)
                      Text(hint,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
          ),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  _order.voided ? Icons.cancel : Icons.check_circle,
                  color: _order.voided ? scheme.error : const Color(0xFF2E7D32),
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _order.voided
                            ? 'Bill #${_order.number} cancelled'
                            : widget.justSettled
                                ? 'Bill #${_order.number} settled'
                                : 'Bill #${_order.number}',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        [
                          _order.label,
                          _order.paymentMode.label,
                          if (_order.customerName != null) _order.customerName!,
                          if (_order.voided && _order.voidReason.isNotEmpty)
                            _order.voidReason,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Text(rupees(_order.bill.total),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      decoration:
                          _order.voided ? TextDecoration.lineThrough : null,
                    )),
              ],
            ),
            const SizedBox(height: 16),
            if (canSend) ...[
              Text('Send bill',
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              Wrap(
                alignment: WrapAlignment.spaceAround,
                children: [
                  action(
                    Icons.chat,
                    'WhatsApp',
                    () => _open(
                        context,
                        Uri.parse(waNumber == null
                            ? 'https://wa.me/?text=${Uri.encodeComponent(message)}'
                            : 'https://wa.me/$waNumber?text=${Uri.encodeComponent(message)}')),
                    color: const Color(0xFF25D366),
                    hint: waNumber == null ? 'pick contact' : phone,
                  ),
                  action(
                    Icons.sms_outlined,
                    'SMS',
                    () => _open(
                        context,
                        Uri.parse(
                            'sms:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}?body=${Uri.encodeComponent(message)}')),
                    hint: phone.isEmpty ? null : phone,
                  ),
                  action(
                    Icons.email_outlined,
                    'Email',
                    () => _open(
                        context,
                        Uri.parse('mailto:$email'
                            '?subject=${Uri.encodeComponent('Your bill from ${copy.restaurant.name}')}'
                            '&body=${Uri.encodeComponent(message)}')),
                    hint: email.isEmpty ? null : email,
                  ),
                  action(
                    Icons.link,
                    'Copy link',
                    link == null
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: link));
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Bill link copied')));
                          },
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Text('Print & save',
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            Wrap(
              alignment: WrapAlignment.spaceAround,
              children: [
                action(Icons.print_outlined, 'Print receipt',
                    () => printReceipt(copy)),
                action(Icons.picture_as_pdf_outlined, 'Bill PDF', () async {
                  await saveFile(await buildReceiptPdf(copy),
                      fileName: 'bill-${_order.number}.pdf', mimeType: pdfMime);
                }),
                if (!_order.voided && !widget.justSettled)
                  action(Icons.cancel_outlined, 'Cancel bill', () async {
                    final voided = await confirmVoid(context, _order);
                    if (voided != null) setState(() => _order = voided);
                  }, color: scheme.error),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
