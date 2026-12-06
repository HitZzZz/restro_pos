import 'package:flutter/material.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter_test/flutter_test.dart';
import 'package:restro_pos/export/receipt_pdf.dart';
import 'package:restro_pos/export/report_export.dart';
import 'package:restro_pos/screens/public_bill_screen.dart';
import 'package:restro_pos/widgets/bill_actions.dart';
import 'package:restro_pos/data/sample_data.dart';
import 'package:restro_pos/main.dart';
import 'package:restro_pos/models.dart';
import 'package:restro_pos/data/pos_backend.dart';
import 'package:restro_pos/state/pos_store.dart';
import 'package:restro_pos/state/sales_report.dart';
import 'package:restro_pos/utils/format.dart';
import 'package:restro_pos/state/session.dart';

void main() {
  group('BillSummary', () {
    test('adds 5% GST split as CGST/SGST and rounds to the rupee', () {
      final bill = BillSummary.of([
        CartLine(sampleMenu.firstWhere((m) => m.name == 'Butter Naan'),
            qty: 3), // 180
        CartLine(sampleMenu.firstWhere((m) => m.name == 'Masala Chaas')), // 60
        CartLine(sampleMenu.firstWhere((m) => m.name == 'Tandoori Roti'),
            qty: 1), // 30
      ]);
      expect(bill.subtotal, 270);
      expect(bill.cgst, closeTo(6.75, 1e-9));
      expect(bill.sgst, closeTo(6.75, 1e-9));
      expect(bill.total, 284); // 283.50 rounds up
      expect(bill.roundOff, closeTo(0.5, 1e-9));
    });
  });

  group('PosStore', () {
    late PosStore store;
    final paneer = sampleMenu.first;

    setUp(() => store = PosStore(MemoryBackend()));

    test('adding the same item twice increases quantity', () {
      store.addItem('T1', paneer);
      store.addItem('T1', paneer);
      expect(store.qtyOf('T1', paneer.id), 2);
      expect(store.isOccupied('T1'), isTrue);
      expect(store.isOccupied('T2'), isFalse);
    });

    test('KOT sends only pending items', () {
      store.addItem('T1', paneer);
      expect(store.sendKot('T1'), 1);
      expect(store.sendKot('T1'), isNull);
      store.addItem('T1', paneer);
      expect(store.linesFor('T1').single.pendingKot, 1);
      expect(store.sendKot('T1'), 2);
    });

    test('settling records the order and frees the table', () {
      store.addItem('T1', paneer);
      final order = store.settle('T1', PaymentMode.upi, label: 'Table T1');
      expect(order, isNotNull);
      expect(order!.bill.total, 252);
      expect(store.isOccupied('T1'), isFalse);
      expect(store.totalSales, 252);
      expect(store.salesByMode[PaymentMode.upi], 252);
      expect(store.topItems().single.key, paneer.name);
    });

    test('setting quantity to zero removes the line', () {
      store.addItem('T1', paneer);
      store.setQty('T1', paneer.id, 0);
      expect(store.linesFor('T1'), isEmpty);
    });

    test('changes are passed to the backend', () {
      final backend = _RecordingBackend();
      final s = PosStore(backend);
      s.addItem('T1', paneer);
      s.addItem('T1', paneer);
      expect(backend.saved['T1'], 2);
      s.setQty('T1', paneer.id, 0);
      expect(backend.deleted, ['T1']);

      s.addItem('T2', paneer);
      s.settle('T2', PaymentMode.cash, label: 'Table T2');
      s.addItem('T3', paneer);
      s.settle('T3', PaymentMode.card, label: 'Table T3');
      expect(backend.orders.map((o) => o.number), [1, 2]);
    });

    test('bill numbers continue from orders loaded from the backend', () {
      store.applyOrders([
        Order(
          id: 'x',
          number: 7,
          label: 'Table T5',
          lines: const [],
          bill: BillSummary.of(const []),
          paymentMode: PaymentMode.cash,
          time: DateTime.now(),
        ),
      ]);
      store.addItem('T1', paneer);
      expect(store.settle('T1', PaymentMode.upi, label: 'Table T1')!.number, 8);
    });
  });

  group('Customers', () {
    late PosStore store;
    final paneer = sampleMenu.first;

    setUp(() => store = PosStore(MemoryBackend()));

    test('settling a bill with a customer updates their visits and spend',
        () async {
      final asha = store.addCustomer(name: 'Asha', phone: '98765 43210');
      store.addItem('T1', paneer);
      store.setTicketCustomer('T1', asha);
      final order = store.settle('T1', PaymentMode.cash, label: 'Table T1')!;

      expect(order.customerName, 'Asha');
      final updated = store.customerById(asha.id)!;
      expect(updated.visits, 1);
      expect(updated.totalSpent, 252);
      expect(updated.lastVisit, isNotNull);
      expect((await store.ordersForCustomer(asha.id)).single.id, order.id);
    });

    test('search matches name or phone digits', () {
      const c = Customer(id: '1', name: 'Ravi Kumar', phone: '+91 98765-43210');
      expect(c.matches('ravi'), isTrue);
      expect(c.matches('9876543'), isTrue);
      expect(c.matches('priya'), isFalse);
    });

    test('duplicate phone numbers are detected', () {
      final a = store.addCustomer(name: 'A', phone: '98765 43210');
      expect(store.customerWithPhone('9876543210')?.id, a.id);
      expect(store.customerWithPhone('9876543210', exceptId: a.id), isNull);
    });
  });

  group('Manage', () {
    late PosStore store;

    setUp(() => store = PosStore(MemoryBackend()));

    test('adding tables continues the numbering', () {
      final added = store.addTables(count: 3, prefix: 'T', area: 'AC Hall');
      expect(added.map((t) => t.name), ['T9', 'T10', 'T11']);
      expect(store.tables.length, 15);
    });

    test('a table with an open order cannot be removed', () {
      store.addItem('T1', sampleMenu.first);
      expect(store.deleteTable('T1'), isFalse);
      expect(store.deleteTable('T2'), isTrue);
      expect(store.tables.any((t) => t.id == 'T2'), isFalse);
    });

    test('menu items can be added, edited and removed', () {
      final item = store.addMenuItem(
          name: 'Masala Dosa', category: 'South Indian', price: 150);
      expect(store.categories, contains('South Indian'));
      store.updateMenuItem(item.copyWith(price: 170));
      expect(store.menu.firstWhere((m) => m.id == item.id).price, 170);
      store.deleteMenuItem(item.id);
      expect(store.menu.any((m) => m.id == item.id), isFalse);
    });
  });

  group('Categories', () {
    late PosStore store;

    setUp(() => store = PosStore(MemoryBackend()));

    test('start with the categories of the sample menu, in order', () {
      expect(store.categories.first, 'Starters');
      expect(store.categoryList.length, store.categories.length);
    });

    test('renaming a category moves its items', () {
      final starters =
          store.categoryList.firstWhere((c) => c.name == 'Starters');
      expect(store.renameCategory(starters.id, 'Appetizers'), isTrue);
      expect(store.itemsIn('Starters'), isEmpty);
      expect(store.itemsIn('Appetizers').length, 4);
      // Can't take a name another category already has.
      expect(store.renameCategory(starters.id, 'Breads'), isFalse);
    });

    test('deleting a category can move its items elsewhere', () {
      final desserts =
          store.categoryList.firstWhere((c) => c.name == 'Desserts');
      store.deleteCategory(desserts.id, moveItemsTo: 'Beverages');
      expect(store.categories, isNot(contains('Desserts')));
      expect(store.itemsIn('Beverages').length, 7);
    });

    test('deleting a category without a target removes its items', () {
      final total = store.menu.length;
      final breads = store.categoryList.firstWhere((c) => c.name == 'Breads');
      store.deleteCategory(breads.id);
      expect(store.menu.length, total - 4);
    });

    test('categories can be reordered and added', () {
      final second = store.categoryList[1];
      store.moveCategory(second.id, -1);
      expect(store.categoryList.first.id, second.id);
      final c = store.addCategory('Chinese');
      expect(store.categories.last, 'Chinese');
      expect(store.addCategory('chinese').id, c.id); // no duplicates
    });

    test('items whose category has no record get one', () {
      final s = PosStore(MemoryBackend(menu: const [
        MenuItem(id: 'a', name: 'Idli', category: 'Breakfast', price: 60),
      ]));
      s.applyCategories(const []);
      expect(s.categoryList.single.name, 'Breakfast');
    });
  });

  group('Discounts', () {
    final paneer = sampleMenu.first; // ₹240

    test('percent discount comes off before GST', () {
      final bill = BillSummary.of([CartLine(paneer, qty: 2)],
          discount: const Discount(DiscountType.percent, 10));
      expect(bill.subtotal, 480);
      expect(bill.discount, 48);
      expect(bill.taxable, 432);
      expect(bill.tax, closeTo(21.6, 1e-9));
      expect(bill.total, 454); // 453.60 rounds up
    });

    test('flat discount never exceeds the subtotal', () {
      final bill = BillSummary.of([CartLine(paneer)],
          discount: const Discount(DiscountType.flat, 500));
      expect(bill.discount, 240);
      expect(bill.total, 0);
    });

    test('a ticket discount is kept on the settled order', () {
      final store = PosStore(MemoryBackend());
      store.addItem('T1', paneer);
      store.setTicketDiscount(
          'T1', const Discount(DiscountType.flat, 40, reason: 'Staff'));
      expect(store.billFor('T1').total, 210); // (240-40) * 1.05
      final order = store.settle('T1', PaymentMode.cash, label: 'Table T1')!;
      expect(order.bill.discount, 40);
      expect(order.discount?.reason, 'Staff');

      // Removing works, and an empty ticket can't take a discount.
      store.addItem('T2', paneer);
      store.setTicketDiscount('T2', const Discount(DiscountType.percent, 5));
      store.setTicketDiscount('T2', null);
      expect(store.discountOf('T2'), isNull);
      store.setTicketDiscount('T3', const Discount(DiscountType.percent, 5));
      expect(store.discountOf('T3'), isNull);
    });
  });

  group('Online bills and cancelling', () {
    test('settling saves an online copy with the restaurant details', () {
      final backend = MemoryBackend(
          profile: const RestaurantProfile(
              name: 'Shubham', gstin: '22AAAAA0000A1Z5'));
      final store = PosStore(backend);
      store.addItem('T1', sampleMenu.first);
      final order = store.settle('T1', PaymentMode.upi, label: 'Table T1')!;
      expect(order.publicId, isNotNull);
      final copy = backend.publicBills[order.publicId]!;
      expect(copy.restaurant.gstin, '22AAAAA0000A1Z5');
      expect(copy.bill.total, 252);

      // Survives a round trip through storage.
      final back = BillCopy.fromMap(copy.toMap());
      expect(back.number, order.number);
      expect(back.lines.single.name, sampleMenu.first.name);
      expect(back.paymentMode, PaymentMode.upi);
      expect(back.restaurant.name, 'Shubham');
    });

    test('with sending turned off, bills get no online copy', () {
      final backend = MemoryBackend();
      final store = PosStore(backend);
      store.updateProfile(store.profile.copyWith(sendBills: false));
      store.addItem('T1', sampleMenu.first);
      final order = store.settle('T1', PaymentMode.cash, label: 'Table T1')!;
      expect(order.publicId, isNull);
      expect(backend.publicBills, isEmpty);

      // The setting is stored, and older restaurants default to on.
      expect(
          RestaurantProfile.fromMap(store.profile.toMap()).sendBills, isFalse);
      expect(RestaurantProfile.fromMap({'name': 'Old'}).sendBills, isTrue);
    });

    test('a cancelled bill leaves sales and the customer total', () {
      final store = PosStore(MemoryBackend());
      final c = store.addCustomer(name: 'Ravi', phone: '9000000001');
      store.addItem('T1', sampleMenu.first);
      store.setTicketCustomer('T1', c);
      final order = store.settle('T1', PaymentMode.cash, label: 'Table T1')!;
      store.addItem('T2', sampleMenu.first);
      store.settle('T2', PaymentMode.cash, label: 'Table T2');
      expect(store.totalSales, 504);

      final version = store.ordersVersion;
      final voided = store.voidOrder(order, 'Wrong order');
      expect(voided.voided, isTrue);
      expect(store.totalSales, 252);
      expect(store.customerById(c.id)!.visits, 0);
      expect(store.ordersVersion, version + 1);

      final r = SalesReport(store.orders, range: DateRangeChoice.today());
      expect(r.bills, 1);
      expect(r.cancelled.single.voidReason, 'Wrong order');
      expect(r.cancelledAmount, 252);
      expect(store.billCopyOf(voided).cancelled, isTrue);
    });

    test('WhatsApp numbers and message', () {
      expect(whatsAppNumber('98765 43210'), '919876543210');
      expect(whatsAppNumber('09876543210'), '919876543210');
      expect(whatsAppNumber('+91 98765-43210'), '919876543210');
      expect(whatsAppNumber('123'), isNull);

      final store = PosStore(MemoryBackend());
      store.addItem('T1', sampleMenu.first);
      final order = store.settle('T1', PaymentMode.upi, label: 'Table T1')!;
      final msg =
          billMessage(store.billCopyOf(order), link: billLink(order.publicId!));
      expect(msg, contains('Demo Restaurant'));
      expect(msg, contains('₹252.00'));
      expect(msg, contains('$appBaseUrl/b/${order.publicId}'));
    });

    test('receipt and KOT render as PDF', () async {
      final store = PosStore(MemoryBackend());
      store.addItem('T1', sampleMenu.first);
      store.setTicketDiscount('T1', const Discount(DiscountType.percent, 10));
      final pre = store.preBillOf('T1', label: 'Table T1');
      expect(pre.isSettled, isFalse);
      final order = store.settle('T1', PaymentMode.cash, label: 'Table T1')!;
      for (final bytes in [
        await buildReceiptPdf(pre),
        await buildReceiptPdf(store.billCopyOf(order)),
        await buildKotPdf(
            label: 'Table T1', kotNumber: 1, items: [('Paneer Tikka', 2)]),
      ]) {
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });
  });

  testWidgets('public bill page shows the bill', (tester) async {
    final store = PosStore(MemoryBackend(
        profile:
            const RestaurantProfile(name: 'Shubham', footer: 'Visit again')));
    store.addItem('T1', sampleMenu.first);
    final order = store.settle('T1', PaymentMode.upi, label: 'Table T1')!;
    final copy = store.billCopyOf(order);

    await tester.pumpWidget(PublicBillApp(load: () async => copy));
    await tester.pumpAndSettle();
    expect(find.text('Shubham'), findsOneWidget);
    expect(find.text('Paneer Tikka'), findsOneWidget);
    expect(find.text('₹252.00'), findsOneWidget);
    expect(find.text('Paid by UPI'), findsOneWidget);
    expect(find.text('Visit again'), findsOneWidget);

    await tester
        .pumpWidget(PublicBillApp(key: UniqueKey(), load: () async => null));
    await tester.pumpAndSettle();
    expect(find.text('This bill link is not valid.'), findsOneWidget);
  });

  test('rupees use Indian digit grouping', () {
    expect(rupees(950), '₹950.00');
    expect(rupees(1234.5), '₹1,234.50');
    expect(rupees(352186), '₹3,52,186.00');
    expect(rupees(12345678.9), '₹1,23,45,678.90');
    expect(rupees(-0.4), '-₹0.40');
  });

  test('reports export to Excel and PDF', () async {
    final past = samplePastOrders(days: 10);
    final range = DateRangeChoice.lastDays(7);
    final report = SalesReport(
        past.where((o) => !o.time.isBefore(range.start)).toList(),
        range: range);

    final xlsx = buildReportExcel(report, restaurant: 'Demo');
    final book = Excel.decodeBytes(xlsx);
    expect(
        book.tables.keys,
        containsAll(
            ['Summary', 'Daily sales', 'Items', 'Categories', 'Bills']));
    expect(book.tables.keys, isNot(contains('Sheet1')));
    // Header row + one row per bill.
    expect(book.tables['Bills']!.maxRows, report.bills + 1);
    expect(book.tables['Daily sales']!.maxRows, 7 + 1);

    final pdf = await buildReportPdf(report, restaurant: 'Demo');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(reportFileName(range, 'xlsx'), startsWith('sales-report_'));
  });

  group('Reports', () {
    test('date range presets', () {
      final week = DateRangeChoice.lastDays(7);
      expect(week.days, 7);
      expect(DateRangeChoice.today().days, 1);
      final y = DateRangeChoice.yesterday();
      expect(y.end, DateRangeChoice.today().start);
      final c =
          DateRangeChoice.custom(DateTime(2026, 3, 1), DateTime(2026, 3, 31));
      expect(c.days, 31);
      expect(c.lastDay, DateTime(2026, 3, 31));
    });

    test('bills from earlier days are loaded for a range', () async {
      final past = samplePastOrders(days: 10);
      final store = PosStore(MemoryBackend(pastOrders: past));
      store.addItem('T1', sampleMenu.first);
      store.settle('T1', PaymentMode.upi, label: 'Table T1');

      final week = DateRangeChoice.lastDays(7);
      final orders = await store.ordersBetween(week.start, week.end);
      final expectedPast =
          past.where((o) => !o.time.isBefore(week.start)).length;
      expect(orders.length, expectedPast + 1); // + today's bill
      expect(
          (await store.ordersBetween(DateRangeChoice.yesterday().start,
                  DateRangeChoice.yesterday().end))
              .every((o) => o.day == DateRangeChoice.yesterday().start),
          isTrue);
    });

    test('report totals add up', () {
      final store = PosStore(MemoryBackend());
      final asha = store.addCustomer(name: 'Asha', phone: '9000000001');
      store.addItem('T1', sampleMenu.first); // Paneer Tikka 240, Starters
      store.setTicketCustomer('T1', asha);
      store.setTicketDiscount('T1', const Discount(DiscountType.percent, 10));
      store.settle('T1', PaymentMode.cash, label: 'Table T1');
      store.addItem(takeawayTicket, sampleMenu.first);
      store.settle(takeawayTicket, PaymentMode.upi, label: 'Takeaway');

      final r = SalesReport(store.orders, range: DateRangeChoice.today());
      expect(r.bills, 2);
      expect(r.grossSales, 480);
      expect(r.discounts, 24);
      expect(r.netSales, 456);
      expect(r.totalCollected, 227 + 252); // 226.80 rounds to 227
      expect(r.byMode[PaymentMode.cash], 227);
      expect(r.takeawayBills, 1);
      expect(r.dineInBills, 1);
      expect(r.items.single.qty, 2);
      expect(r.categories.single.amount, closeTo(456, 1e-9));
      expect(r.topCustomers.single.name, 'Asha');
      expect(r.discountedBills, 1);
      expect(r.byDay.length, 1);
    });
  });

  test('a customer can be added to a bill before any items', () {
    final store = PosStore(MemoryBackend());
    final c = store.addCustomer(name: 'Ravi', phone: '9000000001');
    store.setTicketCustomer('T3', c);
    expect(store.customerOf('T3').$2, 'Ravi');
    expect(store.isOccupied('T3'), isFalse);
    store.setTicketCustomer('T3', null);
    expect(store.customerOf('T3').$1, isNull);
  });

  testWidgets('take an order, add a customer by mobile, settle by UPI',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = LocalSession();
    final store = session.store;
    await tester.pumpWidget(RestroPosApp(session: session));

    await tester.tap(find.text('T1'));
    await tester.pumpAndSettle();
    expect(find.text('Table T1'), findsOneWidget);

    await tester.tap(find.text('Paneer Tikka'));
    await tester.pump();
    expect(find.text('₹252.00'), findsOneWidget);
    expect(find.text('1 item · incl. GST'), findsOneWidget);

    await tester.tap(find.text('View bill'));
    await tester.pumpAndSettle();

    // Type a new customer's mobile and name right on the bill.
    await tester.enterText(
        find.widgetWithText(TextField, 'Mobile number'), '9876543210');
    await tester.enterText(
        find.widgetWithText(TextField, 'Customer name'), 'Asha');
    await tester.pump();

    await tester.tap(find.text('UPI'));
    await tester.pump();
    await tester.tap(find.text('Settle ₹252.00'));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget); // back on tables
    final order = store.orders.single;
    expect(order.paymentMode, PaymentMode.upi);
    expect(order.customerName, 'Asha');
    expect(store.customers.single.phone, '9876543210');
    expect(store.customers.single.visits, 1);
    expect(store.isOccupied('T1'), isFalse);
  });

  testWidgets('bill sending can be turned off in Bill details', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = LocalSession();
    final store = session.store;
    await tester.pumpWidget(RestroPosApp(session: session));

    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bill details'));
    await tester.pumpAndSettle();
    expect(store.profile.sendBills, isTrue);
    await tester.tap(find.text('Send bills to customers'));
    await tester.pumpAndSettle();
    expect(store.profile.sendBills, isFalse);
    expect(find.textContaining('Bill sending turned off'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the note go
    await tester.pumpAndSettle();

    // Settling now shows a short note with Print, not the send options.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Tables')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('T1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paneer Tikka'));
    await tester.pump();
    await tester.tap(find.textContaining(RegExp(r'^Settle')).last);
    await tester.pumpAndSettle();
    expect(store.orders.single.publicId, isNull);
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('Bill #1 settled · ₹252.00'), findsOneWidget);
    expect(find.text('PRINT'), findsOneWidget);
  });

  testWidgets('phone layout: More tab, table filter and ADD stepper',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = LocalSession();
    final store = session.store;
    await tester.pumpWidget(RestroPosApp(session: session));

    // Five labelled tabs; Customers and Manage sit under More.
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text("Today's sales"), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Bill details'), findsOneWidget);
    await tester.tap(find.text('Customers'));
    await tester.pumpAndSettle();
    expect(find.text('Add customer'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Order with the ADD button and − / + stepper.
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('Tables')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('T1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ADD').first);
    await tester.pump();
    await tester.tap(find.byTooltip('One more'));
    await tester.pump();
    expect(store.linesFor('T1').single.qty, 2);
    await tester.tap(find.byTooltip('One less'));
    await tester.pump();
    expect(store.linesFor('T1').single.qty, 1);
    expect(find.text('1 item · incl. GST'), findsOneWidget);

    // Back on the floor, the Running filter shows only T1.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Running  1'));
    await tester.pumpAndSettle();
    expect(find.text('T1'), findsOneWidget);
    expect(find.text('T2'), findsNothing);
  });

  testWidgets('existing customer is found by mobile number on the bill',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = LocalSession();
    final store = session.store;
    store.addCustomer(name: 'Priya Shah', phone: '98111 22233');
    await tester.pumpWidget(RestroPosApp(session: session));

    await tester.tap(find.text('T2'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Mobile number'), '98111');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Priya Shah'));
    await tester.pumpAndSettle();

    expect(store.customerOf('T2').$2, 'Priya Shah');
    expect(store.customers.length, 1); // no duplicate created
  });

  for (final size in const [Size(400, 850), Size(1400, 900)]) {
    testWidgets('reports and orders filter by date (${size.width}px)',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final session = LocalSession(
          backend: MemoryBackend(pastOrders: samplePastOrders(days: 40)));
      await tester.pumpWidget(RestroPosApp(session: session));

      await tester.tap(find.byIcon(Icons.bar_chart_outlined));
      await tester.pumpAndSettle();
      expect(find.text('No bills in these dates'), findsOneWidget);

      Future<void> tapChip(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tapChip('Last 30 days');
      expect(find.text('Sales by day'), findsOneWidget);
      expect(find.text('Avg bill value'), findsOneWidget);
      await tapChip('Yesterday');
      expect(find.text('Sales by hour'), findsOneWidget);
      // Scroll through the whole report so every section is built.
      await tester.scrollUntilVisible(find.text('Discounts').last, 300,
          scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();

      await tester.tap(find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is NavigationBar || w is NavigationRail),
          matching: find.byIcon(Icons.receipt_long_outlined)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Last 7 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 7 days'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bill #'), findsWidgets);
      await tester.tap(find.text('UPI'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bill #'), findsWidgets);
    });
  }
}

class _RecordingBackend extends MemoryBackend {
  final saved = <String, int>{};
  final deleted = <String>[];
  final orders = <Order>[];

  @override
  void saveTicket(String ticketId, Ticket ticket) =>
      saved[ticketId] = ticket.lines.fold(0, (s, l) => s + l.qty);
  @override
  void deleteTicket(String ticketId) => deleted.add(ticketId);
  @override
  void saveOrder(Order order,
          {required String ticketId, BillCopy? publicCopy}) =>
      orders.add(order);
}
