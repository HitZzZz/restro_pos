import 'package:flutter/material.dart';

import '../state/pos_store.dart';
import 'customers_screen.dart';
import 'manage_screen.dart';
import 'more_screen.dart';
import 'order_screen.dart';
import 'orders_screen.dart';
import 'reports_screen.dart';
import 'tables_screen.dart';

/// Top-level navigation: a side rail on wide screens (web/tablet), a bottom
/// bar on phones.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _destinations = [
    (
      icon: Icons.table_restaurant_outlined,
      selected: Icons.table_restaurant,
      label: 'Tables'
    ),
    (
      icon: Icons.takeout_dining_outlined,
      selected: Icons.takeout_dining,
      label: 'Takeaway'
    ),
    (
      icon: Icons.receipt_long_outlined,
      selected: Icons.receipt_long,
      label: 'Orders'
    ),
    (icon: Icons.people_outline, selected: Icons.people, label: 'Customers'),
    (
      icon: Icons.bar_chart_outlined,
      selected: Icons.bar_chart,
      label: 'Reports'
    ),
    (icon: Icons.tune_outlined, selected: Icons.tune, label: 'Manage'),
  ];

  static const _pages = [
    TablesScreen(),
    OrderScreen(ticketId: takeawayTicket, title: 'Takeaway'),
    OrdersScreen(),
    CustomersScreen(),
    ReportsScreen(),
    ManageScreen(),
  ];

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    if (PosScope.of(context).loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (MediaQuery.sizeOf(context).width >= 800) {
      final body = IndexedStack(index: _index, children: _pages);
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    Icon(Icons.restaurant_menu,
                        size: 32, color: Theme.of(context).colorScheme.primary),
                    const Text('RestroPOS'),
                  ],
                ),
              ),
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selected),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    // Phones: five labelled tabs; Customers and Manage live under More.
    return Scaffold(
      body: IndexedStack(index: _phoneIndex, children: _phonePages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _phoneIndex,
        onDestinationSelected: (i) => setState(() => _phoneIndex = i),
        destinations: [
          for (final d in _phoneDestinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selected),
              label: d.label,
            ),
        ],
      ),
    );
  }

  int _phoneIndex = 0;

  static final _phoneDestinations = [
    _destinations[0],
    _destinations[1],
    _destinations[2],
    _destinations[4],
    (icon: Icons.menu, selected: Icons.menu_open, label: 'More'),
  ];

  static const _phonePages = [
    TablesScreen(),
    OrderScreen(ticketId: takeawayTicket, title: 'Takeaway'),
    OrdersScreen(),
    ReportsScreen(),
    MoreScreen(),
  ];
}
