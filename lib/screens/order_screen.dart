import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/bill_actions.dart';
import '../widgets/cart_panel.dart';
import '../widgets/veg_mark.dart';

/// Billing screen for one ticket (a table or the takeaway counter).
///
/// Wide screens: categories | items | bill, like a counter POS.
/// Medium: category chips over the items, bill on the right.
/// Phones: items full-width, bill opens as a sheet from the bottom bar.
class OrderScreen extends StatefulWidget {
  const OrderScreen({
    super.key,
    required this.ticketId,
    required this.title,
    this.popOnSettle = false,
  });

  final String ticketId;
  final String title;
  final bool popOnSettle;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  static const _all = 'All items';
  String _category = _all;
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _onSettled(Order order) {
    // The navigator outlives this screen, which may close below.
    final navigator = Navigator.of(context);
    if (widget.popOnSettle) navigator.pop();
    final store = PosScope.of(context);
    if (store.profile.sendBills) {
      // Offer to send, print or save the bill straight away.
      showBillActions(navigator.context, order, justSettled: true);
      return;
    }
    final copy = store.billCopyOf(order);
    ScaffoldMessenger.of(navigator.context).showSnackBar(SnackBar(
      content:
          Text('Bill #${order.number} settled · ${rupees(order.bill.total)}'),
      action:
          SnackBarAction(label: 'PRINT', onPressed: () => printReceipt(copy)),
    ));
  }

  CartPanel _cartPanel({ValueChanged<Order>? onSettled}) => CartPanel(
        ticketId: widget.ticketId,
        label: widget.title,
        onSettled: onSettled ?? _onSettled,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final w = constraints.maxWidth;
        if (w >= 1100) {
          return Row(
            children: [
              SizedBox(
                  width: 200,
                  child: _CategorySidebar(
                    selected: _category,
                    all: _all,
                    onSelect: (c) => setState(() => _category = c),
                  )),
              const VerticalDivider(width: 1),
              Expanded(child: _buildMenu(context, chips: false)),
              const VerticalDivider(width: 1),
              SizedBox(width: 420, child: _cartPanel()),
            ],
          );
        }
        if (w >= 900) {
          return Row(
            children: [
              Expanded(child: _buildMenu(context, chips: true)),
              const VerticalDivider(width: 1),
              SizedBox(width: 400, child: _cartPanel()),
            ],
          );
        }
        return Column(children: [
          Expanded(child: _buildMenu(context, chips: true)),
          _buildCartBar(context),
        ]);
      }),
    );
  }

  Widget _buildMenu(BuildContext context, {required bool chips}) {
    final store = PosScope.of(context);
    final q = _query.trim().toLowerCase();
    // A search looks across all categories.
    final items = store.menu
        .where((m) =>
            (q.isNotEmpty || _category == _all || m.category == _category) &&
            m.name.toLowerCase().contains(q))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search items',
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                      }),
                    ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (chips)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              children: [
                for (final c in [_all, ...store.categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: c == _category,
                      labelStyle: TextStyle(
                        color: c == _category
                            ? Theme.of(context).colorScheme.onPrimary
                            : null,
                      ),
                      onSelected: (_) => setState(() => _category = c),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(q.isEmpty
                      ? 'No items in this category'
                      : 'No items match "$_query"'))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisExtent: 96,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) => _MenuItemCard(
                    item: items[i],
                    qty: store.qtyOf(widget.ticketId, items[i].id),
                    onTap: () => store.addItem(widget.ticketId, items[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildCartBar(BuildContext context) {
    final store = PosScope.of(context);
    final lines = store.linesFor(widget.ticketId);
    final count = lines.fold<int>(0, (s, l) => s + l.qty);
    final total = store.billFor(widget.ticketId).total;
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.primary,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => _openCartSheet(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    count == 0
                        ? 'Bill · add customer or items'
                        : '$count item${count == 1 ? '' : 's'} · ${rupees(total)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onPrimary,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                Text('View bill',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: theme.colorScheme.onPrimary)),
                Icon(Icons.keyboard_arrow_up,
                    color: theme.colorScheme.onPrimary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openCartSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.85,
        child: SafeArea(
          top: false,
          // Keep the payment buttons above the on-screen keyboard.
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
            child: _cartPanel(onSettled: (order) {
              Navigator.of(sheetContext).pop();
              _onSettled(order);
            }),
          ),
        ),
      ),
    );
  }
}

/// Vertical category list, as on counter POS screens.
class _CategorySidebar extends StatelessWidget {
  const _CategorySidebar(
      {required this.selected, required this.all, required this.onSelect});

  final String selected;
  final String all;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = [
      (all, store.menu.length),
      for (final c in store.categories) (c, store.itemsIn(c).length),
    ];
    return Material(
      color: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerLow
          : Colors.white,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text('CATEGORIES',
                style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant, letterSpacing: 0.8)),
          ),
          for (final (name, count) in entries)
            _SidebarTile(
              name: name,
              count: count,
              selected: name == selected,
              onTap: () => onSelect(name),
            ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.name,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? scheme.onPrimaryContainer : null,
                      )),
                ),
                Text('$count',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItemCard extends StatelessWidget {
  const _MenuItemCard(
      {required this.item, required this.qty, required this.onTap});

  final MenuItem item;
  final int qty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = qty > 0;
    final stripe = item.isVeg ? Colors.green.shade600 : Colors.red.shade600;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: stripe),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600, height: 1.2)),
                        ),
                        if (selected)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$qty',
                                style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onPrimary,
                                    fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        VegMark(isVeg: item.isVeg, size: 12),
                        const SizedBox(width: 6),
                        Text(rupees(item.price),
                            style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
