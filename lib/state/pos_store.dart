import 'package:flutter/widgets.dart';

import '../data/pos_backend.dart';
import '../models.dart';

/// Ticket id used for the takeaway counter (not a table).
const takeawayTicket = 'TAKEAWAY';

/// POS state for one restaurant: menu, tables, customers, open tickets and
/// today's bills.
///
/// Changes are applied locally first so the UI never waits on the network,
/// then handed to the [PosBackend] to persist and sync to other devices.
class PosStore extends ChangeNotifier implements PosSink {
  PosStore(this._backend) {
    _backend.connect(this);
  }

  final PosBackend _backend;

  List<MenuItem> _menu = const [];
  List<Category> _categoryDocs = const [];
  bool _hasCategories = false;
  List<RestaurantTable> _tables = const [];
  List<Customer> _customers = const [];
  Map<String, Ticket> _tickets = {};
  List<Order> _orders = [];
  RestaurantProfile _profile = const RestaurantProfile(name: '');
  int _ordersVersion = 0;
  bool _hasMenu = false;
  bool _hasTables = false;

  /// True until the menu and tables have loaded at least once.
  bool get loading => !_hasMenu || !_hasTables;

  List<MenuItem> get menu => _menu;
  List<RestaurantTable> get tables => _tables;
  List<Customer> get customers => _customers;

  // ---- Data from the backend ----

  @override
  void applyMenu(List<MenuItem> menu) {
    _menu = menu;
    _hasMenu = true;
    _addMissingCategories();
    notifyListeners();
  }

  @override
  void applyCategories(List<Category> categories) {
    _categoryDocs = [...categories]..sort((a, b) => a.sort.compareTo(b.sort));
    _hasCategories = true;
    _addMissingCategories();
    notifyListeners();
  }

  /// Restaurants created before categories were stored only have category
  /// names on their items; give each of those its own category record.
  void _addMissingCategories() {
    if (!_hasMenu || !_hasCategories) return;
    final known = _categoryDocs.map((c) => c.name).toSet();
    for (final name in _menu.map((m) => m.category).toSet()) {
      if (known.contains(name)) continue;
      final c = Category(
        id: categoryIdFor(name),
        name: name,
        sort: _nextSort(_categoryDocs.map((c) => c.sort)),
      );
      _categoryDocs = [..._categoryDocs, c];
      known.add(name);
      _backend.saveCategory(c);
    }
  }

  @override
  void applyTables(List<RestaurantTable> tables) {
    _tables = tables;
    _hasTables = true;
    notifyListeners();
  }

  @override
  void applyTickets(Map<String, Ticket> tickets) {
    _tickets = tickets;
    notifyListeners();
  }

  @override
  void applyOrders(List<Order> todaysOrders) {
    _orders = [...todaysOrders]..sort((a, b) => a.number.compareTo(b.number));
    notifyListeners();
  }

  @override
  void applyProfile(RestaurantProfile profile) {
    _profile = profile;
    notifyListeners();
  }

  /// Details printed on bills.
  RestaurantProfile get profile => _profile;

  void updateProfile(RestaurantProfile profile) {
    _profile = profile;
    _backend.saveProfile(profile);
    notifyListeners();
  }

  @override
  void applyCustomers(List<Customer> customers) {
    _customers = [...customers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  // ---- Reading ----

  /// Menu sections in display order.
  List<Category> get categoryList => _categoryDocs;

  /// Category names in display order, including any only found on items.
  List<String> get categories {
    final names = [for (final c in _categoryDocs) c.name];
    for (final m in _menu) {
      if (!names.contains(m.category)) names.add(m.category);
    }
    return names;
  }

  List<MenuItem> itemsIn(String category) => [
        for (final m in _menu)
          if (m.category == category) m
      ];

  List<String> get areas => _tables.map((t) => t.area).toSet().toList();

  List<CartLine> linesFor(String ticketId) =>
      List.unmodifiable(_tickets[ticketId]?.lines ?? const <CartLine>[]);

  bool isOccupied(String ticketId) => !(_tickets[ticketId]?.isEmpty ?? true);

  int qtyOf(String ticketId, String itemId) {
    for (final line in _tickets[ticketId]?.lines ?? const <CartLine>[]) {
      if (line.item.id == itemId) return line.qty;
    }
    return 0;
  }

  Customer? customerById(String? id) {
    if (id == null) return null;
    for (final c in _customers) {
      if (c.id == id) return c;
    }
    return null;
  }

  Discount? discountOf(String ticketId) => _tickets[ticketId]?.discount;

  /// Totals for an open ticket, including its discount.
  BillSummary billFor(String ticketId) =>
      BillSummary.of(linesFor(ticketId), discount: discountOf(ticketId));

  /// The customer attached to a ticket: (id, name), or nulls.
  (String?, String?) customerOf(String ticketId) {
    final t = _tickets[ticketId];
    return (t?.customerId, t?.customerName);
  }

  // ---- Changing a ticket ----

  void _changed(String ticketId) {
    final ticket = _tickets[ticketId];
    if (ticket == null || ticket.isBlank) {
      _tickets.remove(ticketId);
      _backend.deleteTicket(ticketId);
    } else {
      _backend.saveTicket(ticketId, ticket);
    }
    notifyListeners();
  }

  void addItem(String ticketId, MenuItem item) {
    final lines = _tickets.putIfAbsent(ticketId, Ticket.new).lines;
    final idx = lines.indexWhere((l) => l.item.id == item.id);
    if (idx >= 0) {
      lines[idx].qty++;
    } else {
      lines.add(CartLine(item));
    }
    _changed(ticketId);
  }

  void setQty(String ticketId, String itemId, int qty) {
    final lines = _tickets[ticketId]?.lines;
    if (lines == null) return;
    final idx = lines.indexWhere((l) => l.item.id == itemId);
    if (idx < 0) return;
    if (qty <= 0) {
      lines.removeAt(idx);
    } else {
      lines[idx].qty = qty;
    }
    _changed(ticketId);
  }

  void clearTicket(String ticketId) {
    _tickets.remove(ticketId);
    _changed(ticketId);
  }

  /// Attaches [customer] to an open ticket, or detaches with null.
  void setTicketCustomer(String ticketId, Customer? customer) {
    final ticket = _tickets.putIfAbsent(ticketId, Ticket.new);
    ticket
      ..customerId = customer?.id
      ..customerName = customer?.name;
    _changed(ticketId);
  }

  /// Sets or removes (null) the discount on an open ticket with items.
  void setTicketDiscount(String ticketId, Discount? discount) {
    final ticket = _tickets[ticketId];
    if (ticket == null || ticket.isEmpty) return;
    ticket.discount =
        (discount == null || discount.value <= 0) ? null : discount;
    _changed(ticketId);
  }

  /// Marks all pending items as sent to the kitchen. Returns this ticket's
  /// KOT number (1, 2, 3…), or null if nothing was pending.
  int? sendKot(String ticketId) {
    final ticket = _tickets[ticketId];
    if (ticket == null) return null;
    final pending = ticket.lines.where((l) => l.pendingKot > 0).toList();
    if (pending.isEmpty) return null;
    for (final line in pending) {
      line.sentQty = line.qty;
    }
    ticket.kotCount++;
    _changed(ticketId);
    return ticket.kotCount;
  }

  /// Closes the ticket into a settled [Order]. Returns null if it is empty.
  Order? settle(String ticketId, PaymentMode mode, {required String label}) {
    final ticket = _tickets[ticketId];
    if (ticket == null || ticket.isEmpty) return null;
    final lines = [for (final l in ticket.lines) l.copy()];
    final lastNumber = _orders.isEmpty ? 0 : _orders.last.number;
    final order = Order(
      id: _backend.newId('orders'),
      number: lastNumber + 1,
      label: label,
      lines: lines,
      bill: BillSummary.of(lines, discount: ticket.discount),
      paymentMode: mode,
      time: DateTime.now(),
      customerId: ticket.customerId,
      customerName: ticket.customerName,
      discount: ticket.discount,
      isTakeaway: ticketId == takeawayTicket,
      // Only bills that may be sent get an online copy.
      publicId: _profile.sendBills ? _backend.newId('public_bills') : null,
    );
    _orders = [..._orders, order];
    _tickets.remove(ticketId);
    _customers = [
      for (final c in _customers)
        c.id == order.customerId
            ? c.copyWith(
                visits: c.visits + 1,
                totalSpent: c.totalSpent + order.bill.total,
                lastVisit: order.time,
              )
            : c,
    ];
    _backend.saveOrder(order,
        ticketId: ticketId,
        publicCopy:
            order.publicId == null ? null : BillCopy.ofOrder(order, _profile));
    notifyListeners();
    return order;
  }

  /// Cancels a settled bill with a [reason]. It stays on record, marked
  /// cancelled, and no longer counts in sales or the customer's spend.
  Order voidOrder(Order order, String reason) {
    if (order.voided) return order;
    final voided = order.copyWith(voided: true, voidReason: reason.trim());
    _orders = [for (final o in _orders) o.id == order.id ? voided : o];
    _customers = [
      for (final c in _customers)
        c.id == order.customerId
            ? c.copyWith(
                visits: c.visits > 0 ? c.visits - 1 : 0,
                totalSpent: c.totalSpent - order.bill.total,
              )
            : c,
    ];
    _backend.voidOrder(voided);
    _ordersVersion++;
    notifyListeners();
    return voided;
  }

  /// Changes whenever a past bill changes, so screens showing older bills
  /// know to reload them.
  int get ordersVersion => _ordersVersion;

  /// A settled bill as printed or shown online.
  BillCopy billCopyOf(Order order) => BillCopy.ofOrder(order, _profile);

  /// The open bill on a ticket, for printing before payment.
  BillCopy preBillOf(String ticketId, {required String label}) {
    final t = _tickets[ticketId];
    final lines = linesFor(ticketId);
    return BillCopy(
      restaurant: _profile,
      label: label,
      time: DateTime.now(),
      lines: [
        for (final l in lines)
          BillCopyLine(l.item.name, l.qty, l.item.price, isVeg: l.item.isVeg),
      ],
      bill: billFor(ticketId),
      discountLabel: t?.discount?.label ?? '',
      customerName: t?.customerName,
    );
  }

  // ---- Menu ----

  int _nextSort(Iterable<int> sorts) =>
      sorts.isEmpty ? 0 : sorts.reduce((a, b) => a > b ? a : b) + 1;

  /// Adds a new item ([item].id is ignored) and returns it.
  MenuItem addMenuItem({
    required String name,
    required String category,
    required double price,
    bool isVeg = true,
  }) {
    addCategory(category);
    final item = MenuItem(
      id: _backend.newId('menu'),
      name: name.trim(),
      category: category.trim(),
      price: price,
      isVeg: isVeg,
      sort: _nextSort(_menu.map((m) => m.sort)),
    );
    _menu = [..._menu, item];
    _backend.saveMenuItem(item);
    notifyListeners();
    return item;
  }

  void updateMenuItem(MenuItem item) {
    _menu = [for (final m in _menu) m.id == item.id ? item : m];
    _backend.saveMenuItem(item);
    notifyListeners();
  }

  /// Removes an item from the menu. Open orders and old bills keep their own
  /// copy of it, so nothing else changes.
  void deleteMenuItem(String id) {
    _menu = [
      for (final m in _menu)
        if (m.id != id) m
    ];
    _backend.deleteMenuItem(id);
    notifyListeners();
  }

  // ---- Categories ----

  Category? _categoryNamed(String name) {
    final n = name.trim().toLowerCase();
    for (final c in _categoryDocs) {
      if (c.name.toLowerCase() == n) return c;
    }
    return null;
  }

  /// Adds a category, or returns the existing one with the same name.
  Category addCategory(String name) {
    final existing = _categoryNamed(name);
    if (existing != null) return existing;
    final c = Category(
      id: _backend.newId('categories'),
      name: name.trim(),
      sort: _nextSort(_categoryDocs.map((c) => c.sort)),
    );
    _categoryDocs = [..._categoryDocs, c];
    _backend.saveCategory(c);
    notifyListeners();
    return c;
  }

  /// Renames a category and moves its items to the new name. Returns false
  /// if another category already has that name.
  bool renameCategory(String id, String newName) {
    final name = newName.trim();
    final c = _categoryDocs.firstWhere((c) => c.id == id);
    final clash = _categoryNamed(name);
    if (clash != null && clash.id != id) return false;
    final old = c.name;
    final renamed = c.copyWith(name: name);
    _categoryDocs = [for (final x in _categoryDocs) x.id == id ? renamed : x];
    _backend.saveCategory(renamed);
    _menu = [
      for (final m in _menu)
        if (m.category == old) _saveItem(m.copyWith(category: name)) else m,
    ];
    notifyListeners();
    return true;
  }

  MenuItem _saveItem(MenuItem m) {
    _backend.saveMenuItem(m);
    return m;
  }

  /// Deletes a category. Its items move to [moveItemsTo], or are deleted
  /// from the menu when that is null.
  void deleteCategory(String id, {String? moveItemsTo}) {
    final c = _categoryDocs.firstWhere((c) => c.id == id);
    _categoryDocs = [
      for (final x in _categoryDocs)
        if (x.id != id) x
    ];
    _backend.deleteCategory(id);
    final kept = <MenuItem>[];
    for (final m in _menu) {
      if (m.category != c.name) {
        kept.add(m);
      } else if (moveItemsTo != null) {
        kept.add(_saveItem(m.copyWith(category: moveItemsTo)));
      } else {
        _backend.deleteMenuItem(m.id);
      }
    }
    _menu = kept;
    notifyListeners();
  }

  /// Moves a category one place up (-1) or down (+1) in the menu.
  void moveCategory(String id, int direction) {
    final list = [..._categoryDocs];
    final i = list.indexWhere((c) => c.id == id);
    final j = i + direction;
    if (i < 0 || j < 0 || j >= list.length) return;
    final tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
    // Renumber so every category has a distinct position.
    _categoryDocs = [
      for (final (k, c) in list.indexed)
        if (c.sort == k) c else _saveCategory(c.copyWith(sort: k)),
    ];
    notifyListeners();
  }

  Category _saveCategory(Category c) {
    _backend.saveCategory(c);
    return c;
  }

  // ---- Tables ----

  RestaurantTable addTable(
      {required String name, required String area, int seats = 4}) {
    final table = RestaurantTable(
      id: _backend.newId('tables'),
      name: name.trim(),
      area: area.trim(),
      seats: seats,
      sort: _nextSort(_tables.map((t) => t.sort)),
    );
    _tables = [..._tables, table];
    _backend.saveTable(table);
    notifyListeners();
    return table;
  }

  /// Adds [count] tables named `<prefix><n>`, numbered after the highest
  /// existing number with that prefix (e.g. T9, T10 after T8).
  List<RestaurantTable> addTables({
    required int count,
    required String prefix,
    required String area,
    int seats = 4,
  }) {
    final p = prefix.trim();
    var n = 0;
    for (final t in _tables) {
      if (t.name.startsWith(p)) {
        final rest = int.tryParse(t.name.substring(p.length));
        if (rest != null && rest > n) n = rest;
      }
    }
    return [
      for (var i = 1; i <= count; i++)
        addTable(name: '$p${n + i}', area: area, seats: seats),
    ];
  }

  void updateTable(RestaurantTable table) {
    _tables = [for (final t in _tables) t.id == table.id ? table : t];
    _backend.saveTable(table);
    notifyListeners();
  }

  /// Removes a table. Returns false (and does nothing) if it has an open
  /// order.
  bool deleteTable(String id) {
    if (isOccupied(id)) return false;
    _tables = [
      for (final t in _tables)
        if (t.id != id) t
    ];
    _backend.deleteTable(id);
    notifyListeners();
    return true;
  }

  // ---- Customers ----

  Customer addCustomer({
    required String name,
    String phone = '',
    String email = '',
    String notes = '',
  }) {
    final customer = Customer(
      id: _backend.newId('customers'),
      name: name.trim(),
      phone: phone.trim(),
      email: email.trim(),
      notes: notes.trim(),
    );
    applyCustomers([..._customers, customer]);
    _backend.saveCustomer(customer);
    return customer;
  }

  void updateCustomer(Customer customer) {
    applyCustomers(
        [for (final c in _customers) c.id == customer.id ? customer : c]);
    _backend.saveCustomer(customer);
  }

  void deleteCustomer(String id) {
    applyCustomers([
      for (final c in _customers)
        if (c.id != id) c
    ]);
    _backend.deleteCustomer(id);
  }

  /// Another customer already using this phone number, if any.
  Customer? customerWithPhone(String phone, {String? exceptId}) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    for (final c in _customers) {
      if (c.id != exceptId && c.phone.replaceAll(RegExp(r'\D'), '') == digits) {
        return c;
      }
    }
    return null;
  }

  Future<List<Order>> ordersForCustomer(String customerId) =>
      _backend.ordersForCustomer(customerId);

  // ---- Bills and reports ----

  /// Today's bills, oldest first. Kept live.
  List<Order> get orders => List.unmodifiable(_orders);

  /// Bills from [start] (inclusive) to [end] (exclusive), oldest first.
  /// Today's bills come from the live list, so a range that includes today
  /// shows bills settled moments ago.
  Future<List<Order>> ordersBetween(DateTime start, DateTime end) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final includesToday = !start.isAfter(today) && end.isAfter(today);
    final past =
        await _backend.ordersBetween(start, includesToday ? today : end);
    final result = [
      ...past.where((o) => o.day != today),
      if (includesToday) ..._orders,
    ]..sort((a, b) => a.time.compareTo(b.time));
    return result;
  }

  Iterable<Order> get _active => _orders.where((o) => !o.voided);

  double get totalSales => _active.fold(0, (s, o) => s + o.bill.total);
  double get totalTax => _active.fold(0, (s, o) => s + o.bill.tax);

  Map<PaymentMode, double> get salesByMode {
    final result = {for (final m in PaymentMode.values) m: 0.0};
    for (final o in _active) {
      result[o.paymentMode] = result[o.paymentMode]! + o.bill.total;
    }
    return result;
  }

  /// Item name → quantity sold, highest first.
  List<MapEntry<String, int>> topItems([int count = 5]) {
    final qty = <String, int>{};
    for (final o in _active) {
      for (final l in o.lines) {
        qty[l.item.name] = (qty[l.item.name] ?? 0) + l.qty;
      }
    }
    final sorted = qty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(count).toList();
  }

  @override
  void dispose() {
    _backend.dispose();
    super.dispose();
  }
}

/// Makes the [PosStore] available to the widget tree and rebuilds dependents
/// when it changes.
class PosScope extends InheritedNotifier<PosStore> {
  const PosScope({super.key, required PosStore store, required super.child})
      : super(notifier: store);

  static PosStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PosScope>()!.notifier!;
}
