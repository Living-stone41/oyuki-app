import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/json.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import '../shared/account_settings.dart';
import '../shared/order_widgets.dart';
import '../shared/shared_screens.dart';
import 'seller_order_screens.dart';
import 'seller_product_screens.dart';

class SellerShell extends StatefulWidget {
  const SellerShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<SellerShell> createState() => _SellerShellState();
}

class _SellerShellState extends State<SellerShell> {
  late int _index = widget.initialTab.clamp(0, 3).toInt();

  @override
  void didUpdateWidget(SellerShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 3).toInt();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          SellerHomeTab(),
          SellerOrdersTab(),
          SellerProductsTab(),
          SellerSettingsTab(),
        ],
      ),
      bottomNavigationBar: FloatingNavBar(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          NavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Order'),
          NavItem(Icons.restaurant_menu_outlined, Icons.restaurant_menu_rounded, 'Menu'),
          NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- sales maths

/// The numbers on the dashboard and analytics screens. The backend has no
/// stats endpoint yet, so they are worked out from the seller's orders.
/// "Sales" = orders the seller accepted that weren't rejected or cancelled.
class SalesStats {
  SalesStats(this.orders);

  final List<Order> orders;

  static bool isSale(Order o) =>
      o.status == OrderStatuses.accepted ||
      o.status == OrderStatuses.assigned ||
      o.status == OrderStatuses.outForDelivery ||
      o.status == OrderStatuses.delivered;

  Iterable<Order> get sales => orders.where(isSale);

  double get totalSales => sales.fold(0, (sum, o) => sum + o.total);
  int get totalOrders => orders.length;
  int get todaysOrders => orders.where((o) => isToday(o.createdAt)).length;
  double get todaysSales =>
      sales.where((o) => isToday(o.createdAt)).fold(0, (sum, o) => sum + o.total);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Sales per day for the last [days] days, oldest first.
  List<(DateTime, double)> daily(int days) {
    final today = _day(DateTime.now());
    final totals = <DateTime, double>{
      for (var i = days - 1; i >= 0; i--) today.subtract(Duration(days: i)): 0,
    };
    for (final o in sales) {
      final created = o.createdAt;
      if (created == null) continue;
      final day = _day(created);
      if (totals.containsKey(day)) totals[day] = totals[day]! + o.total;
    }
    return totals.entries.map((e) => (e.key, e.value)).toList();
  }

  /// % change of the last [days] days against the [days] before them.
  /// null when there's nothing to compare against.
  double? growth(int days) {
    final today = _day(DateTime.now());
    final startCurrent = today.subtract(Duration(days: days - 1));
    final startPrevious = startCurrent.subtract(Duration(days: days));
    double current = 0, previous = 0;
    for (final o in sales) {
      final created = o.createdAt;
      if (created == null) continue;
      final day = _day(created);
      if (!day.isBefore(startCurrent)) {
        current += o.total;
      } else if (!day.isBefore(startPrevious)) {
        previous += o.total;
      }
    }
    if (previous == 0) return null;
    return (current - previous) / previous * 100;
  }

  /// Products ranked by units sold.
  List<({int productId, String name, int units})> topProducts([int limit = 5]) {
    final units = <int, int>{};
    final names = <int, String>{};
    for (final o in sales) {
      for (final item in o.items) {
        units[item.productId] = (units[item.productId] ?? 0) + item.quantity;
        names[item.productId] = item.productName;
      }
    }
    final ranked = units.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in ranked.take(limit))
        (productId: e.key, name: names[e.key] ?? '', units: e.value),
    ];
  }
}

/// Total orders | Today's order | Today's sales, with dividers between.
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});
  final SalesStats stats;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, color: AppColors.ink)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            ),
          ],
        );
    const divider = VerticalDivider(color: AppColors.ink, width: 32, thickness: 1);
    return IntrinsicHeight(
      child: Row(
        children: [
          Flexible(child: cell('Total orders', '${stats.totalOrders}')),
          divider,
          Flexible(child: cell("Today's order", '${stats.todaysOrders}')),
          divider,
          Flexible(flex: 2, child: cell("Today's sales", naira(stats.todaysSales))),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w600,
          fontSize: 14,
          letterSpacing: 0.2,
        ),
      );
}

// ---------------------------------------------------------------- dashboard

class SellerHomeTab extends ConsumerWidget {
  const SellerHomeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final orders = ref.watch(sellerOrdersProvider);
    final unread = ref.watch(unreadCountProvider).asData?.value ?? 0;
    final name = user?.displayName ?? '';
    final displayName = name.isEmpty ? '' : name[0].toUpperCase() + name.substring(1);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(unreadCountProvider);
          ref.invalidate(sellerOrdersProvider);
          await ref.read(sellerOrdersProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${greeting()},\n$displayName 👋',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, height: 1.25),
                  ),
                ),
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => context.push('/seller/notifications'),
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text('$unread'),
                    backgroundColor: AppColors.red,
                    child: const Icon(Icons.notifications_none_rounded,
                        color: AppColors.green, size: 28),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            orders.when(
              loading: () => const Padding(padding: EdgeInsets.all(40), child: LoadingView()),
              error: (e, _) =>
                  ErrorView(error: e, onRetry: () => ref.invalidate(sellerOrdersProvider)),
              data: (list) {
                final stats = SalesStats(list);
                final active = list.where(isActiveOrder).toList()
                  ..sort((a, b) =>
                      (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel('Sales overview'),
                    const SizedBox(height: 14),
                    const Text('Total sales', style: TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      naira(stats.totalSales),
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 18),
                    _StatsRow(stats: stats),
                    const SizedBox(height: 28),
                    const _SectionLabel('Active orders'),
                    const SizedBox(height: 12),
                    if (active.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text("No active orders right now.",
                              style: TextStyle(color: AppColors.muted)),
                        ),
                      )
                    else
                      for (final order in active) ...[
                        _ActiveOrderCard(order: order),
                        const SizedBox(height: 14),
                      ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveOrderCard extends StatelessWidget {
  const _ActiveOrderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final pending = order.status == OrderStatuses.pending;
    return AppCard(
      onTap: () => context.push('/seller/orders/${order.id}'),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Order #${order.id}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              if (pending)
                const Text('new', style: TextStyle(color: AppColors.orange, fontSize: 13)),
              const SizedBox(width: 8),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: pending ? AppColors.orange : AppColors.liveDot,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OrderLines(order: order, maxItems: 2),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- analytics

class SellerAnalyticsScreen extends ConsumerStatefulWidget {
  const SellerAnalyticsScreen({super.key});

  @override
  ConsumerState<SellerAnalyticsScreen> createState() => _SellerAnalyticsScreenState();
}

class _SellerAnalyticsScreenState extends ConsumerState<SellerAnalyticsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(sellerOrdersProvider);
    final products = ref.watch(myProductsProvider).asData?.value ?? const <Product>[];

    return Scaffold(
      appBar: AppBar(title: const Text('ANALYTICS')),
      body: asyncView(
        orders,
        onRetry: () => ref.invalidate(sellerOrdersProvider),
        data: (list) {
          final stats = SalesStats(list);
          final growth = stats.growth(_days);
          final top = stats.topProducts();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(myProductsProvider);
              ref.invalidate(sellerOrdersProvider);
              await ref.read(sellerOrdersProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                const Text('Total revenue', style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(naira(stats.totalSales),
                            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    if (growth != null) ...[
                      const SizedBox(width: 10),
                      Icon(
                        growth >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                        size: 18,
                        color: growth >= 0 ? AppColors.green : AppColors.red,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${growth.abs().toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: growth >= 0 ? AppColors.green : AppColors.red,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                _StatsRow(stats: stats),
                const SizedBox(height: 36),
                Row(
                  children: [
                    const Expanded(child: _SectionLabel('Sales overview')),
                    PopupMenuButton<int>(
                      initialValue: _days,
                      onSelected: (d) => setState(() => _days = d),
                      position: PopupMenuPosition.under,
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 7, child: Text('Last 7 Days')),
                        PopupMenuItem(value: 14, child: Text('Last 14 Days')),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Last $_days Days',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 4),
                            const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SalesBarChart(data: stats.daily(_days)),
                const SizedBox(height: 36),
                const _SectionLabel('Top selling products'),
                const SizedBox(height: 14),
                if (top.isEmpty)
                  const Text('Sales will show here once customers buy from you.',
                      style: TextStyle(color: AppColors.muted))
                else
                  for (final t in top) ...[
                    _TopProductRow(
                      name: t.name,
                      units: t.units,
                      product: firstWhereOrNull(products, (p) => p.id == t.productId),
                    ),
                    const SizedBox(height: 14),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TopProductRow extends StatelessWidget {
  const _TopProductRow({required this.name, required this.units, this.product});

  final String name;
  final int units;
  final Product? product;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        NetImage(product?.thumbnail, width: 96, height: 80, radius: kRadius, icon: Icons.eco_outlined),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              if ((product?.description ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(product!.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ],
          ),
        ),
        Text('$units ${units == 1 ? 'unit' : 'units'}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        const SizedBox(width: 6),
        const Icon(Icons.trending_up_rounded, size: 18, color: AppColors.green),
      ],
    );
  }
}

/// Simple bar chart (green bars, light grid), drawn without a chart package.
class SalesBarChart extends StatelessWidget {
  const SalesBarChart({super.key, required this.data});

  final List<(DateTime, double)> data;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final maxValue = data.fold<double>(0, (m, d) => d.$2 > m ? d.$2 : m);
    final showEvery = data.length > 7 ? 2 : 1;
    return Column(
      children: [
        Container(
          height: 180,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          decoration: BoxDecoration(border: Border.all(color: AppColors.border)),
          child: CustomPaint(
            painter: _GridPainter(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in data)
                  Expanded(
                    child: Tooltip(
                      message: '${formatDate(d.$1)}: ${naira(d.$2)}',
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: maxValue == 0 ? 0.02 : (d.$2 / maxValue).clamp(0.02, 1.0).toDouble(),
                          child: Container(
                            width: data.length > 7 ? 10 : 16,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (var i = 0; i < data.length; i++)
                Expanded(
                  child: Text(
                    i % showEvery == 0 ? _weekdays[data[i].$1.weekday - 1] : '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ----------------------------------------------------------------- settings

class SellerSettingsTab extends ConsumerStatefulWidget {
  const SellerSettingsTab({super.key});

  @override
  ConsumerState<SellerSettingsTab> createState() => _SellerSettingsTabState();
}

class _SellerSettingsTabState extends ConsumerState<SellerSettingsTab> {
  bool _switching = false;

  Future<void> _setOpen(bool open) async {
    setState(() => _switching = true);
    try {
      await ref.read(apiProvider).updateMyStore({'is_open': open});
      ref.invalidate(myStoreProvider);
      ref.invalidate(storeProvider);
      ref.invalidate(productsProvider);
      if (mounted) {
        showSnack(context, open ? 'Your store is open for orders' : 'Your store is closed for now');
      }
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();
    final store = ref.watch(myStoreProvider).asData?.value;
    final storeName = (store?.storeName ?? '').isNotEmpty ? store!.storeName : user.displayName;

    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS'), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myStoreProvider.future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Row(
                children: [
                  if (store?.logo != null)
                    NetImage(store!.logo, width: 70, height: 70, radius: 35,
                        icon: Icons.storefront_outlined)
                  else
                    CircleAvatar(
                      radius: 35,
                      backgroundColor: AppColors.placeholder,
                      child: Text(
                        storeName.isEmpty ? '?' : storeName[0].toUpperCase(),
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w600, color: AppColors.muted),
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(storeName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        if (store != null)
                          RatingLabel(rating: store.rating, count: store.reviewCount)
                        else
                          Text(user.email, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.divider)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Store status', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  Text(
                    store == null ? '' : (store.isOpen ? 'Open' : 'Closed'),
                    style: TextStyle(color: (store?.isOpen ?? true) ? AppColors.green : AppColors.red),
                  ),
                  Switch(
                    value: store?.isOpen ?? true,
                    onChanged: store == null || _switching ? null : _setOpen,
                  ),
                ],
              ),
            ),
            const _SettingsHeader('Account'),
            _SettingsRow(
              icon: Icons.storefront_outlined,
              label: 'Store Profile',
              onTap: () => context.push('/seller/store-profile'),
            ),
            _SettingsRow(
              icon: Icons.person_outline_rounded,
              label: 'Personal details',
              onTap: () => context.push('/seller/profile-details'),
            ),
            _SettingsRow(
              icon: Icons.lock_outline_rounded,
              label: 'Change password',
              onTap: () => context.push('/seller/change-password'),
            ),
            _SettingsRow(
              icon: Icons.shield_outlined,
              label: 'Two-step login',
              onTap: () => context.push('/seller/two-factor'),
            ),
            const _SettingsHeader('Business'),
            _SettingsRow(
              icon: Icons.bar_chart_rounded,
              label: 'Analytics',
              onTap: () => context.push('/seller/analytics'),
            ),
            _SettingsRow(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              onTap: () => context.push('/seller/notifications'),
            ),
            _SettingsRow(
              icon: Icons.headset_mic_outlined,
              label: 'Support',
              onTap: () => context.push('/seller/support'),
            ),
            _SettingsRow(
              icon: Icons.logout_rounded,
              label: 'Log out',
              onTap: () => confirmLogout(context, ref),
            ),
            _SettingsRow(
              icon: Icons.delete_outline_rounded,
              label: 'Delete account',
              onTap: () => confirmDeleteAccount(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.green, size: 22),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
            const Icon(Icons.chevron_right_rounded, color: AppColors.green),
          ],
        ),
      ),
    );
  }
}
