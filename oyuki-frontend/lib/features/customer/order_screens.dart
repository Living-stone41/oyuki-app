import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/json.dart';
import '../../core/format.dart';
import '../../core/launch.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/order_widgets.dart';

/// Figma "ORDER TRACKING": Summary / Live Tracking, status timeline,
/// rider card. Payment and items follow, because a bank-transfer order
/// is paid from here.
class CustomerOrderScreen extends ConsumerStatefulWidget {
  const CustomerOrderScreen({super.key, required this.orderId});
  final int orderId;

  @override
  ConsumerState<CustomerOrderScreen> createState() => _CustomerOrderScreenState();
}

class _CustomerOrderScreenState extends ConsumerState<CustomerOrderScreen> {
  bool _live = false;

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(myOrderProvider(widget.orderId));

    Future<void> refresh() async {
      ref.invalidate(myPaymentsProvider);
      ref.invalidate(myOrdersProvider);
      ref.invalidate(myOrderProvider(widget.orderId));
      await ref.read(myOrderProvider(widget.orderId).future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('ORDER TRACKING')),
      body: asyncView(
        order,
        onRetry: () => ref.invalidate(myOrderProvider(widget.orderId)),
        data: (o) => RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _Segmented(live: _live, onChanged: (v) => setState(() => _live = v)),
              const SizedBox(height: 28),
              if (_live) _LiveTracking(order: o) else ..._summary(o),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _summary(Order o) {
    final (headline, sub) = switch (o.status) {
      OrderStatuses.pending => ('Order placed', 'Waiting for the store to accept your order.'),
      OrderStatuses.accepted => ('The store is packing your order', 'A rider will be assigned soon.'),
      OrderStatuses.assigned => ('A rider has your order', 'Your rider is heading to the store.'),
      OrderStatuses.outForDelivery => ('Your order is on the way!', 'Your rider is heading to you.'),
      OrderStatuses.delivered => ('Order delivered', 'Enjoy your fresh goods!'),
      OrderStatuses.rejected => ('Order was rejected', o.rejectReason.isEmpty
          ? "The store couldn't take this order."
          : o.rejectReason),
      _ => ('Order cancelled', ''),
    };
    return [
      Text(headline, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
      if (sub.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(sub,
            style: TextStyle(
              fontSize: 15,
              color: o.status == OrderStatuses.rejected ? AppColors.red : AppColors.muted,
            )),
      ],
      const SizedBox(height: 18),
      Wrap(
        spacing: 16,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Tracking ID: ', style: TextStyle(fontSize: 14)),
              Text('#${o.id}', style: const TextStyle(color: AppColors.muted, fontSize: 14)),
              InkWell(
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: '${o.id}'));
                  if (mounted) showSnack(context, 'Tracking ID copied');
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.copy_rounded, size: 18, color: AppColors.green),
                ),
              ),
            ],
          ),
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Store:  ', style: TextStyle(fontSize: 14)),
            TextSpan(text: o.sellerName, style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          ])),
        ],
      ),
      const SizedBox(height: 26),
      _TrackingTimeline(order: o),
      if (o.riderName != null) ...[
        const SizedBox(height: 26),
        _RiderCard(name: o.riderName!, phone: o.riderPhone),
      ],
      if (o.deliveryUpdates.isNotEmpty) ...[
        const SizedBox(height: 26),
        const Text('Updates from your rider', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        DeliveryUpdatesList(updates: o.deliveryUpdates),
      ],
      if (o.canReview || o.review != null) ...[
        const SizedBox(height: 14),
        _ReviewCard(order: o),
      ],
      const SizedBox(height: 26),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_outlined, color: AppColors.green, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(o.deliveryAddress, style: const TextStyle(color: AppColors.muted))),
        ],
      ),
      const SizedBox(height: 20),
      PaymentSection(order: o),
      const SizedBox(height: 20),
      const Text('Order Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      OrderLines(order: o, maxItems: 100),
      const SizedBox(height: 16),
      Center(
        child: TextButton.icon(
          onPressed: () => context.push('/customer/support/new?order=${o.id}'),
          icon: const Icon(Icons.headset_mic_outlined),
          label: const Text('Get help with this order'),
        ),
      ),
    ];
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.live, required this.onChanged});
  final bool live;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool selected, VoidCallback onTap) => Expanded(
          child: Material(
            color: selected ? AppColors.green : Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 38,
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      color: const Color(0xFFE9ECEF),
      child: Row(
        children: [
          tab('Summary', !live, () => onChanged(false)),
          const SizedBox(width: 12),
          tab('Live Tracking', live, () => onChanged(true)),
        ],
      ),
    );
  }
}

/// Where the rider is. The rider app sends its position every ~20 seconds
/// while out for delivery; this tab re-checks the order at the same pace.
class _LiveTracking extends ConsumerStatefulWidget {
  const _LiveTracking({required this.order});
  final Order order;

  @override
  ConsumerState<_LiveTracking> createState() => _LiveTrackingState();
}

class _LiveTrackingState extends ConsumerState<_LiveTracking> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && widget.order.status == OrderStatuses.outForDelivery) {
        ref.invalidate(myOrderProvider(widget.order.id));
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    if (o.status != OrderStatuses.outForDelivery) {
      final (title, message) = switch (o.status) {
        OrderStatuses.delivered => ('Order delivered', 'This order has already arrived.'),
        OrderStatuses.rejected || OrderStatuses.cancelled =>
          ('Nothing to track', 'This order was closed before delivery.'),
        _ => (
            'Not on the way yet',
            "You'll see your rider's location here once they pick up your order.",
          ),
      };
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: EmptyState(icon: Icons.map_outlined, title: title, message: message),
      );
    }

    final loc = o.riderLocation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Your order is on the way!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
        const SizedBox(height: 18),
        AppCard(
          child: loc == null
              ? const Row(
                  children: [
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text("Waiting for your rider's location...",
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.delivery_dining_rounded, color: AppColors.green),
                        SizedBox(width: 8),
                        Text("Rider's location", style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Updated ${timeAgo(loc.updatedAt)}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      label: 'See rider on map',
                      icon: Icons.map_outlined,
                      onPressed: () => openMap(context, loc.latitude, loc.longitude),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        AppCard(
          onTap: () => openAddressInMap(context, o.deliveryAddress),
          child: Row(
            children: [
              const Icon(Icons.location_on_outlined, color: AppColors.green),
              const SizedBox(width: 8),
              Expanded(child: Text(o.deliveryAddress)),
              const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.muted),
            ],
          ),
        ),
        if (o.riderName != null) ...[
          const SizedBox(height: 14),
          _RiderCard(name: o.riderName!, phone: o.riderPhone),
        ],
        if (o.deliveryUpdates.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('Updates from your rider', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          DeliveryUpdatesList(updates: o.deliveryUpdates),
        ],
      ],
    );
  }
}

/// Vertical status timeline in the style of the Figma tracking screen.
class _TrackingTimeline extends StatelessWidget {
  const _TrackingTimeline({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final steps = <(String, String, String)>[
      (OrderStatuses.pending, 'Order Received', 'Waiting for the store to confirm'),
      (OrderStatuses.accepted, 'Vendor Processing', 'Order packing in process'),
      (OrderStatuses.assigned, 'Order received by rider', "Rider heading to vendor's location"),
      (OrderStatuses.outForDelivery, 'Rider in transit', 'Rider bound to delivery destination'),
      (OrderStatuses.delivered, 'Delivered', 'Package delivered'),
    ];
    final shown = o.isClosedWithoutDelivery
        ? [
            steps.first,
            (
              o.status,
              o.status == OrderStatuses.rejected ? 'Rejected by store' : 'Cancelled',
              o.rejectReason,
            ),
          ]
        : steps;
    final current = shown.indexWhere((s) => s.$1 == o.status);

    return Column(
      children: [
        for (var i = 0; i < shown.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 14,
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= current
                              ? (o.isClosedWithoutDelivery && i == shown.length - 1
                                  ? AppColors.red
                                  : AppColors.greenDark)
                              : AppColors.faint,
                        ),
                      ),
                      if (i < shown.length - 1)
                        Expanded(
                          child: Container(
                            width: 1.5,
                            color: i < current ? AppColors.greenDark : AppColors.faint,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i == shown.length - 1 ? 0 : 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shown[i].$2,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: i <= current ? AppColors.ink : AppColors.faint,
                          ),
                        ),
                        if (shown[i].$3.isNotEmpty || (i <= current && o.timeOf(shown[i].$1) != null))
                          Text(
                            [
                              if (shown[i].$3.isNotEmpty) shown[i].$3,
                              if (i <= current)
                                formatTime(o.timeOf(shown[i].$1) ?? (i == 0 ? o.createdAt : null)),
                            ].where((t) => t.isNotEmpty).join(' · '),
                            style: TextStyle(
                              fontSize: 12,
                              color: i <= current ? AppColors.muted : AppColors.faint,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RiderCard extends StatelessWidget {
  const _RiderCard({required this.name, required this.phone});
  final String name;
  final String? phone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE9ECEF),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 27,
            backgroundColor: const Color(0xFF4A4A4A),
            child: Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(phone ?? 'Your delivery rider',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: phone == null ? null : () => textNumber(context, phone),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 34)),
                        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                        label: const Text('Message', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: phone == null ? null : () => callNumber(context, phone),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 34)),
                        icon: const Icon(Icons.call_outlined, size: 16),
                        label: const Text('Call', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ payment

/// Bank transfer flow:
/// 1. No payment yet → show bank details → "I'm ready to pay" creates a
///    PENDING payment with a reference.
/// 2. PENDING → customer transfers, then uploads a photo of the receipt.
/// 3. An admin / account officer confirms → CONFIRMED.
class PaymentSection extends ConsumerStatefulWidget {
  const PaymentSection({super.key, required this.order});
  final Order order;

  @override
  ConsumerState<PaymentSection> createState() => _PaymentSectionState();
}

class _PaymentSectionState extends ConsumerState<PaymentSection> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(myPaymentsProvider);
      ref.invalidate(myOrderProvider(widget.order.id));
      ref.invalidate(myOrdersProvider);
      if (mounted) showSnack(context, success);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() => _run(
        () async {
          await ref.read(apiProvider).initiateBankTransfer(widget.order.id);
        },
        'Payment started. Transfer the amount, then upload your receipt.',
      );

  Future<void> _uploadProof(Payment payment) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1800,
    );
    if (picked == null) return;
    await _run(
      () => ref.read(apiProvider).uploadPaymentProof(payment.id, picked.path),
      'Receipt uploaded. We will confirm your payment shortly.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final payments = ref.watch(myPaymentsProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Payment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              PaymentStatusChip(order.paymentStatus),
            ],
          ),
          const SizedBox(height: 10),
          payments.when(
            loading: () => const Padding(padding: EdgeInsets.all(16), child: LoadingView()),
            error: (e, _) => TextButton(
              onPressed: () => ref.invalidate(myPaymentsProvider),
              child: const Text("Couldn't load payment. Tap to retry"),
            ),
            data: (list) => _body(order, firstWhereOrNull(list, (p) => p.orderId == order.id)),
          ),
        ],
      ),
    );
  }

  Widget _body(Order order, Payment? payment) {
    if (order.isClosedWithoutDelivery && payment?.status != 'CONFIRMED') {
      return const Text('No payment is needed for this order.', style: TextStyle(color: AppColors.muted));
    }

    if (payment != null && payment.status == 'CONFIRMED') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_rounded, color: AppColors.green),
              SizedBox(width: 8),
              Text('Payment confirmed', style: TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          InfoRow('Amount', naira(payment.amount)),
          InfoRow('Reference', payment.reference),
          if (payment.confirmedAt != null) InfoRow('Confirmed', formatDateTime(payment.confirmedAt)),
        ],
      );
    }

    if (payment != null && payment.status == 'PENDING') {
      final hasProof = payment.proofUrl != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BankDetails(amount: payment.amount, reference: payment.reference),
          const SizedBox(height: 14),
          if (hasProof) ...[
            Row(
              children: [
                NetImage(payment.proofUrl, width: 64, height: 64, radius: kRadius),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text("Receipt received. We'll confirm your payment shortly.",
                      style: TextStyle(color: AppColors.muted)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: _busy ? 'Uploading...' : 'Replace receipt',
              icon: Icons.upload_file_rounded,
              onPressed: _busy ? null : () => _uploadProof(payment),
            ),
          ] else
            PrimaryButton(
              label: 'Upload proof of payment',
              icon: Icons.upload_file_rounded,
              loading: _busy,
              onPressed: () => _uploadProof(payment),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (payment != null && payment.status == 'FAILED') ...[
          const Text("Your last payment couldn't be confirmed. Please try again or contact support.",
              style: TextStyle(color: AppColors.red)),
          const SizedBox(height: 10),
        ],
        _BankDetails(amount: order.total),
        const SizedBox(height: 14),
        PrimaryButton(
          label: "I'm ready to pay",
          icon: Icons.account_balance_outlined,
          loading: _busy,
          onPressed: _start,
        ),
      ],
    );
  }
}

/// Oyuki's bank account, from the server (payments/bank-details/).
class _BankDetails extends ConsumerWidget {
  const _BankDetails({required this.amount, this.reference});

  final double amount;
  final String? reference;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank = ref.watch(bankDetailsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          reference == null ? 'Pay by bank transfer to:' : 'Transfer exactly ${naira(amount)} to:',
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        bank.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => TextButton(
            onPressed: () => ref.invalidate(bankDetailsProvider),
            child: const Text("Couldn't load the bank details. Tap to retry"),
          ),
          data: (details) => details == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    "Oyuki's bank details haven't been set up yet. Please contact support before paying.",
                    style: TextStyle(color: AppColors.red, fontSize: 13),
                  ),
                )
              : Column(
                  children: [
                    InfoRow('Bank', details.bankName),
                    InfoRow('Account name', details.accountName),
                    _CopyRow(label: 'Account number', value: details.accountNumber),
                  ],
                ),
        ),
        InfoRow('Amount', naira(amount), bold: true),
        if (reference != null) ...[
          _CopyRow(label: 'Reference', value: reference!),
          const Text(
            'Use the reference as your transfer description so we can match your payment.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.green),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (context.mounted) showSnack(context, '$label copied');
          },
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ reviews

/// "How was your order?" once delivered, or the customer's review.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final review = order.review;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: review == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('How was your order?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('Rate ${order.sellerName} to help other shoppers.',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: 'Rate your order',
                  icon: Icons.star_outline_rounded,
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                    ),
                    builder: (_) => ReviewSheet(order: order),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your review', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Store  ', style: TextStyle(color: AppColors.muted)),
                    StarRow(review.storeRating),
                  ],
                ),
                if (review.riderRating != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Text('Rider  ', style: TextStyle(color: AppColors.muted)),
                      StarRow(review.riderRating!),
                    ],
                  ),
                ],
                if (review.comment.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(review.comment),
                ],
              ],
            ),
    );
  }
}

/// Rate the store (required), the rider and each item (optional).
class ReviewSheet extends ConsumerStatefulWidget {
  const ReviewSheet({super.key, required this.order});
  final Order order;

  @override
  ConsumerState<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends ConsumerState<ReviewSheet> {
  int _store = 0;
  int _rider = 0;
  final Map<int, int> _products = {};
  final _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_store == 0) {
      showSnack(context, 'Tap the stars to rate the store', error: true);
      return;
    }
    setState(() => _sending = true);
    final o = widget.order;
    try {
      await ref.read(apiProvider).reviewOrder(
            o.id,
            storeRating: _store,
            riderRating: _rider == 0 ? null : _rider,
            comment: _comment.text.trim(),
            productRatings: Map.of(_products)..removeWhere((_, v) => v == 0),
          );
      ref.invalidate(myOrderProvider(o.id));
      ref.invalidate(myOrdersProvider);
      if (o.items.isNotEmpty) ref.invalidate(productProvider);
      if (!mounted) return;
      showSnack(context, 'Thanks for your review!');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    // One row per product (an order can list the same product once).
    final items = {for (final i in o.items) i.productId: i.productName};
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            children: [
              const Text('Rate your order', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 18),
              Text(o.sellerName, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              StarPicker(value: _store, onChanged: (v) => setState(() => _store = v)),
              if (o.riderName != null) ...[
                const SizedBox(height: 16),
                Text('Your rider, ${o.riderName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                StarPicker(value: _rider, size: 30, onChanged: (v) => setState(() => _rider = v)),
              ],
              if (items.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Items (optional)', style: TextStyle(fontWeight: FontWeight.w600)),
                for (final e in items.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(child: Text(e.value)),
                        StarPicker(
                          value: _products[e.key] ?? 0,
                          size: 24,
                          onChanged: (v) => setState(() => _products[e.key] = v),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _comment,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Anything to add? (optional)'),
              ),
              const SizedBox(height: 16),
              PrimaryButton(label: 'Send review', loading: _sending, onPressed: _send),
            ],
          ),
        ),
      ),
    );
  }
}
