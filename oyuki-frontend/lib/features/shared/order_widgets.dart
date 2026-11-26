import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';

/// Order summary card used in every order list.
class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.personLabel,
    required this.onTap,
    this.sellerView = false,
    this.footer,
  });

  final Order order;

  /// Who to show under the order number (seller name, customer name...).
  final String personLabel;
  final VoidCallback onTap;
  final bool sellerView;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Order #${order.id}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      personLabel,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              OrderStatusChip(order.status, sellerView: sellerView),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in order.items.take(3))
            InfoRow('${item.quantity} × ${item.productName}', naira(item.lineTotal)),
          if (order.items.length > 3)
            Text(
              '+ ${order.items.length - 3} more item(s)',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          const Divider(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  timeAgo(order.createdAt),
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
              Text(
                naira(order.total),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}

/// Delivery progress: placed → accepted → rider → on the way → delivered.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.order});

  final Order order;

  static const _steps = [
    (OrderStatuses.pending, 'Order placed'),
    (OrderStatuses.accepted, 'Accepted by seller'),
    (OrderStatuses.assigned, 'Handed to delivery partner'),
    (OrderStatuses.outForDelivery, 'On the way'),
    (OrderStatuses.delivered, 'Delivered'),
  ];

  @override
  Widget build(BuildContext context) {
    final steps = order.isClosedWithoutDelivery
        ? [
            _steps.first,
            (
              order.status,
              order.status == OrderStatuses.rejected
                  ? 'Rejected by seller'
                  : 'Cancelled',
            ),
          ]
        : _steps;
    final current = steps.indexWhere((step) => step.$1 == order.status);

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineRow(
            title: steps[i].$2,
            time: order.timeOf(steps[i].$1) ??
                (i == 0 ? order.createdAt : null),
            done: i <= current,
            failed: order.isClosedWithoutDelivery && i == steps.length - 1,
            isLast: i == steps.length - 1,
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.title,
    required this.time,
    required this.done,
    required this.failed,
    required this.isLast,
  });

  final String title;
  final DateTime? time;
  final bool done;
  final bool failed;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = failed ? AppColors.red : (done ? AppColors.green : AppColors.border);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: done ? color : AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
                child: done
                    ? Icon(failed ? Icons.close : Icons.check, size: 16, color: Colors.white)
                    : null,
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    color: done ? color : AppColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: done ? AppColors.ink : AppColors.faint,
                    ),
                  ),
                  if (done && time != null)
                    Text(
                      formatDateTime(time),
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Items, subtotal, delivery fee and total.
class OrderItemsCard extends StatelessWidget {
  const OrderItemsCard({super.key, required this.order, this.title = 'Items'});

  final Order order;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final item in order.items)
            InfoRow(
              '${item.quantity} × ${item.productName}  (${naira(item.unitPrice)} each)',
              naira(item.lineTotal),
            ),
          const Divider(height: 20),
          InfoRow('Subtotal', naira(order.subtotal)),
          InfoRow(
            'Delivery fee',
            order.deliveryFee > 0 ? naira(order.deliveryFee) : 'Not charged yet',
          ),
          InfoRow('Total', naira(order.total), bold: true),
        ],
      ),
    );
  }
}

/// Bell icon with the unread notification count.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).asData?.value ?? 0;
    final home = ref.watch(authProvider).user?.homePath ?? '/customer';
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => context.push('$home/notifications'),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        backgroundColor: AppColors.red,
        child: const Icon(Icons.notifications_none_rounded, color: AppColors.green, size: 26),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

/// Status word shown on order cards (Figma: "pending", "completed").
(String, Color) vendorStatusLabel(String status) => switch (status) {
      OrderStatuses.pending => ('pending', AppColors.orange),
      OrderStatuses.accepted => ('accepted', AppColors.green),
      OrderStatuses.assigned => ('rider assigned', AppColors.blue),
      OrderStatuses.outForDelivery => ('on the way', AppColors.orange),
      OrderStatuses.delivered => ('completed', AppColors.success),
      OrderStatuses.rejected => ('rejected', AppColors.red),
      OrderStatuses.cancelled => ('cancelled', AppColors.red),
      _ => (status.toLowerCase(), AppColors.muted),
    };

/// Item lines + total, as on the Figma order cards.
class OrderLines extends StatelessWidget {
  const OrderLines({super.key, required this.order, this.maxItems = 3});

  final Order order;
  final int maxItems;

  @override
  Widget build(BuildContext context) {
    const itemStyle = TextStyle(color: AppColors.muted, fontSize: 14);
    const priceStyle = TextStyle(fontWeight: FontWeight.w600, fontSize: 14);
    return Column(
      children: [
        for (final item in order.items.take(maxItems))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.productName} x${item.quantity}',
                    style: itemStyle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(naira(item.lineTotal), style: priceStyle),
              ],
            ),
          ),
        if (order.items.length > maxItems)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '+ ${order.items.length - maxItems} more',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(
              child: Text('Total', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            Text(
              naira(order.total),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );
  }
}


/// Notes and photos the rider posted about the package, newest first.
class DeliveryUpdatesList extends StatelessWidget {
  const DeliveryUpdatesList({super.key, required this.updates});
  final List<DeliveryUpdate> updates;

  @override
  Widget build(BuildContext context) {
    final newestFirst = updates.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final u in newestFirst)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: AppColors.green),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.note, style: const TextStyle(fontSize: 14, height: 1.35)),
                      const SizedBox(height: 2),
                      Text(
                        [if (u.riderName != null) u.riderName!, timeAgo(u.createdAt)].join(' · '),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (u.photo != null) ...[
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (dialogContext) => Dialog(
                        insetPadding: const EdgeInsets.all(16),
                        clipBehavior: Clip.antiAlias,
                        child: GestureDetector(
                          onTap: () => Navigator.of(dialogContext).pop(),
                          child: InteractiveViewer(
                            child: NetImage(u.photo, radius: 0, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                    ),
                    child: NetImage(u.photo, width: 56, height: 56, radius: kRadius),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
