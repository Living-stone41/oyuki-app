import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/json.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/order_widgets.dart';
import '../shared/shared_screens.dart';

/// Riders come from the third-party delivery company. Each one has a RIDER
/// account; an Oyuki admin assigns orders to them.
class RiderShell extends StatefulWidget {
  const RiderShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<RiderShell> {
  late int _index = widget.initialTab.clamp(0, 1).toInt();

  @override
  void didUpdateWidget(RiderShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 1).toInt();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [RiderDeliveriesTab(), ProfileScreen()],
      ),
      bottomNavigationBar: FloatingNavBar(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          NavItem(Icons.delivery_dining_outlined, Icons.delivery_dining_rounded, 'Deliveries'),
          NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
        ],
      ),
    );
  }
}

class RiderDeliveriesTab extends ConsumerWidget {
  const RiderDeliveriesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(riderOrdersProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My deliveries'),
          automaticallyImplyLeading: false,
          actions: const [NotificationBell(), SizedBox(width: 12)],
          bottom: const TabBar(
            indicatorColor: AppColors.green,
            labelColor: AppColors.green,
            unselectedLabelColor: AppColors.muted,
            tabs: [Tab(text: 'To deliver'), Tab(text: 'Completed')],
          ),
        ),
        body: asyncView(
          orders,
          onRetry: () => ref.invalidate(riderOrdersProvider),
          data: (list) => TabBarView(
            children: [
              _DeliveryList(
                orders: list
                    .where((o) =>
                        o.status == OrderStatuses.assigned ||
                        o.status == OrderStatuses.outForDelivery)
                    .toList(),
                emptyTitle: 'No deliveries right now',
                emptyMessage: 'New deliveries assigned to you will appear here.',
              ),
              _DeliveryList(
                orders: list.where((o) => o.status == OrderStatuses.delivered).toList(),
                emptyTitle: 'No completed deliveries yet',
                emptyMessage: 'Delivered orders will be listed here.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliveryList extends ConsumerWidget {
  const _DeliveryList({
    required this.orders,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final List<Order> orders;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () => ref.refresh(riderOrdersProvider.future),
      child: orders.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyState(
                  icon: Icons.delivery_dining_outlined,
                  title: emptyTitle,
                  message: emptyMessage,
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final o = orders[i];
                return AppCard(
                  onTap: () => context.push('/rider/orders/${o.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Order #${o.id}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                          OrderStatusChip(o.status),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _IconLine(Icons.storefront_outlined, 'Pick up from ${o.sellerName}'),
                      const SizedBox(height: 6),
                      _IconLine(Icons.location_on_outlined, o.deliveryAddress),
                      const SizedBox(height: 6),
                      _IconLine(Icons.inventory_2_outlined, o.itemsSummary),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(color: AppColors.ink))),
      ],
    );
  }
}

class RiderOrderScreen extends ConsumerStatefulWidget {
  const RiderOrderScreen({super.key, required this.orderId});
  final int orderId;

  @override
  ConsumerState<RiderOrderScreen> createState() => _RiderOrderScreenState();
}

class _RiderOrderScreenState extends ConsumerState<RiderOrderScreen> {
  bool _busy = false;

  Future<void> _update(Order order, String status) async {
    if (status == OrderStatuses.delivered) {
      final ok = await confirmDialog(
        context,
        title: 'Mark as delivered?',
        message: 'Only do this once the customer has received the package.',
        confirmLabel: 'Delivered',
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).riderUpdateStatus(order.id, status);
      await ref.refresh(riderOrdersProvider.future);
      if (mounted) {
        showSnack(
          context,
          status == OrderStatuses.delivered ? 'Delivery completed' : 'Delivery started',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(riderOrdersProvider);
    final order = firstWhereOrNull(
      orders.asData?.value ?? const <Order>[],
      (o) => o.id == widget.orderId,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Delivery #${widget.orderId}')),
      body: asyncView(
        orders,
        onRetry: () => ref.invalidate(riderOrdersProvider),
        data: (_) {
          if (order == null) {
            return const EmptyState(
              icon: Icons.delivery_dining_outlined,
              title: 'Delivery not found',
              message: 'It may have been reassigned to another rider.',
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(riderOrdersProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: SectionTitle('Deliver to')),
                          OrderStatusChip(order.status),
                        ],
                      ),
                      Row(
                        children: [
                          LetterAvatar(order.customerName),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              order.customerName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, color: AppColors.green),
                          const SizedBox(width: 8),
                          Expanded(child: Text(order.deliveryAddress)),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: order.deliveryAddress));
                              if (context.mounted) showSnack(context, 'Address copied');
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Package'),
                      InfoRow('Pick up from', order.sellerName),
                      for (final item in order.items)
                        InfoRow(item.productName, '× ${item.quantity}'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Placeholder until the backend supports rider notes/photos.
                AppCard(
                  color: AppColors.field,
                  child: const Row(
                    children: [
                      Icon(Icons.photo_camera_outlined, color: AppColors.muted),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Package notes and photos for the customer are coming soon.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Progress'),
                      OrderTimeline(order: order),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: order == null ||
              (order.status != OrderStatuses.assigned &&
                  order.status != OrderStatuses.outForDelivery)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: order.status == OrderStatuses.assigned
                    ? PrimaryButton(
                        label: 'Start delivery',
                        icon: Icons.delivery_dining_rounded,
                        loading: _busy,
                        onPressed: () => _update(order, OrderStatuses.outForDelivery),
                      )
                    : PrimaryButton(
                        label: 'Mark as delivered',
                        icon: Icons.check_circle_outline_rounded,
                        loading: _busy,
                        onPressed: () => _update(order, OrderStatuses.delivered),
                      ),
              ),
            ),
    );
  }
}
