import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../utils/format.dart';
import '../widgets/customer_dialogs.dart';

enum _SortBy { name, spend, recent }

/// Customer records: search, add, and open one for details and bill history.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _query = '';
  _SortBy _sort = _SortBy.name;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final list = store.customers.where((c) => c.matches(_query)).toList();
    switch (_sort) {
      case _SortBy.name:
        break; // the store keeps them sorted by name
      case _SortBy.spend:
        list.sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
      case _SortBy.recent:
        final never = DateTime.fromMillisecondsSinceEpoch(0);
        list.sort(
            (a, b) => (b.lastVisit ?? never).compareTo(a.lastVisit ?? never));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Customers (${store.customers.length})'),
        actions: [
          PopupMenuButton<_SortBy>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _SortBy.name, child: Text('Name')),
              PopupMenuItem(value: _SortBy.spend, child: Text('Top spenders')),
              PopupMenuItem(value: _SortBy.recent, child: Text('Recent visit')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCustomerForm(context, initialQuery: _query),
        icon: const Icon(Icons.person_add),
        label: const Text('Add customer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or phone',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                        store.customers.isEmpty
                            ? 'No customers yet.\nAdd one here, or from an order.'
                            : 'No match for "$_query"',
                        textAlign: TextAlign.center))
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final c = list[i];
                      return ListTile(
                        leading: CircleAvatar(
                            child: Text(c.name.isEmpty
                                ? '?'
                                : c.name[0].toUpperCase())),
                        title: Text(c.name),
                        subtitle: Text([
                          if (c.phone.isNotEmpty) c.phone,
                          if (c.lastVisit != null)
                            'last visit ${shortDate(c.lastVisit!)}',
                        ].join(' · ')),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(rupees(c.totalSpent)),
                            Text(visitsLabel(c.visits),
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                CustomerDetailScreen(customerId: c.id),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// One customer's details, stats and bill history.
class CustomerDetailScreen extends StatelessWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  Future<void> _delete(BuildContext context, Customer c) async {
    final store = PosScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${c.name}?'),
        content: const Text(
            'The customer record is removed. Their past bills are kept.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      Navigator.pop(context);
      store.deleteCustomer(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final c = store.customerById(customerId);
    if (c == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Customer not found')));
    }
    final theme = Theme.of(context);
    final avg = c.visits == 0 ? 0.0 : c.totalSpent / c.visits;

    return Scaffold(
      appBar: AppBar(
        title: Text(c.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showCustomerForm(context, customer: c),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, c),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                if (c.phone.isNotEmpty)
                  ListTile(
                      leading: const Icon(Icons.phone), title: Text(c.phone)),
                if (c.email.isNotEmpty)
                  ListTile(
                      leading: const Icon(Icons.email), title: Text(c.email)),
                if (c.notes.isNotEmpty)
                  ListTile(
                      leading: const Icon(Icons.notes), title: Text(c.notes)),
                if (c.phone.isEmpty && c.email.isEmpty && c.notes.isEmpty)
                  const ListTile(title: Text('No contact details')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Stat('Visits', '${c.visits}'),
              _Stat('Total spent', rupees(c.totalSpent)),
              _Stat('Avg bill', rupees(avg)),
              _Stat('Last visit',
                  c.lastVisit == null ? '—' : shortDate(c.lastVisit!)),
            ],
          ),
          const SizedBox(height: 24),
          Text('Bills', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          FutureBuilder<List<Order>>(
            // Re-fetch when the visit count changes (a new bill was settled).
            key: ValueKey(c.visits),
            future: store.ordersForCustomer(c.id),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text('Could not load bills: ${snap.error}');
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final orders = snap.data!;
              if (orders.isEmpty) return const Text('No bills yet');
              return Card(
                child: Column(
                  children: [
                    for (final o in orders)
                      ListTile(
                        dense: true,
                        title: Text('Bill #${o.number} · ${o.label}'),
                        subtitle: Text(
                            '${shortDate(o.time)} ${hhmm(o.time)} · ${o.paymentMode.label} · '
                            '${o.lines.map((l) => '${l.item.name} ×${l.qty}').join(', ')}'),
                        trailing: Text(rupees(o.bill.total)),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodySmall),
              Text(value, style: theme.textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}
