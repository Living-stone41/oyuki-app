import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/json.dart';
import '../../core/format.dart';
import '../../core/launch.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/order_widgets.dart';

// ------------------------------------------------------------ order helpers

bool isActiveOrder(Order o) =>
    o.status == OrderStatuses.pending ||
    o.status == OrderStatuses.accepted ||
    o.status == OrderStatuses.assigned ||
    o.status == OrderStatuses.outForDelivery;

/// "Today", "Yesterday" or a date, for grouping order lists.
String dayLabel(DateTime? date) {
  if (date == null) return 'Earlier';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return formatDate(date);
}

/// Accept or reject a PENDING order. Returns true when it worked.
Future<bool> sellerRespond(
  BuildContext context,
  WidgetRef ref,
  Order order, {
  required bool accept,
}) async {
  var reason = '';
  if (!accept) {
    final result = await _askRejectReason(context);
    if (result == null) return false;
    reason = result;
  }
  try {
    await ref.read(apiProvider).sellerOrderAction(order.id, accept: accept, reason: reason);
    ref.invalidate(sellerOrdersProvider);
    ref.invalidate(myProductsProvider);
    if (context.mounted) {
      showSnack(context, accept ? 'Order #${order.id} accepted' : 'Order #${order.id} rejected');
    }
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, e, error: true);
    return false;
  }
}

Future<String?> _askRejectReason(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reject this order?'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Tell the customer why (e.g. out of stock)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
          style: TextButton.styleFrom(foregroundColor: AppColors.red),
          child: const Text('Reject order'),
        ),
      ],
    ),
  );
}

/// "Accept order" (filled green) / "Reject order" (red outline).
class AcceptRejectButtons extends ConsumerStatefulWidget {
  const AcceptRejectButtons({super.key, required this.order, this.stacked = false});

  final Order order;

  /// Full-width buttons on top of each other (order details screen).
  final bool stacked;

  @override
  ConsumerState<AcceptRejectButtons> createState() => _AcceptRejectButtonsState();
}

class _AcceptRejectButtonsState extends ConsumerState<AcceptRejectButtons> {
  bool _busy = false;

  Future<void> _respond(bool accept) async {
    setState(() => _busy = true);
    await sellerRespond(context, ref, widget.order, accept: accept);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final accept = FilledButton(
      onPressed: _busy ? null : () => _respond(true),
      child: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
            )
          : Text(widget.stacked ? 'Accept Order' : 'Accept order'),
    );
    final reject = OutlinedButton(
      onPressed: _busy ? null : () => _respond(false),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.red,
        side: const BorderSide(color: AppColors.red),
      ),
      child: Text(widget.stacked ? 'Reject Order' : 'Reject order'),
    );

    if (widget.stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [accept, const SizedBox(height: 14), reject],
      );
    }
    return Row(
      children: [
        Expanded(child: accept),
        const SizedBox(width: 10),
        Expanded(child: reject),
      ],
    );
  }
}

/// Order card on the vendor Orders screen.
class SellerOrderCard extends StatelessWidget {
  const SellerOrderCard({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final pending = order.status == OrderStatuses.pending;
    final (label, color) = vendorStatusLabel(order.status);
    return AppCard(
      onTap: () => context.push('/seller/orders/${order.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.customerName,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (pending)
                Text('Order #${order.id}', style: const TextStyle(color: AppColors.muted))
              else
                Text(label, style: TextStyle(color: color, fontSize: 13)),
            ],
          ),
          if (!pending) ...[
            const SizedBox(height: 6),
            Text('Order #${order.id}', style: const TextStyle(color: AppColors.muted)),
          ],
          const SizedBox(height: 10),
          OrderLines(order: order),
          if (pending) ...[
            const SizedBox(height: 14),
            AcceptRejectButtons(order: order),
          ],
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- orders tab

enum _OrderFilter { all, active, pending, completed, rejected }

class SellerOrdersTab extends ConsumerStatefulWidget {
  const SellerOrdersTab({super.key});

  @override
  ConsumerState<SellerOrdersTab> createState() => _SellerOrdersTabState();
}

class _SellerOrdersTabState extends ConsumerState<SellerOrdersTab> {
  _OrderFilter _filter = _OrderFilter.all;

  static const _labels = {
    _OrderFilter.all: 'All',
    _OrderFilter.active: 'Active',
    _OrderFilter.pending: 'Pending',
    _OrderFilter.completed: 'Completed',
    _OrderFilter.rejected: 'Rejected',
  };

  bool _matches(Order o) => switch (_filter) {
        _OrderFilter.all => true,
        _OrderFilter.active => o.status == OrderStatuses.accepted ||
            o.status == OrderStatuses.assigned ||
            o.status == OrderStatuses.outForDelivery,
        _OrderFilter.pending => o.status == OrderStatuses.pending,
        _OrderFilter.completed => o.status == OrderStatuses.delivered,
        _OrderFilter.rejected => o.isClosedWithoutDelivery,
      };

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(sellerOrdersProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(_filter == _OrderFilter.all ? 'Orders' : '${_labels[_filter]} orders'),
        automaticallyImplyLeading: false,
        actions: [
          PopupMenuButton<_OrderFilter>(
            tooltip: 'Filter orders',
            icon: const Icon(Icons.filter_list_rounded),
            initialValue: _filter,
            onSelected: (f) => setState(() => _filter = f),
            itemBuilder: (_) => [
              for (final f in _OrderFilter.values)
                PopupMenuItem(value: f, child: Text(_labels[f]!)),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: asyncView(
        orders,
        onRetry: () => ref.invalidate(sellerOrdersProvider),
        data: (list) {
          final shown = list.where(_matches).toList()
            ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
          final children = <Widget>[];
          String? lastDay;
          for (final order in shown) {
            final day = dayLabel(order.createdAt);
            if (day != lastDay) {
              children.add(Padding(
                padding: EdgeInsets.only(top: lastDay == null ? 0 : 10, bottom: 10),
                child: Text(day, style: const TextStyle(color: AppColors.muted)),
              ));
              lastDay = day;
            }
            children.add(Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SellerOrderCard(order: order),
            ));
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(sellerOrdersProvider.future),
            child: shown.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No orders here',
                        message: 'New orders from customers will appear here.',
                      ),
                    ],
                  )
                : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: children),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------ order details

class SellerOrderScreen extends ConsumerWidget {
  const SellerOrderScreen({super.key, required this.orderId});
  final int orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(sellerOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: asyncView(
        orders,
        onRetry: () => ref.invalidate(sellerOrdersProvider),
        data: (list) {
          final order = firstWhereOrNull(list, (o) => o.id == orderId);
          if (order == null) {
            return const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Order not found',
              message: 'It may belong to another store.',
            );
          }
          final (label, color) = vendorStatusLabel(order.status);
          return RefreshIndicator(
            onRefresh: () => ref.refresh(sellerOrdersProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        order.customerName,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on, size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(order.deliveryAddress,
                          style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ),
                  ],
                ),
                if (order.customerPhone != null) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () => callNumber(context, order.customerPhone),
                    child: Row(
                      children: [
                        const Icon(Icons.call_outlined, size: 16, color: AppColors.green),
                        const SizedBox(width: 6),
                        Text(order.customerPhone!,
                            style: const TextStyle(color: AppColors.green, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.receipt_outlined, size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Text(
                      'Order #${order.id} · ${formatDateTime(order.createdAt)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                const Text('Order Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                for (final item in order.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('${item.productName} x${item.quantity}',
                              style: const TextStyle(fontSize: 15)),
                        ),
                        Text(naira(item.lineTotal),
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                const Divider(height: 20, color: AppColors.divider),
                Row(
                  children: [
                    const Expanded(child: Text('Total', style: TextStyle(fontSize: 20))),
                    Text(naira(order.total),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Payment', style: TextStyle(color: AppColors.muted)),
                    const Spacer(),
                    PaymentStatusChip(order.paymentStatus),
                  ],
                ),
                const SizedBox(height: 32),
                if (order.status == OrderStatuses.pending)
                  AcceptRejectButtons(order: order, stacked: true)
                else ...[
                  if (order.status == OrderStatuses.rejected && order.rejectReason.isNotEmpty)
                    _Note('You rejected this order: ${order.rejectReason}', color: AppColors.red),
                  if (order.status == OrderStatuses.accepted)
                    const _Note('Waiting for Oyuki to hand this order to a delivery partner.'),
                  if (order.riderName != null)
                    _Note('Delivery partner: ${order.riderName}'
                        '${order.riderPhone == null ? '' : ' · ${order.riderPhone}'}'),
                  const SizedBox(height: 8),
                  const Text('Progress', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  OrderTimeline(order: order),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.color = AppColors.green});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: color))),
        ],
      ),
    );
  }
}
