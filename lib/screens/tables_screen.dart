import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'order_screen.dart';

/// Floor view: every table grouped by area, showing whether it is free or
/// running (has an open bill). Tapping a table opens its billing screen.
class TablesScreen extends StatefulWidget {
  const TablesScreen({super.key});

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

enum _TableFilter { all, running, free }

class _TablesScreenState extends State<TablesScreen> {
  _TableFilter _filter = _TableFilter.all;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    final running = store.tables.where((t) => store.isOccupied(t.id)).toList();
    final runningTotal =
        running.fold<double>(0, (s, t) => s + store.billFor(t.id).total);

    if (MediaQuery.sizeOf(context).width < 600) {
      return _buildPhone(context, running.length, runningTotal);
    }

    final areas = <String, List<RestaurantTable>>{};
    for (final t in store.tables) {
      areas.putIfAbsent(t.area, () => []).add(t);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(store.profile.name.isNotEmpty
            ? store.profile.name
            : session.restaurantName ?? 'Tables'),
        actions: const [
          ThemeToggleButton(),
          _AccountMenu(),
          SizedBox(width: 8)
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Legend(AppTheme.free, 'Free',
                      store.tables.length - running.length),
                  _Legend(AppTheme.running, 'Running', running.length),
                  if (running.isNotEmpty)
                    Text('Running bills ${rupees(runningTotal)}',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          for (final entry in areas.entries) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
              sliver: SliverToBoxAdapter(
                child: Text(entry.key,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 170,
                  mainAxisExtent: 116,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: entry.value.length,
                itemBuilder: (context, i) => _TableCard(table: entry.value[i]),
              ),
            ),
          ],
          if (store.tables.isEmpty)
            const SliverFillRemaining(
              child: Center(child: Text('No tables yet. Add them in Manage.')),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  /// Phone layout: today's numbers on top, a filter, and three compact
  /// table cards per row.
  Widget _buildPhone(
      BuildContext context, int runningCount, double runningTotal) {
    final store = PosScope.of(context);
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = store.profile.name.isNotEmpty
        ? store.profile.name
        : session.restaurantName ?? 'Tables';
    final freeCount = store.tables.length - runningCount;

    bool shown(RestaurantTable t) => switch (_filter) {
          _TableFilter.all => true,
          _TableFilter.running => store.isOccupied(t.id),
          _TableFilter.free => !store.isOccupied(t.id),
        };
    final areas = <String, List<RestaurantTable>>{};
    for (final t in store.tables.where(shown)) {
      areas.putIfAbsent(t.area, () => []).add(t);
    }

    Widget chip(_TableFilter f, String label, int count) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text('$label  $count'),
            selected: _filter == f,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: _filter == f ? scheme.onPrimary : null,
            ),
            onSelected: (_) => setState(() => _filter = f),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text(longDate(DateTime.now()),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
        actions: const [
          ThemeToggleButton(),
          _AccountMenu(),
          SizedBox(width: 4)
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(
              child: _TodayCard(
                sales: store.totalSales,
                bills: store.orders.where((o) => !o.voided).length,
                running: runningCount,
                runningTotal: runningTotal,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                children: [
                  chip(_TableFilter.all, 'All', store.tables.length),
                  chip(_TableFilter.running, 'Running', runningCount),
                  chip(_TableFilter.free, 'Free', freeCount),
                ],
              ),
            ),
          ),
          for (final entry in areas.entries) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Text(entry.key,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    Text('${entry.value.length}',
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 130,
                  mainAxisExtent: 100,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: entry.value.length,
                itemBuilder: (context, i) =>
                    _PhoneTableCard(table: entry.value[i]),
              ),
            ),
          ],
          if (store.tables.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('No tables yet. Add them in More.')),
            )
          else if (areas.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(_filter == _TableFilter.running
                    ? 'No running tables'
                    : 'No free tables'),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

/// Today's sales and running tables, at the top of the phone floor view.
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.sales,
    required this.bills,
    required this.running,
    required this.runningTotal,
  });

  final double sales;
  final int bills;
  final int running;
  final double runningTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final label = theme.textTheme.labelMedium
        ?.copyWith(color: on.withOpacity(0.85), fontWeight: FontWeight.w500);
    final big = theme.textTheme.headlineSmall
        ?.copyWith(color: on, fontWeight: FontWeight.w800);
    final small =
        theme.textTheme.bodySmall?.copyWith(color: on.withOpacity(0.85));

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            Color.lerp(scheme.primary, Colors.black, 0.25)!
          ],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's sales", style: label),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(rupees(sales), style: big),
                ),
                Text('$bills bill${bills == 1 ? '' : 's'}', style: small),
              ],
            ),
          ),
          Container(
              width: 1,
              height: 56,
              color: on.withOpacity(0.25),
              margin: const EdgeInsets.symmetric(horizontal: 16)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Running', style: label),
                const SizedBox(height: 4),
                Text('$running table${running == 1 ? '' : 's'}',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(color: on, fontWeight: FontWeight.w800)),
                Text(rupees(runningTotal), style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact, rounded table card for phones.
class _PhoneTableCard extends StatelessWidget {
  const _PhoneTableCard({required this.table});

  final RestaurantTable table;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lines = store.linesFor(table.id);
    final busy = lines.isNotEmpty;
    final status = busy ? AppTheme.running : AppTheme.free;
    final (_, customer) = store.customerOf(table.id);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: busy
          ? status.withOpacity(isDark ? 0.18 : 0.10)
          : (isDark ? scheme.surfaceContainer : Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: busy ? status.withOpacity(0.7) : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => OrderScreen(
            ticketId: table.id,
            title: 'Table ${table.name}',
            popOnSettle: true,
          ),
        )),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(table.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration:
                        BoxDecoration(color: status, shape: BoxShape.circle),
                  ),
                ],
              ),
              const Spacer(),
              if (busy) ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(rupees(store.billFor(table.id).total),
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Text(
                  customer ??
                      '${lines.fold<int>(0, (s, l) => s + l.qty)} items',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ] else
                Row(
                  children: [
                    Icon(Icons.event_seat_outlined,
                        size: 14, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 3),
                    Text('${table.seats}',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    const Spacer(),
                    Flexible(
                      child: Text(customer == null ? 'Free' : 'Reserved',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: AppTheme.free,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label, this.count);

  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 6),
          Text('$label ($count)'),
        ],
      );
}

/// Signed-in account, theme choice and sign out.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final theme = ThemeScope.of(context);
    PopupMenuItem<void> themeItem(
            ThemeMode mode, IconData icon, String label) =>
        PopupMenuItem(
          onTap: () => theme.setMode(mode),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon),
            title: Text(label),
            trailing: theme.mode == mode ? const Icon(Icons.check) : null,
          ),
        );
    return PopupMenuButton<void>(
      tooltip: 'Account',
      icon: const Icon(Icons.account_circle_outlined),
      itemBuilder: (context) => [
        PopupMenuItem(enabled: false, child: Text(session.email ?? '')),
        const PopupMenuDivider(),
        themeItem(ThemeMode.light, Icons.light_mode_outlined, 'Light'),
        themeItem(ThemeMode.dark, Icons.dark_mode_outlined, 'Dark'),
        themeItem(
            ThemeMode.system, Icons.brightness_auto_outlined, 'Same as device'),
        const PopupMenuDivider(),
        PopupMenuItem(
          onTap: session.signOut,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Sign out'),
          ),
        ),
      ],
    );
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard({required this.table});

  final RestaurantTable table;

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lines = store.linesFor(table.id);
    final busy = lines.isNotEmpty;
    final status = busy ? AppTheme.running : AppTheme.free;
    final (_, customer) = store.customerOf(table.id);
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return Card(
      clipBehavior: Clip.antiAlias,
      color: busy ? status.withOpacity(0.12) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: busy ? status : scheme.outlineVariant,
            width: busy ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => OrderScreen(
            ticketId: table.id,
            title: 'Table ${table.name}',
            popOnSettle: true,
          ),
        )),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 4, color: status),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(table.name,
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Icon(Icons.event_seat_outlined,
                            size: 15, color: scheme.onSurfaceVariant),
                        Text(' ${table.seats}', style: muted),
                      ],
                    ),
                    const Spacer(),
                    if (busy) ...[
                      Text(rupees(store.billFor(table.id).total),
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(
                        [
                          '${lines.fold<int>(0, (s, l) => s + l.qty)} items',
                          if (customer != null) customer,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ] else
                      Text(customer == null ? 'Free' : 'Reserved · $customer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppTheme.free,
                              fontWeight: FontWeight.w600)),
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
