import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../utils/format.dart';

/// Customer fields at the top of a bill: type a mobile number or name to
/// find an existing customer, or fill both to add a new one.
class BillCustomerSection extends StatefulWidget {
  const BillCustomerSection({super.key, required this.ticketId});

  final String ticketId;

  @override
  State<BillCustomerSection> createState() => BillCustomerSectionState();
}

class BillCustomerSectionState extends State<BillCustomerSection> {
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _phoneFocus = FocusNode();
  final _nameFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _phone.addListener(_redraw);
    _name.addListener(_redraw);
  }

  void _redraw() => setState(() {});

  @override
  void didUpdateWidget(BillCustomerSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ticketId != widget.ticketId) _clearDraft();
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    _phoneFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _clearDraft() {
    _phone.clear();
    _name.clear();
  }

  bool get _hasDraft =>
      _phone.text.trim().isNotEmpty || _name.text.trim().isNotEmpty;

  void _attach(Customer c) {
    PosScope.of(context).setTicketCustomer(widget.ticketId, c);
    _clearDraft();
    FocusScope.of(context).unfocus();
  }

  /// Saves whatever was typed: attaches the customer with that mobile number
  /// if there is one, otherwise creates a new customer. Called before KOT and
  /// settle so a typed-in customer is never lost.
  Customer? commitDraft() {
    final store = PosScope.of(context);
    if (store.customerOf(widget.ticketId).$1 != null || !_hasDraft) {
      return null;
    }
    final phone = _phone.text.trim();
    final name = _name.text.trim();
    final existing = store.customerWithPhone(phone);
    final customer = existing ??
        store.addCustomer(
            name: name.isEmpty ? 'Guest $phone' : name, phone: phone);
    _attach(customer);
    return customer;
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final customer = store.customerById(store.customerOf(widget.ticketId).$1);
    final (attachedId, attachedName) = store.customerOf(widget.ticketId);

    if (attachedId != null) {
      final c = customer;
      final details = [
        if (c != null && c.phone.isNotEmpty) c.phone,
        if (c != null) visitsLabel(c.visits),
        if (c != null && c.totalSpent > 0) '${rupees(c.totalSpent)} spent',
      ].join(' · ');
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withOpacity(0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              child: Text((c?.name ?? attachedName ?? '?')
                  .characters
                  .first
                  .toUpperCase()),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c?.name ?? attachedName ?? '',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  if (details.isNotEmpty)
                    Text(details, style: theme.textTheme.bodySmall),
                  if (c != null && c.notes.isNotEmpty)
                    Text(c.notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.tertiary)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove customer',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => store.setTicketCustomer(widget.ticketId, null),
            ),
          ],
        ),
      );
    }

    final exactMatch = store.customerWithPhone(_phone.text);
    final phoneField = _CustomerSearchField(
      controller: _phone,
      focusNode: _phoneFocus,
      hint: 'Mobile number',
      icon: Icons.phone_outlined,
      keyboardType: TextInputType.phone,
      onSelected: _attach,
      onSubmitted: commitDraft,
    );
    final nameField = _CustomerSearchField(
      controller: _name,
      focusNode: _nameFocus,
      hint: 'Customer name',
      icon: Icons.person_outline,
      onSelected: _attach,
      onSubmitted: commitDraft,
    );
    final saveButton = IconButton.filledTonal(
      tooltip: exactMatch != null ? 'Use ${exactMatch.name}' : 'Save customer',
      onPressed: _hasDraft ? commitDraft : null,
      icon: Icon(exactMatch != null
          ? Icons.how_to_reg_outlined
          : Icons.person_add_alt_1_outlined),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          // On narrow screens put the two fields on separate lines so the
          // hints aren't cut off.
          if (constraints.maxWidth < 440) {
            return Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      phoneField,
                      const SizedBox(height: 8),
                      nameField,
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                saveButton,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: phoneField),
              const SizedBox(width: 8),
              Expanded(child: nameField),
              const SizedBox(width: 4),
              saveButton,
            ],
          );
        }),
        if (exactMatch != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text('Existing customer: ${exactMatch.name}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.primary)),
          ),
      ],
    );
  }
}

/// A text field that suggests matching customers (by name or phone) below it.
class _CustomerSearchField extends StatelessWidget {
  const _CustomerSearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.icon,
    required this.onSelected,
    required this.onSubmitted,
    this.keyboardType,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final ValueChanged<Customer> onSelected;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      return RawAutocomplete<Customer>(
        textEditingController: controller,
        focusNode: focusNode,
        displayStringForOption: (c) => c.name,
        optionsBuilder: (value) {
          final q = value.text.trim();
          if (q.length < 2) return const Iterable<Customer>.empty();
          return store.customers.where((c) => c.matches(q)).take(6);
        },
        onSelected: onSelected,
        fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
            TextField(
          controller: controller,
          focusNode: focusNode,
          keyboardType: keyboardType,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 18),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          onSubmitted: (_) => onSubmitted(),
        ),
        optionsViewBuilder: (context, select, options) {
          final theme = Theme.of(context);
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      constraints.maxWidth < 260 ? 260 : constraints.maxWidth,
                  maxHeight: 260,
                ),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  shrinkWrap: true,
                  children: [
                    for (final c in options)
                      ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text(c.name.isEmpty
                              ? '?'
                              : c.name.characters.first.toUpperCase()),
                        ),
                        title: Text(c.name),
                        subtitle: Text(
                          [
                            if (c.phone.isNotEmpty) c.phone,
                            visitsLabel(c.visits),
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                        onTap: () => select(c),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    });
  }
}
