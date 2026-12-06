import 'dart:math';

import '../models.dart';

const sampleMenu = <MenuItem>[
  MenuItem(id: 's1', name: 'Paneer Tikka', category: 'Starters', price: 240),
  MenuItem(id: 's2', name: 'Veg Spring Roll', category: 'Starters', price: 180),
  MenuItem(
      id: 's3',
      name: 'Chicken 65',
      category: 'Starters',
      price: 260,
      isVeg: false),
  MenuItem(
      id: 's4',
      name: 'Tandoori Chicken (Half)',
      category: 'Starters',
      price: 320,
      isVeg: false),
  MenuItem(id: 'm1', name: 'Dal Makhani', category: 'Main Course', price: 220),
  MenuItem(
      id: 'm2',
      name: 'Paneer Butter Masala',
      category: 'Main Course',
      price: 260),
  MenuItem(id: 'm3', name: 'Kadai Veg', category: 'Main Course', price: 230),
  MenuItem(
      id: 'm4',
      name: 'Butter Chicken',
      category: 'Main Course',
      price: 340,
      isVeg: false),
  MenuItem(
      id: 'm5',
      name: 'Mutton Rogan Josh',
      category: 'Main Course',
      price: 420,
      isVeg: false),
  MenuItem(id: 'b1', name: 'Tandoori Roti', category: 'Breads', price: 30),
  MenuItem(id: 'b2', name: 'Butter Naan', category: 'Breads', price: 60),
  MenuItem(id: 'b3', name: 'Garlic Naan', category: 'Breads', price: 70),
  MenuItem(id: 'b4', name: 'Lachha Paratha', category: 'Breads', price: 65),
  MenuItem(
      id: 'r1', name: 'Jeera Rice', category: 'Rice & Biryani', price: 160),
  MenuItem(
      id: 'r2', name: 'Veg Biryani', category: 'Rice & Biryani', price: 240),
  MenuItem(
      id: 'r3',
      name: 'Chicken Biryani',
      category: 'Rice & Biryani',
      price: 300,
      isVeg: false),
  MenuItem(id: 'd1', name: 'Masala Chaas', category: 'Beverages', price: 60),
  MenuItem(id: 'd2', name: 'Sweet Lassi', category: 'Beverages', price: 80),
  MenuItem(id: 'd3', name: 'Fresh Lime Soda', category: 'Beverages', price: 70),
  MenuItem(id: 'd4', name: 'Cold Coffee', category: 'Beverages', price: 120),
  MenuItem(
      id: 'x1', name: 'Gulab Jamun (2 pc)', category: 'Desserts', price: 90),
  MenuItem(id: 'x2', name: 'Rasmalai', category: 'Desserts', price: 110),
  MenuItem(
      id: 'x3',
      name: 'Brownie with Ice Cream',
      category: 'Desserts',
      price: 160),
];

final sampleTables = <RestaurantTable>[
  for (var i = 1; i <= 8; i++)
    RestaurantTable(
        id: 'T$i', name: 'T$i', area: 'AC Hall', seats: i.isEven ? 4 : 2),
  for (var i = 1; i <= 4; i++)
    RestaurantTable(id: 'O$i', name: 'O$i', area: 'Outdoor', seats: 6),
];

/// Made-up bills for the [days] days before today, so the demo's reports
/// and date filters have something to show. Same result on every run.
List<Order> samplePastOrders({int days = 45}) {
  final rnd = Random(7);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  const names = ['Asha', 'Ravi', 'Priya', 'Karan', 'Neha'];
  final orders = <Order>[];
  for (var d = days; d >= 1; d--) {
    final day = today.subtract(Duration(days: d));
    final weekend = day.weekday >= DateTime.saturday;
    final count = (weekend ? 14 : 8) + rnd.nextInt(6);
    // Busier at lunch (12-15) and dinner (19-23).
    final times = [
      for (var n = 0; n < count; n++)
        day.add(Duration(
            hours: rnd.nextBool() ? 12 + rnd.nextInt(3) : 19 + rnd.nextInt(4),
            minutes: rnd.nextInt(60))),
    ]..sort();
    for (var n = 1; n <= count; n++) {
      final time = times[n - 1];
      final picks = <String, CartLine>{};
      for (var k = 0, items = 2 + rnd.nextInt(4); k < items; k++) {
        final item = sampleMenu[rnd.nextInt(sampleMenu.length)];
        picks.putIfAbsent(item.id, () => CartLine(item, qty: 0)).qty +=
            1 + rnd.nextInt(2);
      }
      final lines = [for (final l in picks.values) l..sentQty = l.qty];
      final discount =
          rnd.nextInt(8) == 0 ? const Discount(DiscountType.percent, 10) : null;
      final takeaway = rnd.nextInt(4) == 0;
      final regular =
          rnd.nextInt(3) == 0 ? names[rnd.nextInt(names.length)] : null;
      orders.add(Order(
        id: 'past-${day.month}-${day.day}-$n',
        number: n,
        label: takeaway ? 'Takeaway' : 'Table T${1 + rnd.nextInt(8)}',
        lines: lines,
        bill: BillSummary.of(lines, discount: discount),
        paymentMode: PaymentMode.values[rnd.nextInt(3)],
        time: time,
        customerId: regular == null ? null : 'demo-$regular',
        customerName: regular,
        discount: discount,
        isTakeaway: takeaway,
      ));
    }
  }
  return orders;
}
