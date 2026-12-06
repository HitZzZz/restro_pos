import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart' show debugPrint;

import '../models.dart';
import 'pos_backend.dart';
import 'sample_data.dart';

/// `yyyy-mm-dd` in local time; used to group bills by business day.
String dayKey(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Stores one restaurant's POS data in Cloud Firestore under
/// `restaurants/{restaurantId}`. Firestore's offline cache means writes
/// succeed without internet and sync when the connection returns.
class FirestoreBackend implements PosBackend {
  FirestoreBackend(this._db, this.restaurantId);

  final FirebaseFirestore _db;
  final String restaurantId;
  final _subs = <StreamSubscription<Object?>>[];

  DocumentReference<Map<String, dynamic>> get _restaurant =>
      _db.collection('restaurants').doc(restaurantId);
  CollectionReference<Map<String, dynamic>> _col(String name) =>
      _restaurant.collection(name);

  @override
  void connect(PosSink sink) {
    void onError(Object e) => debugPrint('Firestore listen error: $e');

    _subs.add(_col('menu').orderBy('sort').snapshots().listen(
        (s) =>
            sink.applyMenu([for (final d in s.docs) _menuItem(d.id, d.data())]),
        onError: onError));
    _subs.add(_col('categories').orderBy('sort').snapshots().listen(
        (s) => sink.applyCategories([
              for (final d in s.docs)
                Category(
                  id: d.id,
                  name: d.data()['name'] as String? ?? '',
                  sort: (d.data()['sort'] as num? ?? 0).toInt(),
                ),
            ]),
        onError: onError));
    _subs.add(_col('tables').orderBy('sort').snapshots().listen(
        (s) =>
            sink.applyTables([for (final d in s.docs) _table(d.id, d.data())]),
        onError: onError));
    _subs.add(_col('tickets').snapshots().listen(
        (s) => sink
            .applyTickets({for (final d in s.docs) d.id: _ticket(d.data())}),
        onError: onError));
    _subs.add(_col('orders')
        .where('day', isEqualTo: dayKey(DateTime.now()))
        .snapshots()
        .listen(
            (s) => sink
                .applyOrders([for (final d in s.docs) _order(d.id, d.data())]),
            onError: onError));
    _subs.add(_restaurant.snapshots().listen((s) {
      final d = s.data();
      if (d != null) sink.applyProfile(RestaurantProfile.fromMap(d));
    }, onError: onError));
    _subs.add(_col('customers').snapshots().listen(
        (s) => sink.applyCustomers(
            [for (final d in s.docs) _customer(d.id, d.data())]),
        onError: onError));
  }

  @override
  String newId(String collection) => _col(collection).doc().id;

  // Writes are not awaited: offline they only complete once synced, but the
  // local cache (and every listener) sees them immediately.

  @override
  void saveTicket(String ticketId, Ticket ticket) {
    _col('tickets').doc(ticketId).set({
      'lines': [for (final l in ticket.lines) _lineToMap(l)],
      'kotCount': ticket.kotCount,
      'customerId': ticket.customerId,
      'customerName': ticket.customerName,
      'discount': _discountToMap(ticket.discount),
      'updatedAt': FieldValue.serverTimestamp(),
    }).catchError(_logWriteError);
  }

  @override
  void deleteTicket(String ticketId) {
    _col('tickets').doc(ticketId).delete().catchError(_logWriteError);
  }

  @override
  void saveOrder(Order order,
      {required String ticketId, BillCopy? publicCopy}) {
    final bill = order.bill;
    final day = dayKey(order.time);
    final batch = _db.batch();
    batch.set(_col('orders').doc(order.id), {
      'number': order.number,
      'label': order.label,
      'lines': [for (final l in order.lines) _lineToMap(l)],
      'subtotal': bill.subtotal,
      'discountAmount': bill.discount,
      'discount': _discountToMap(order.discount),
      'type': order.isTakeaway ? 'takeaway' : 'dine_in',
      'cgst': bill.cgst,
      'sgst': bill.sgst,
      'roundOff': bill.roundOff,
      'total': bill.total,
      'paymentMode': order.paymentMode.name,
      'time': Timestamp.fromDate(order.time),
      'day': day,
      'customerId': order.customerId,
      'customerName': order.customerName,
      'publicId': order.publicId,
      'voided': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (publicCopy != null && order.publicId != null) {
      batch.set(_db.collection('public_bills').doc(order.publicId), {
        ...publicCopy.toMap(),
        'restaurantId': restaurantId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    batch.delete(_col('tickets').doc(ticketId));
    if (order.customerId != null) {
      batch.set(
        _col('customers').doc(order.customerId),
        {
          'visits': FieldValue.increment(1),
          'totalSpent': FieldValue.increment(bill.total),
          'lastVisit': Timestamp.fromDate(order.time),
        },
        SetOptions(merge: true),
      );
    }
    // Running totals per day, for reports over longer periods.
    batch.set(
      _col('daily_summary').doc(day),
      {
        'day': day,
        'orders': FieldValue.increment(1),
        'sales': FieldValue.increment(bill.total),
        'tax': FieldValue.increment(bill.tax),
        'discount': FieldValue.increment(bill.discount),
        'byMode': {order.paymentMode.name: FieldValue.increment(bill.total)},
        'items': {
          for (final l in order.lines) l.item.id: FieldValue.increment(l.qty),
        },
      },
      SetOptions(merge: true),
    );
    batch.commit().catchError(_logWriteError);
  }

  @override
  void voidOrder(Order order) {
    final bill = order.bill;
    final day = dayKey(order.time);
    final batch = _db.batch();
    batch.update(_col('orders').doc(order.id), {
      'voided': true,
      'voidReason': order.voidReason,
      'voidedAt': FieldValue.serverTimestamp(),
    });
    batch.set(
      _col('daily_summary').doc(day),
      {
        'orders': FieldValue.increment(-1),
        'sales': FieldValue.increment(-bill.total),
        'tax': FieldValue.increment(-bill.tax),
        'discount': FieldValue.increment(-bill.discount),
        'byMode': {order.paymentMode.name: FieldValue.increment(-bill.total)},
        'items': {
          for (final l in order.lines) l.item.id: FieldValue.increment(-l.qty),
        },
        'voided': FieldValue.increment(1),
      },
      SetOptions(merge: true),
    );
    if (order.customerId != null) {
      batch.set(
        _col('customers').doc(order.customerId),
        {
          'visits': FieldValue.increment(-1),
          'totalSpent': FieldValue.increment(-bill.total),
        },
        SetOptions(merge: true),
      );
    }
    if (order.publicId != null) {
      batch.update(_db.collection('public_bills').doc(order.publicId),
          {'cancelled': true});
    }
    batch.commit().catchError(_logWriteError);
  }

  @override
  void saveProfile(RestaurantProfile profile) {
    _restaurant
        .set(profile.toMap(), SetOptions(merge: true))
        .catchError(_logWriteError);
  }

  /// The online copy of a bill, for the public bill page. Anyone with the
  /// link may read it; no sign-in needed.
  static Future<BillCopy?> loadPublicBill(
      FirebaseFirestore db, String publicId) async {
    final snap = await db.collection('public_bills').doc(publicId).get();
    final d = snap.data();
    return d == null ? null : BillCopy.fromMap(d);
  }

  @override
  void saveMenuItem(MenuItem item) {
    _col('menu').doc(item.id).set({
      'name': item.name,
      'category': item.category,
      'price': item.price,
      'isVeg': item.isVeg,
      'sort': item.sort,
    }).catchError(_logWriteError);
  }

  @override
  void deleteMenuItem(String id) =>
      _col('menu').doc(id).delete().catchError(_logWriteError);

  @override
  void saveCategory(Category category) {
    _col('categories').doc(category.id).set({
      'name': category.name,
      'sort': category.sort,
    }).catchError(_logWriteError);
  }

  @override
  void deleteCategory(String id) =>
      _col('categories').doc(id).delete().catchError(_logWriteError);

  @override
  void saveTable(RestaurantTable table) {
    _col('tables').doc(table.id).set({
      'name': table.name,
      'area': table.area,
      'seats': table.seats,
      'sort': table.sort,
    }).catchError(_logWriteError);
  }

  @override
  void deleteTable(String id) =>
      _col('tables').doc(id).delete().catchError(_logWriteError);

  @override
  void saveCustomer(Customer customer) {
    // Merge so visit stats written by saveOrder are kept.
    _col('customers').doc(customer.id).set({
      'name': customer.name,
      'phone': customer.phone,
      'email': customer.email,
      'notes': customer.notes,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).catchError(_logWriteError);
  }

  @override
  void deleteCustomer(String id) =>
      _col('customers').doc(id).delete().catchError(_logWriteError);

  @override
  Future<List<Order>> ordersForCustomer(String customerId) async {
    final snap =
        await _col('orders').where('customerId', isEqualTo: customerId).get();
    return [for (final d in snap.docs) _order(d.id, d.data())]
      ..sort((a, b) => b.time.compareTo(a.time));
  }

  @override
  Future<List<Order>> ordersBetween(DateTime start, DateTime end) async {
    final snap = await _col('orders')
        .where('time', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('time', isLessThan: Timestamp.fromDate(end))
        .orderBy('time')
        .get();
    return [for (final d in snap.docs) _order(d.id, d.data())];
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  static void _logWriteError(Object e) =>
      debugPrint('Firestore write error: $e');

  // ---- Mapping ----

  static MenuItem _menuItem(String id, Map<String, dynamic> d) => MenuItem(
        id: id,
        name: d['name'] as String? ?? '',
        category: d['category'] as String? ?? 'Other',
        price: (d['price'] as num? ?? 0).toDouble(),
        isVeg: d['isVeg'] as bool? ?? true,
        sort: (d['sort'] as num? ?? 0).toInt(),
      );

  static RestaurantTable _table(String id, Map<String, dynamic> d) =>
      RestaurantTable(
        id: id,
        name: d['name'] as String? ?? id,
        area: d['area'] as String? ?? 'Main',
        seats: (d['seats'] as num? ?? 4).toInt(),
        sort: (d['sort'] as num? ?? 0).toInt(),
      );

  static Customer _customer(String id, Map<String, dynamic> d) => Customer(
        id: id,
        name: d['name'] as String? ?? '',
        phone: d['phone'] as String? ?? '',
        email: d['email'] as String? ?? '',
        notes: d['notes'] as String? ?? '',
        visits: (d['visits'] as num? ?? 0).toInt(),
        totalSpent: (d['totalSpent'] as num? ?? 0).toDouble(),
        lastVisit: (d['lastVisit'] as Timestamp?)?.toDate(),
      );

  static Map<String, dynamic> _lineToMap(CartLine l) => {
        'itemId': l.item.id,
        'name': l.item.name,
        'category': l.item.category,
        'price': l.item.price,
        'isVeg': l.item.isVeg,
        'qty': l.qty,
        'sentQty': l.sentQty,
      };

  // Lines keep a copy of name and price so old bills don't change when the
  // menu is edited later.
  static CartLine _line(Map<String, dynamic> d) => CartLine(
        MenuItem(
          id: d['itemId'] as String,
          name: d['name'] as String? ?? '',
          category: d['category'] as String? ?? 'Other',
          price: (d['price'] as num? ?? 0).toDouble(),
          isVeg: d['isVeg'] as bool? ?? true,
        ),
        qty: (d['qty'] as num? ?? 1).toInt(),
        sentQty: (d['sentQty'] as num? ?? 0).toInt(),
      );

  static List<CartLine> _lines(Object? raw) => [
        for (final l in (raw as List<dynamic>? ?? const []))
          _line(Map<String, dynamic>.from(l as Map)),
      ];

  static Ticket _ticket(Map<String, dynamic> d) => Ticket(
        lines: _lines(d['lines']),
        kotCount: (d['kotCount'] as num? ?? 0).toInt(),
        customerId: d['customerId'] as String?,
        customerName: d['customerName'] as String?,
        discount: _discount(d['discount']),
      );

  static Map<String, dynamic>? _discountToMap(Discount? d) => d == null
      ? null
      : {'type': d.type.name, 'value': d.value, 'reason': d.reason};

  static Discount? _discount(Object? raw) {
    if (raw is! Map) return null;
    final value = (raw['value'] as num? ?? 0).toDouble();
    if (value <= 0) return null;
    return Discount(
      raw['type'] == 'flat' ? DiscountType.flat : DiscountType.percent,
      value,
      reason: raw['reason'] as String? ?? '',
    );
  }

  static Order _order(String id, Map<String, dynamic> d) {
    double n(String key) => (d[key] as num? ?? 0).toDouble();
    return Order(
      id: id,
      number: (d['number'] as num? ?? 0).toInt(),
      label: d['label'] as String? ?? '',
      lines: _lines(d['lines']),
      bill: BillSummary(
        subtotal: n('subtotal'),
        discount: n('discountAmount'),
        cgst: n('cgst'),
        sgst: n('sgst'),
        roundOff: n('roundOff'),
        total: n('total'),
      ),
      paymentMode: PaymentMode.values.firstWhere(
          (m) => m.name == d['paymentMode'],
          orElse: () => PaymentMode.cash),
      time: (d['time'] as Timestamp?)?.toDate() ?? DateTime.now(),
      customerId: d['customerId'] as String?,
      customerName: d['customerName'] as String?,
      discount: _discount(d['discount']),
      publicId: d['publicId'] as String?,
      voided: d['voided'] as bool? ?? false,
      voidReason: d['voidReason'] as String? ?? '',
      // Bills from before order types were saved: go by the label.
      isTakeaway: d['type'] == null
          ? d['label'] == 'Takeaway'
          : d['type'] == 'takeaway',
    );
  }

  /// Adds a new restaurant's starter menu and tables to [batch].
  static void seedRestaurant(
      WriteBatch batch, DocumentReference<Map<String, dynamic>> restaurant) {
    for (final (i, m) in sampleMenu.indexed) {
      batch.set(restaurant.collection('menu').doc(m.id), {
        'name': m.name,
        'category': m.category,
        'price': m.price,
        'isVeg': m.isVeg,
        'sort': i,
      });
    }
    final names = sampleMenu.map((m) => m.category).toSet();
    for (final (i, name) in names.indexed) {
      batch.set(restaurant.collection('categories').doc(categoryIdFor(name)),
          {'name': name, 'sort': i});
    }
    for (final (i, t) in sampleTables.indexed) {
      batch.set(restaurant.collection('tables').doc(t.id), {
        'name': t.name,
        'area': t.area,
        'seats': t.seats,
        'sort': i,
      });
    }
  }
}
