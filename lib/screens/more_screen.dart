import 'package:flutter/material.dart';

import '../state/pos_store.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'customers_screen.dart';
import 'manage_screen.dart';

/// Phone-only "More" tab: the restaurant, the screens that don't fit in the
/// bottom bar, appearance and sign out.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final store = PosScope.of(context);
    final session = SessionScope.of(context);
    final themeController = ThemeScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = store.profile.name.isNotEmpty
        ? store.profile.name
        : session.restaurantName ?? 'Restaurant';
    final bills = store.orders.where((o) => !o.voided).length;

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Restaurant card.
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: Text(
                      name.isEmpty ? 'R' : name.characters.first.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        if ((session.email ?? '').isNotEmpty)
                          Text(session.email!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text(
                            'Today ${rupees(store.totalSales)} · '
                            '$bills bill${bills == 1 ? '' : 's'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const _SectionLabel('Business'),
          _Group(children: [
            _Tile(
              icon: Icons.people_outline,
              title: 'Customers',
              subtitle: '${store.customers.length} saved',
              onTap: () => _push(context, const CustomersScreen()),
            ),
            _Tile(
              icon: Icons.restaurant_menu,
              title: 'Menu items',
              subtitle: '${store.menu.length} items',
              onTap: () => _push(context, const ManageScreen()),
            ),
            _Tile(
              icon: Icons.category_outlined,
              title: 'Categories',
              subtitle: '${store.categories.length} sections',
              onTap: () => _push(context, const ManageScreen(initialTab: 1)),
            ),
            _Tile(
              icon: Icons.table_restaurant_outlined,
              title: 'Tables',
              subtitle: '${store.tables.length} tables',
              onTap: () => _push(context, const ManageScreen(initialTab: 2)),
            ),
            _Tile(
              icon: Icons.storefront_outlined,
              title: 'Bill details',
              subtitle: store.profile.sendBills
                  ? 'GSTIN, address · bill sending on'
                  : 'GSTIN, address · bill sending off',
              onTap: () => _push(context, const ManageScreen(initialTab: 3)),
            ),
          ]),
          const _SectionLabel('Appearance'),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Light')),
              ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Dark')),
              ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('Auto')),
            ],
            selected: {themeController.mode},
            onSelectionChanged: (s) => themeController.setMode(s.first),
          ),
          const SizedBox(height: 24),
          _Group(children: [
            _Tile(
              icon: Icons.logout,
              title: 'Sign out',
              color: scheme.error,
              onTap: session.signOut,
            ),
          ]),
          const SizedBox(height: 16),
          Center(
            child: Text('RestroPOS',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(text.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600)),
    );
  }
}

/// Rows in one rounded card, divided by thin lines.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: 64),
              children[i],
            ],
          ],
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: c.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: c, size: 20),
      ),
      title: Text(title,
          style: TextStyle(
              fontWeight: FontWeight.w600, color: color == null ? null : c)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: color == null
          ? Icon(Icons.chevron_right, color: scheme.onSurfaceVariant)
          : null,
    );
  }
}
