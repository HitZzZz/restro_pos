enum PaymentMode { cash, card, upi }

extension PaymentModeLabel on PaymentMode {
  String get label => switch (this) {
        PaymentMode.cash => 'Cash',
        PaymentMode.card => 'Card',
        PaymentMode.upi => 'UPI',
      };
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.isVeg = true,
    this.sort = 0,
  });

  final String id;
  final String name;
  final String category;
  final double price;
  final bool isVeg;

  /// Position in the menu (lower first).
  final int sort;

  MenuItem copyWith({
    String? name,
    String? category,
    double? price,
    bool? isVeg,
    int? sort,
  }) =>
      MenuItem(
        id: id,
        name: name ?? this.name,
        category: category ?? this.category,
        price: price ?? this.price,
        isVeg: isVeg ?? this.isVeg,
        sort: sort ?? this.sort,
      );
}

/// A menu section, e.g. "Starters". Menu items refer to it by [name].
class Category {
  const Category({required this.id, required this.name, this.sort = 0});

  final String id;
  final String name;

  /// Position in the menu (lower first).
  final int sort;

  Category copyWith({String? name, int? sort}) =>
      Category(id: id, name: name ?? this.name, sort: sort ?? this.sort);
}

class RestaurantTable {
  const RestaurantTable({
    required this.id,
    required this.name,
    required this.area,
    this.seats = 4,
    this.sort = 0,
  });

  final String id;
  final String name;
  final String area;
  final int seats;

  /// Position on the floor view (lower first).
  final int sort;

  RestaurantTable copyWith(
          {String? name, String? area, int? seats, int? sort}) =>
      RestaurantTable(
        id: id,
        name: name ?? this.name,
        area: area ?? this.area,
        seats: seats ?? this.seats,
        sort: sort ?? this.sort,
      );
}

/// A guest the restaurant keeps a record of. [visits], [totalSpent] and
/// [lastVisit] are updated each time a bill is settled for them.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.notes = '',
    this.visits = 0,
    this.totalSpent = 0,
    this.lastVisit,
  });

  final String id;
  final String name;
  final String phone;
  final String email;

  /// Free text, e.g. "prefers less spicy", "birthday 12 Mar".
  final String notes;
  final int visits;
  final double totalSpent;
  final DateTime? lastVisit;

  Customer copyWith({
    String? name,
    String? phone,
    String? email,
    String? notes,
    int? visits,
    double? totalSpent,
    DateTime? lastVisit,
  }) =>
      Customer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        notes: notes ?? this.notes,
        visits: visits ?? this.visits,
        totalSpent: totalSpent ?? this.totalSpent,
        lastVisit: lastVisit ?? this.lastVisit,
      );

  /// True if [query] matches the name or phone (case-insensitive).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'\D'), '');
    return name.toLowerCase().contains(q) ||
        (digits.isNotEmpty &&
            phone.replaceAll(RegExp(r'\D'), '').contains(digits));
  }
}

/// One item on an open ticket. [sentQty] is how many have already gone to
/// the kitchen on a KOT (Kitchen Order Ticket).
class CartLine {
  CartLine(this.item, {this.qty = 1, this.sentQty = 0});

  final MenuItem item;
  int qty;
  int sentQty;

  double get amount => item.price * qty;
  int get pendingKot => qty > sentQty ? qty - sentQty : 0;

  CartLine copy() => CartLine(item, qty: qty, sentQty: sentQty);
}

enum DiscountType { percent, flat }

/// A discount on a whole bill: [value] percent, or [value] rupees off.
class Discount {
  const Discount(this.type, this.value, {this.reason = ''});

  final DiscountType type;
  final double value;

  /// Optional note, e.g. "Regular customer", "Staff".
  final String reason;

  /// Rupees off [subtotal], never more than the subtotal.
  double amountOn(double subtotal) {
    final raw = type == DiscountType.percent ? subtotal * value / 100 : value;
    return raw.clamp(0, subtotal).toDouble();
  }

  /// e.g. "10%" or "₹50".
  String get label =>
      type == DiscountType.percent ? '${_trim(value)}%' : '₹${_trim(value)}';

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

/// Bill totals: an optional discount on the subtotal, then GST at 5%
/// (2.5% CGST + 2.5% SGST) on what remains, rounded to the rupee.
class BillSummary {
  const BillSummary({
    required this.subtotal,
    this.discount = 0,
    required this.cgst,
    required this.sgst,
    required this.roundOff,
    required this.total,
  });

  static const gstRate = 0.05;

  factory BillSummary.of(List<CartLine> lines, {Discount? discount}) {
    final subtotal = lines.fold<double>(0, (sum, l) => sum + l.amount);
    final off = discount?.amountOn(subtotal) ?? 0;
    final taxable = subtotal - off;
    final half = taxable * gstRate / 2;
    final exact = taxable + half * 2;
    final total = exact.roundToDouble();
    return BillSummary(
      subtotal: subtotal,
      discount: off,
      cgst: half,
      sgst: half,
      roundOff: total - exact,
      total: total,
    );
  }

  /// Sum of item amounts, before discount and tax.
  final double subtotal;

  /// Rupees taken off the subtotal.
  final double discount;
  final double cgst;
  final double sgst;
  final double roundOff;
  final double total;

  double get tax => cgst + sgst;

  /// Subtotal after discount; GST is charged on this.
  double get taxable => subtotal - discount;
}

/// An open order on a table or the takeaway counter. [kotCount] is how many
/// KOTs have been sent for it so far.
class Ticket {
  Ticket({
    List<CartLine>? lines,
    this.kotCount = 0,
    this.customerId,
    this.customerName,
    this.discount,
  }) : lines = lines ?? [];

  final List<CartLine> lines;
  int kotCount;
  String? customerId;
  String? customerName;
  Discount? discount;

  /// No items yet (a customer may already be attached).
  bool get isEmpty => lines.isEmpty;

  /// Nothing worth keeping: no items and no customer.
  bool get isBlank => lines.isEmpty && customerId == null;
}

/// A settled bill.
class Order {
  const Order({
    required this.id,
    required this.number,
    required this.label,
    required this.lines,
    required this.bill,
    required this.paymentMode,
    required this.time,
    this.customerId,
    this.customerName,
    this.discount,
    this.isTakeaway = false,
    this.publicId,
    this.voided = false,
    this.voidReason = '',
  });

  final String id;

  /// Id of the bill's public copy, for the online bill link. Null for bills
  /// settled before online bills existed.
  final String? publicId;

  /// Cancelled after settling. Cancelled bills stay on record but are left
  /// out of sales totals.
  final bool voided;
  final String voidReason;

  Order copyWith({bool? voided, String? voidReason}) => Order(
        id: id,
        number: number,
        label: label,
        lines: lines,
        bill: bill,
        paymentMode: paymentMode,
        time: time,
        customerId: customerId,
        customerName: customerName,
        discount: discount,
        isTakeaway: isTakeaway,
        publicId: publicId,
        voided: voided ?? this.voided,
        voidReason: voidReason ?? this.voidReason,
      );

  /// Bill number for the day, starting at 1.
  final int number;
  final String label;
  final List<CartLine> lines;
  final BillSummary bill;
  final PaymentMode paymentMode;
  final DateTime time;
  final String? customerId;
  final String? customerName;

  /// The discount given, if any; the rupee amount is in [bill].
  final Discount? discount;
  final bool isTakeaway;

  int get itemCount => lines.fold(0, (s, l) => s + l.qty);

  /// The business day this bill belongs to (midnight, local time).
  DateTime get day => DateTime(time.year, time.month, time.day);
}

/// Details printed at the top and bottom of every bill.
class RestaurantProfile {
  const RestaurantProfile({
    required this.name,
    this.address = '',
    this.phone = '',
    this.gstin = '',
    this.fssai = '',
    this.footer = 'Thank you! Visit again.',
    this.sendBills = true,
  });

  final String name;
  final String address;
  final String phone;
  final String gstin;
  final String fssai;

  /// Closing line on the bill, e.g. "Thank you! Visit again."
  final String footer;

  /// Whether settled bills get an online link that can be sent to the
  /// customer on WhatsApp, SMS or email.
  final bool sendBills;

  RestaurantProfile copyWith({
    String? name,
    String? address,
    String? phone,
    String? gstin,
    String? fssai,
    String? footer,
    bool? sendBills,
  }) =>
      RestaurantProfile(
        name: name ?? this.name,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        gstin: gstin ?? this.gstin,
        fssai: fssai ?? this.fssai,
        footer: footer ?? this.footer,
        sendBills: sendBills ?? this.sendBills,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'address': address,
        'phone': phone,
        'gstin': gstin,
        'fssai': fssai,
        'footer': footer,
        'sendBills': sendBills,
      };

  factory RestaurantProfile.fromMap(Map<String, dynamic> d) =>
      RestaurantProfile(
        name: d['name'] as String? ?? '',
        address: d['address'] as String? ?? '',
        phone: d['phone'] as String? ?? '',
        gstin: d['gstin'] as String? ?? '',
        fssai: d['fssai'] as String? ?? '',
        footer: d['footer'] as String? ?? '',
        sendBills: d['sendBills'] as bool? ?? true,
      );
}

/// One line on a [BillCopy].
class BillCopyLine {
  const BillCopyLine(this.name, this.qty, this.price, {this.isVeg = true});

  final String name;
  final int qty;
  final double price;
  final bool isVeg;

  double get amount => price * qty;
}

/// Everything shown on a printed receipt or the online bill page: a frozen
/// copy of the bill with the restaurant's details, independent of the menu
/// and of the restaurant's private data.
class BillCopy {
  const BillCopy({
    required this.restaurant,
    required this.label,
    required this.time,
    required this.lines,
    required this.bill,
    this.number,
    this.paymentMode,
    this.discountLabel = '',
    this.customerName,
    this.restaurantId = '',
    this.cancelled = false,
  });

  /// From a settled bill.
  factory BillCopy.ofOrder(Order o, RestaurantProfile restaurant,
          {String restaurantId = ''}) =>
      BillCopy(
        restaurant: restaurant,
        restaurantId: restaurantId,
        number: o.number,
        label: o.label,
        time: o.time,
        lines: [
          for (final l in o.lines)
            BillCopyLine(l.item.name, l.qty, l.item.price, isVeg: l.item.isVeg),
        ],
        bill: o.bill,
        paymentMode: o.paymentMode,
        discountLabel: o.discount == null ? '' : o.discount!.label,
        customerName: o.customerName,
        cancelled: o.voided,
      );

  final RestaurantProfile restaurant;

  /// Owner of the bill; only stored so security rules can check who may
  /// change the public copy.
  final String restaurantId;

  /// Null for a bill that hasn't been settled yet (a pre-bill).
  final int? number;
  final String label;
  final DateTime time;
  final List<BillCopyLine> lines;
  final BillSummary bill;
  final PaymentMode? paymentMode;
  final String discountLabel;
  final String? customerName;
  final bool cancelled;

  bool get isSettled => number != null;
  int get itemCount => lines.fold(0, (s, l) => s + l.qty);

  Map<String, dynamic> toMap() => {
        'restaurant': restaurant.toMap(),
        'restaurantId': restaurantId,
        'number': number,
        'label': label,
        'time': time.millisecondsSinceEpoch,
        'lines': [
          for (final l in lines)
            {'name': l.name, 'qty': l.qty, 'price': l.price, 'isVeg': l.isVeg},
        ],
        'subtotal': bill.subtotal,
        'discount': bill.discount,
        'discountLabel': discountLabel,
        'cgst': bill.cgst,
        'sgst': bill.sgst,
        'roundOff': bill.roundOff,
        'total': bill.total,
        'paymentMode': paymentMode?.name,
        'customerName': customerName,
        'cancelled': cancelled,
      };

  factory BillCopy.fromMap(Map<String, dynamic> d) {
    double n(String k) => (d[k] as num? ?? 0).toDouble();
    return BillCopy(
      restaurant: RestaurantProfile.fromMap(
          Map<String, dynamic>.from(d['restaurant'] as Map? ?? const {})),
      restaurantId: d['restaurantId'] as String? ?? '',
      number: (d['number'] as num?)?.toInt(),
      label: d['label'] as String? ?? '',
      time:
          DateTime.fromMillisecondsSinceEpoch((d['time'] as num? ?? 0).toInt()),
      lines: [
        for (final raw in (d['lines'] as List? ?? const []))
          BillCopyLine(
            (raw as Map)['name'] as String? ?? '',
            (raw['qty'] as num? ?? 1).toInt(),
            (raw['price'] as num? ?? 0).toDouble(),
            isVeg: raw['isVeg'] as bool? ?? true,
          ),
      ],
      bill: BillSummary(
        subtotal: n('subtotal'),
        discount: n('discount'),
        cgst: n('cgst'),
        sgst: n('sgst'),
        roundOff: n('roundOff'),
        total: n('total'),
      ),
      paymentMode: PaymentMode.values
          .where((m) => m.name == d['paymentMode'])
          .firstOrNull,
      discountLabel: d['discountLabel'] as String? ?? '',
      customerName: d['customerName'] as String?,
      cancelled: d['cancelled'] as bool? ?? false,
    );
  }
}
