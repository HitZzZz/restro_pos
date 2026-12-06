import '../models.dart';
import 'sample_data.dart';

/// A stable document id for a category name, so devices that create the
/// same category independently write the same document.
String categoryIdFor(String name) =>
    'cat-${Uri.encodeComponent(name.trim().toLowerCase()).replaceAll('%', '_')}';

/// Receives data from a [PosBackend]. Implemented by `PosStore`.
abstract interface class PosSink {
  void applyMenu(List<MenuItem> menu);
  void applyCategories(List<Category> categories);
  void applyTables(List<RestaurantTable> tables);
  void applyTickets(Map<String, Ticket> tickets);
  void applyOrders(List<Order> todaysOrders);
  void applyCustomers(List<Customer> customers);
  void applyProfile(RestaurantProfile profile);
}

/// Where POS data lives. The store updates its own state first (so the UI
/// reacts instantly) and then tells the backend to persist the change.
abstract interface class PosBackend {
  /// Starts pushing data into [sink], now and whenever it changes.
  void connect(PosSink sink);

  /// A new unique document id for [collection], available offline.
  String newId(String collection);

  void saveTicket(String ticketId, Ticket ticket);
  void deleteTicket(String ticketId);

  /// Saves a settled [order], closes the ticket it came from and updates the
  /// customer's visit count and spend.
  ///
  /// [publicCopy] is saved under [Order.publicId] for the online bill link.
  void saveOrder(Order order,
      {required String ticketId, BillCopy? publicCopy});

  /// Marks a settled bill as cancelled: takes it out of the day's totals and
  /// the customer's spend, and marks its online copy cancelled.
  void voidOrder(Order order);

  /// Saves the details printed on bills.
  void saveProfile(RestaurantProfile profile);

  void saveMenuItem(MenuItem item);
  void deleteMenuItem(String id);

  void saveCategory(Category category);
  void deleteCategory(String id);

  void saveTable(RestaurantTable table);
  void deleteTable(String id);

  /// Saves name, phone, email and notes. Visit stats are only changed by
  /// [saveOrder].
  void saveCustomer(Customer customer);
  void deleteCustomer(String id);

  /// All bills for a customer, newest first.
  Future<List<Order>> ordersForCustomer(String customerId);

  /// Bills settled from [start] (inclusive) to [end] (exclusive).
  Future<List<Order>> ordersBetween(DateTime start, DateTime end);

  void dispose();
}

/// Keeps everything in memory with the sample menu. Used by tests and the
/// offline demo; nothing is saved.
class MemoryBackend implements PosBackend {
  MemoryBackend({
    List<MenuItem>? menu,
    List<RestaurantTable>? tables,
    List<Order> pastOrders = const [],
    RestaurantProfile profile =
        const RestaurantProfile(name: 'Demo Restaurant'),
  })  : _menu = menu ?? sampleMenu,
        _profile = profile,
        _tables = tables ?? sampleTables,
        _pastOrders = pastOrders;

  final List<MenuItem> _menu;
  final List<RestaurantTable> _tables;

  /// Bills from earlier days, for reports.
  final List<Order> _pastOrders;
  final _orders = <Order>[];
  int _nextId = 1;

  @override
  void connect(PosSink sink) {
    sink.applyMenu(_menu);
    sink.applyCategories([
      for (final (i, name) in _menu.map((m) => m.category).toSet().indexed)
        Category(id: categoryIdFor(name), name: name, sort: i),
    ]);
    sink.applyTables(_tables);
    sink.applyTickets({});
    sink.applyOrders([]);
    sink.applyCustomers([]);
    sink.applyProfile(_profile);
  }

  @override
  String newId(String collection) => '$collection-${_nextId++}';

  @override
  void saveTicket(String ticketId, Ticket ticket) {}
  @override
  void deleteTicket(String ticketId) {}

  @override
  void saveOrder(Order order,
          {required String ticketId, BillCopy? publicCopy}) {
    _orders.add(order);
    if (publicCopy != null && order.publicId != null) {
      publicBills[order.publicId!] = publicCopy;
    }
  }

  /// Online bill copies, by public id.
  final publicBills = <String, BillCopy>{};

  @override
  void voidOrder(Order order) {
    final i = _orders.indexWhere((o) => o.id == order.id);
    if (i >= 0) _orders[i] = order;
  }

  RestaurantProfile _profile;

  @override
  void saveProfile(RestaurantProfile profile) => _profile = profile;

  @override
  void saveMenuItem(MenuItem item) {}
  @override
  void deleteMenuItem(String id) {}
  @override
  void saveCategory(Category category) {}
  @override
  void deleteCategory(String id) {}
  @override
  void saveTable(RestaurantTable table) {}
  @override
  void deleteTable(String id) {}
  @override
  void saveCustomer(Customer customer) {}
  @override
  void deleteCustomer(String id) {}

  @override
  Future<List<Order>> ordersForCustomer(String customerId) async => _orders
      .where((o) => o.customerId == customerId)
      .toList()
      .reversed
      .toList();

  @override
  Future<List<Order>> ordersBetween(DateTime start, DateTime end) async => [
        for (final o in [..._pastOrders, ..._orders])
          if (!o.time.isBefore(start) && o.time.isBefore(end)) o
      ];

  @override
  void dispose() {}
}
