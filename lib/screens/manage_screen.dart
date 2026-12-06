import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../utils/format.dart';
import '../widgets/veg_mark.dart';

/// Edit the menu (items and categories) and the floor (tables).
class ManageScreen extends StatelessWidget {
  const ManageScreen({super.key, this.initialTab = 0});

  /// 0 = menu items, 1 = categories, 2 = tables, 3 = restaurant details.
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Manage'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(icon: Icon(Icons.restaurant_menu), text: 'Menu items'),
            Tab(icon: Icon(Icons.category_outlined), text: 'Categories'),
            Tab(icon: Icon(Icons.table_restaurant), text: 'Tables'),
            Tab(icon: Icon(Icons.storefront_outlined), text: 'Bill details'),
          ]),
        ),
        body: const TabBarView(children: [
          _MenuTab(),
          _CategoriesTab(),
          _TablesTab(),
          _RestaurantTab(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------- Restaurant ----

/// Name, address, GSTIN, FSSAI and the closing line printed on bills.
class _RestaurantTab extends StatefulWidget {
  const _RestaurantTab();

  @override
  State<_RestaurantTab> createState() => _RestaurantTabState();
}

class _RestaurantTabState extends State<_RestaurantTab> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _gstin = TextEditingController();
  final _fssai = TextEditingController();
  final _footer = TextEditingController();
  RestaurantProfile? _loaded;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = PosScope.of(context).profile;
    // Fill the form once, and again only if nothing has been edited.
    if (_loaded == null || !_dirty) {
      _loaded = p;
      _name.text = p.name;
      _address.text = p.address;
      _phone.text = p.phone;
      _gstin.text = p.gstin;
      _fssai.text = p.fssai;
      _footer.text = p.footer;
    }
  }

  bool get _dirty {
    final p = _loaded;
    if (p == null) return false;
    return _name.text != p.name ||
        _address.text != p.address ||
        _phone.text != p.phone ||
        _gstin.text != p.gstin ||
        _fssai.text != p.fssai ||
        _footer.text != p.footer;
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _gstin, _fssai, _footer]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final p = RestaurantProfile(
      name: _name.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      gstin: _gstin.text.trim().toUpperCase(),
      fssai: _fssai.text.trim(),
      footer: _footer.text.trim(),
      sendBills: PosScope.of(context).profile.sendBills,
    );
    PosScope.of(context).updateProfile(p);
    setState(() => _loaded = p);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Saved. New bills will show these details.')));
  }

  /// Turns sending bills online on or off. Saved straight away, apart
  /// from any unsaved edits to the form.
  void _setSendBills(bool on) {
    final store = PosScope.of(context);
    store.updateProfile(store.profile.copyWith(sendBills: on));
    _loaded = _loaded?.copyWith(sendBills: on);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(on
            ? 'Bill sending turned on. New bills get an online link.'
            : 'Bill sending turned off. Bills can still be printed.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sendBills = PosScope.of(context).profile.sendBills;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Form(
          key: _form,
          onChanged: () => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: SwitchListTile(
                  value: sendBills,
                  onChanged: _setSendBills,
                  secondary: const Icon(Icons.send_outlined),
                  title: const Text('Send bills to customers'),
                  subtitle: Text(sendBills
                      ? 'After settling, share the bill on WhatsApp, SMS or '
                          'email with an online link.'
                      : 'Off: no online link is made and bills are only '
                          'printed or saved as PDF.'),
                ),
              ),
              const SizedBox(height: 20),
              Text('Printed on every bill and on the online bill page.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                decoration:
                    const InputDecoration(labelText: 'Restaurant name'),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Address'),
                minLines: 2,
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _gstin,
                decoration: const InputDecoration(
                    labelText: 'GSTIN', hintText: '22AAAAA0000A1Z5'),
                textCapitalization: TextCapitalization.characters,
                maxLength: 15,
                validator: (v) {
                  final s = (v ?? '').trim().toUpperCase();
                  if (s.isEmpty) return null;
                  return RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][A-Z\d]Z[A-Z\d]$')
                          .hasMatch(s)
                      ? null
                      : 'A GSTIN has 15 characters, e.g. 22AAAAA0000A1Z5';
                },
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _fssai,
                decoration:
                    const InputDecoration(labelText: 'FSSAI licence no.'),
                keyboardType: TextInputType.number,
                maxLength: 14,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final s = (v ?? '').trim();
                  return s.isEmpty || s.length == 14
                      ? null
                      : 'An FSSAI number has 14 digits';
                },
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _footer,
                decoration: const InputDecoration(
                    labelText: 'Closing line',
                    hintText: 'Thank you! Visit again.'),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _dirty ? _save : null,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove')),
        ],
      ),
    ) ==
    true;

// ---------------------------------------------------------------- Menu ----

class _MenuTab extends StatefulWidget {
  const _MenuTab();

  @override
  State<_MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<_MenuTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final q = _query.toLowerCase();
    final byCategory = <String, List<MenuItem>>{};
    for (final m in store.menu) {
      if (m.name.toLowerCase().contains(q) ||
          m.category.toLowerCase().contains(q)) {
        byCategory.putIfAbsent(m.category, () => []).add(m);
      }
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-item',
        onPressed: () => showDialog<void>(
            context: context, builder: (_) => const _MenuItemDialog()),
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search ${store.menu.length} items',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: byCategory.isEmpty
                ? const Center(child: Text('No items'))
                : ListView(
                    padding: const EdgeInsets.only(bottom: 88),
                    children: [
                      for (final e in byCategory.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text('${e.key} (${e.value.length})',
                              style: Theme.of(context).textTheme.titleSmall),
                        ),
                        for (final m in e.value)
                          ListTile(
                            leading: VegMark(isVeg: m.isVeg),
                            title: Text(m.name),
                            subtitle: Text(rupees(m.price)),
                            onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) => _MenuItemDialog(item: m)),
                            trailing: IconButton(
                              tooltip: 'Remove ${m.name}',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (await _confirm(
                                    context,
                                    'Remove ${m.name}?',
                                    'It will no longer show on the menu. '
                                        'Open orders and past bills keep it.')) {
                                  store.deleteMenuItem(m.id);
                                }
                              },
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _MenuItemDialog extends StatefulWidget {
  const _MenuItemDialog({this.item});

  final MenuItem? item;

  @override
  State<_MenuItemDialog> createState() => _MenuItemDialogState();
}

class _MenuItemDialogState extends State<_MenuItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _price = TextEditingController(
      text: widget.item == null ? '' : _plain(widget.item!.price));
  late String? _category = widget.item?.category;
  late bool _isVeg = widget.item?.isVeg ?? true;

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = PosScope.of(context);
    final price = double.parse(_price.text.trim());
    final existing = widget.item;
    if (existing == null) {
      store.addMenuItem(
          name: _name.text, category: _category!, price: price, isVeg: _isVeg);
    } else {
      store.updateMenuItem(existing.copyWith(
        name: _name.text.trim(),
        category: _category,
        price: price,
        isVeg: _isVeg,
      ));
    }
    Navigator.pop(context);
  }

  Future<void> _newCategory() async {
    final name = await showCategoryNameDialog(context);
    if (name == null || !mounted) return;
    setState(() => _category = PosScope.of(context).addCategory(name).name);
  }

  @override
  Widget build(BuildContext context) {
    final categories = PosScope.of(context).categories;
    return AlertDialog(
      title: Text(widget.item == null ? 'Add menu item' : 'Edit menu item'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: widget.item == null,
                decoration: const InputDecoration(labelText: 'Item name *'),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _category,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Category *'),
                      items: [
                        for (final c in categories)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (c) => setState(() => _category = c),
                      validator: (v) => v == null ? 'Pick a category' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'New category',
                    onPressed: _newCategory,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                decoration: const InputDecoration(
                    labelText: 'Price (₹) *', prefixText: '₹ '),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                ],
                validator: (v) {
                  final p = double.tryParse(v?.trim() ?? '');
                  return (p == null || p <= 0) ? 'Enter a price' : null;
                },
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Veg')),
                  ButtonSegment(value: false, label: Text('Non-veg')),
                ],
                selected: {_isVeg},
                onSelectionChanged: (s) => setState(() => _isVeg = s.first),
              ),
            ],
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

// ---------------------------------------------------------- Categories ----

/// Asks for a category name. Returns the trimmed name, or null if cancelled.
Future<String?> showCategoryNameDialog(BuildContext context,
    {Category? category}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _CategoryNameDialog(category: category),
  );
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({this.category});

  final Category? category;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    return AlertDialog(
      title: Text(widget.category == null ? 'New category' : 'Rename category'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _form,
          child: TextFormField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(
                labelText: 'Category name', hintText: 'e.g. South Indian'),
            textCapitalization: TextCapitalization.words,
            onFieldSubmitted: (_) => _save(),
            validator: (v) {
              final name = v?.trim() ?? '';
              if (name.isEmpty) return 'Enter a name';
              final clash = store.categoryList.any((c) =>
                  c.id != widget.category?.id &&
                  c.name.toLowerCase() == name.toLowerCase());
              return clash ? 'That category already exists' : null;
            },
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

/// Add, rename, reorder and delete menu categories.
class _CategoriesTab extends StatelessWidget {
  const _CategoriesTab();

  Future<void> _add(BuildContext context) async {
    final name = await showCategoryNameDialog(context);
    if (name != null && context.mounted) PosScope.of(context).addCategory(name);
  }

  Future<void> _rename(BuildContext context, Category c) async {
    final name = await showCategoryNameDialog(context, category: c);
    if (name != null && name != c.name && context.mounted) {
      PosScope.of(context).renameCategory(c.id, name);
    }
  }

  Future<void> _delete(BuildContext context, Category c) async {
    final store = PosScope.of(context);
    final count = store.itemsIn(c.name).length;
    if (count == 0) {
      if (await _confirm(
          context, 'Delete ${c.name}?', 'This category has no items.')) {
        store.deleteCategory(c.id);
      }
      return;
    }
    if (!context.mounted) return;
    final others = [
      for (final o in store.categoryList)
        if (o.id != c.id) o.name
    ];
    String? moveTo = others.isEmpty ? null : others.first;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Delete ${c.name}?'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('It has $count item${count == 1 ? '' : 's'}. '
                    'Move them to another category, or delete them too.'),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: moveTo,
                    decoration:
                        const InputDecoration(labelText: 'Move items to'),
                    items: [
                      for (final o in others)
                        DropdownMenuItem(value: o, child: Text(o)),
                    ],
                    onChanged: (v) => setState(() => moveTo = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              style: TextButton.styleFrom(
                  foregroundColor: Theme.of(ctx).colorScheme.error),
              child: const Text('Delete items too'),
            ),
            if (others.isNotEmpty)
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'move'),
                  child: const Text('Move & delete')),
          ],
        ),
      ),
    );
    if (action == 'move') {
      store.deleteCategory(c.id, moveItemsTo: moveTo);
    } else if (action == 'delete') {
      store.deleteCategory(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final cats = store.categoryList;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-category',
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: cats.isEmpty
          ? const Center(child: Text('No categories yet'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final c = cats[i];
                final count = store.itemsIn(c.name).length;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(c.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('$count item${count == 1 ? '' : 's'}'),
                    onTap: () => _rename(context, c),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Move up',
                          icon: const Icon(Icons.arrow_upward),
                          onPressed: i == 0
                              ? null
                              : () => store.moveCategory(c.id, -1),
                        ),
                        IconButton(
                          tooltip: 'Move down',
                          icon: const Icon(Icons.arrow_downward),
                          onPressed: i == cats.length - 1
                              ? null
                              : () => store.moveCategory(c.id, 1),
                        ),
                        IconButton(
                          tooltip: 'Rename',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _rename(context, c),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(context, c),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// -------------------------------------------------------------- Tables ----

class _TablesTab extends StatelessWidget {
  const _TablesTab();

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final byArea = <String, List<RestaurantTable>>{};
    for (final t in store.tables) {
      byArea.putIfAbsent(t.area, () => []).add(t);
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-tables',
        onPressed: () => showDialog<void>(
            context: context, builder: (_) => const _AddTablesDialog()),
        icon: const Icon(Icons.add),
        label: const Text('Add tables'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
                '${store.tables.length} tables · '
                '${store.tables.fold<int>(0, (s, t) => s + t.seats)} seats',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final e in byArea.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text('${e.key} (${e.value.length})',
                  style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final t in e.value)
              ListTile(
                leading: const Icon(Icons.table_restaurant_outlined),
                title: Text(t.name),
                subtitle: Text('${t.seats} seats'
                    '${store.isOccupied(t.id) ? ' · has an open order' : ''}'),
                onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _EditTableDialog(table: t)),
                trailing: IconButton(
                  tooltip: store.isOccupied(t.id)
                      ? 'Settle or clear the open order first'
                      : 'Remove ${t.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: store.isOccupied(t.id)
                      ? null
                      : () async {
                          if (await _confirm(context, 'Remove table ${t.name}?',
                              'It will be removed from the floor.')) {
                            store.deleteTable(t.id);
                          }
                        },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Adds one or more tables at once, numbered after the existing ones.
class _AddTablesDialog extends StatefulWidget {
  const _AddTablesDialog();

  @override
  State<_AddTablesDialog> createState() => _AddTablesDialogState();
}

class _AddTablesDialogState extends State<_AddTablesDialog> {
  final _form = GlobalKey<FormState>();
  final _count = TextEditingController(text: '1');
  final _prefix = TextEditingController(text: 'T');
  final _seats = TextEditingController(text: '4');
  String _area = '';

  @override
  void dispose() {
    _count.dispose();
    _prefix.dispose();
    _seats.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final added = PosScope.of(context).addTables(
      count: int.parse(_count.text),
      prefix: _prefix.text,
      area: _area,
      seats: int.parse(_seats.text),
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Added ${added.map((t) => t.name).join(', ')}')));
    Navigator.pop(context);
  }

  String? _positive(String? v, {int max = 999}) {
    final n = int.tryParse(v ?? '');
    return (n == null || n < 1 || n > max) ? 'Enter 1–$max' : null;
  }

  @override
  Widget build(BuildContext context) {
    final areas = PosScope.of(context).areas;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: const Text('Add tables'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _count,
                autofocus: true,
                decoration:
                    const InputDecoration(labelText: 'How many tables *'),
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                validator: (v) => _positive(v, max: 50),
              ),
              Autocomplete<String>(
                optionsViewBuilder: _optionsView,
                optionsBuilder: (v) => areas.where(
                    (a) => a.toLowerCase().contains(v.text.toLowerCase())),
                onSelected: (a) => _area = a,
                fieldViewBuilder: (context, controller, focus, onSubmit) =>
                    TextFormField(
                  controller: controller,
                  focusNode: focus,
                  decoration: InputDecoration(
                    labelText: 'Area *',
                    hintText: areas.isEmpty
                        ? 'e.g. AC Hall'
                        : 'e.g. ${areas.join(', ')}',
                  ),
                  textCapitalization: TextCapitalization.words,
                  onChanged: (v) => _area = v,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter an area' : null,
                ),
              ),
              TextFormField(
                controller: _prefix,
                decoration: const InputDecoration(
                  labelText: 'Name prefix',
                  helperText: 'Tables are numbered after the last one, e.g. T9',
                ),
              ),
              TextFormField(
                controller: _seats,
                decoration: const InputDecoration(labelText: 'Seats each *'),
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                validator: (v) => _positive(v, max: 50),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Add')),
      ],
    );
  }
}

class _EditTableDialog extends StatefulWidget {
  const _EditTableDialog({required this.table});

  final RestaurantTable table;

  @override
  State<_EditTableDialog> createState() => _EditTableDialogState();
}

class _EditTableDialogState extends State<_EditTableDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.table.name);
  late final _area = TextEditingController(text: widget.table.area);
  late final _seats =
      TextEditingController(text: widget.table.seats.toString());

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    _seats.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    PosScope.of(context).updateTable(widget.table.copyWith(
      name: _name.text.trim(),
      area: _area.text.trim(),
      seats: int.parse(_seats.text),
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) =>
        (v == null || v.trim().isEmpty) ? 'Required' : null;
    return AlertDialog(
      title: Text('Edit table ${widget.table.name}'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name *'),
                  validator: required),
              TextFormField(
                  controller: _area,
                  decoration: const InputDecoration(labelText: 'Area *'),
                  validator: required),
              TextFormField(
                controller: _seats,
                decoration: const InputDecoration(labelText: 'Seats *'),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return (n == null || n < 1) ? 'Enter seats' : null;
                },
              ),
            ],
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

/// Suggestion list for the dialogs' Autocomplete fields, kept to the width
/// of the field instead of the whole screen.
Widget _optionsView(BuildContext context,
    AutocompleteOnSelected<String> onSelected, Iterable<String> options) {
  return Align(
    alignment: Alignment.topLeft,
    child: Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 352, maxHeight: 220),
        child: ListView(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          children: [
            for (final o in options)
              ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
          ],
        ),
      ),
    ),
  );
}
