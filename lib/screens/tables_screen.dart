import 'package:flutter/material.dart';

import '../models.dart';
import '../state/pos_store.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'order_screen.dart';

/// Floor view: every table grouped by area, showing whether it is free or
/// running (has an open bill). Tapping a table opens its billing screen.
class TablesScreen extends StatelessWidget {
  const TablesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    final areas = <String, List<RestaurantTable>>{};
    for (final t in store.tables) {
      areas.putIfAbsent(t.area, () => []).add(t);
    }
    final running = store.tables.where((t) => store.isOccupied(t.id)).toList();
    final runningTotal = running.fold<double>(
        0, (s, t) => s + store.billFor(t.id).total);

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
