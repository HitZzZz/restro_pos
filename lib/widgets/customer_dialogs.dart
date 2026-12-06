import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../utils/format.dart';

/// Add or edit a customer. Returns the saved customer, or null if cancelled.
Future<Customer?> showCustomerForm(BuildContext context,
    {Customer? customer, String initialQuery = ''}) {
  return showDialog<Customer>(
    context: context,
    builder: (_) =>
        _CustomerFormDialog(customer: customer, initialQuery: initialQuery),
  );
}

class _CustomerFormDialog extends StatefulWidget {
  const _CustomerFormDialog({this.customer, this.initialQuery = ''});

  final Customer? customer;
  final String initialQuery;

  @override
  State<_CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    // A search for digits most likely was a phone number.
    final q = widget.initialQuery.trim();
    final looksLikePhone = RegExp(r'^[\d +\-]+$').hasMatch(q);
    _name = TextEditingController(text: c?.name ?? (looksLikePhone ? '' : q));
    _phone = TextEditingController(text: c?.phone ?? (looksLikePhone ? q : ''));
    _email = TextEditingController(text: c?.email ?? '');
    _notes = TextEditingController(text: c?.notes ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = PosScope.of(context);
    final existing = widget.customer;
    final Customer saved;
    if (existing == null) {
      saved = store.addCustomer(
        name: _name.text,
        phone: _phone.text,
        email: _email.text,
        notes: _notes.text,
      );
    } else {
      saved = existing.copyWith(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        notes: _notes.text.trim(),
      );
      store.updateCustomer(saved);
    }
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    return AlertDialog(
      title: Text(widget.customer == null ? 'New customer' : 'Edit customer'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: _name.text.isEmpty,
                  decoration: const InputDecoration(
                      labelText: 'Name *', prefixIcon: Icon(Icons.person)),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(
                      labelText: 'Phone', prefixIcon: Icon(Icons.phone)),
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    final other = store.customerWithPhone(v ?? '',
                        exceptId: widget.customer?.id);
                    return other == null
                        ? null
                        : 'Already used by ${other.name}';
                  },
                ),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(
                      labelText: 'Email', prefixIcon: Icon(Icons.email)),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      (v != null && v.isNotEmpty && !v.contains('@'))
                          ? 'Enter a valid email'
                          : null,
                ),
                TextFormField(
                  controller: _notes,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    hintText: 'e.g. less spicy, birthday 12 Mar',
                    prefixIcon: Icon(Icons.notes),
                  ),
                  maxLines: 3,
                  minLines: 1,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// Search existing customers by name or phone, or add a new one.
/// Returns the chosen customer, or null if cancelled.
Future<Customer?> showCustomerPicker(BuildContext context) {
  return showDialog<Customer>(
    context: context,
    builder: (_) => const _CustomerPickerDialog(),
  );
}

class _CustomerPickerDialog extends StatefulWidget {
  const _CustomerPickerDialog();

  @override
  State<_CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends State<_CustomerPickerDialog> {
  String _query = '';

  Future<void> _addNew() async {
    final created = await showCustomerForm(context, initialQuery: _query);
    if (created != null && mounted) Navigator.pop(context, created);
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final matches =
        store.customers.where((c) => c.matches(_query)).take(50).toList();
    return AlertDialog(
      title: const Text('Customer'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or phone',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(store.customers.isEmpty
                          ? 'No customers yet'
                          : 'No match for "$_query"'),
                    )
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final c = matches[i];
                        return ListTile(
                          leading: CircleAvatar(
                              child: Text(c.name.isEmpty
                                  ? '?'
                                  : c.name[0].toUpperCase())),
                          title: Text(c.name),
                          subtitle: Text([
                            if (c.phone.isNotEmpty) c.phone,
                            visitsLabel(c.visits),
                            rupees(c.totalSpent),
                          ].join(' · ')),
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: _addNew,
          icon: const Icon(Icons.person_add),
          label: const Text('New customer'),
        ),
      ],
    );
  }
}
