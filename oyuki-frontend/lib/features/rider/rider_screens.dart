import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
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

  // ---- package updates
  final _note = TextEditingController();
  XFile? _photo;
  bool _posting = false;

  // ---- live location (sent every 20 seconds while out for delivery)
  static const _every = Duration(seconds: 20);
  Timer? _locationTimer;
  bool _sharing = true;
  bool _sending = false;
  DateTime? _lastSent;
  String? _locationProblem;

  @override
  void dispose() {
    _locationTimer?.cancel();
    _note.dispose();
    super.dispose();
  }

  /// Starts or stops location sharing to match the order's status.
  void _syncLocationSharing(Order order) {
    final shouldShare = _sharing && order.status == OrderStatuses.outForDelivery;
    if (shouldShare && _locationTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startSharing(order.id));
    } else if (!shouldShare && _locationTimer != null) {
      _locationTimer?.cancel();
      _locationTimer = null;
    }
  }

  Future<void> _startSharing(int orderId) async {
    if (!mounted || _locationTimer != null) return;
    // A placeholder timer stops this running twice while we ask for permission.
    _locationTimer = Timer(const Duration(days: 1), () {});
    final problem = await _checkPermission();
    if (!mounted) return;
    if (problem != null) {
      _locationTimer?.cancel();
      _locationTimer = null;
      setState(() {
        _locationProblem = problem;
        _sharing = false;
      });
      return;
    }
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(_every, (_) => _sendLocation(orderId));
    await _sendLocation(orderId);
  }

  /// null when we're allowed to read the location, otherwise what's wrong.
  Future<String?> _checkPermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return 'Turn on location (GPS) on your phone to share where you are.';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return 'Allow location access so the customer can see you coming.';
      }
      if (permission == LocationPermission.deniedForever) {
        return 'Location access is blocked. Allow it for Oyuki in your phone settings.';
      }
      return null;
    } catch (e) {
      return "Couldn't read your location: $e";
    }
  }

  Future<void> _sendLocation(int orderId) async {
    if (_sending || !mounted) return;
    setState(() => _sending = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      await ref.read(apiProvider).sendRiderLocation(orderId, pos.latitude, pos.longitude);
      if (mounted) {
        setState(() {
          _lastSent = DateTime.now();
          _locationProblem = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _locationProblem = "Couldn't send your location: $e");
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _toggleSharing(bool on, Order order) {
    setState(() {
      _sharing = on;
      if (on) _locationProblem = null;
    });
    _syncLocationSharing(order);
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(source: source, imageQuality: 80, maxWidth: 1600);
    if (picked != null) setState(() => _photo = picked);
  }

  Future<void> _postUpdate(Order order) async {
    final note = _note.text.trim();
    if (note.isEmpty) {
      showSnack(context, 'Write a short note for the customer', error: true);
      return;
    }
    setState(() => _posting = true);
    try {
      await ref.read(apiProvider).postDeliveryUpdate(order.id, note, photoPath: _photo?.path);
      _note.clear();
      setState(() => _photo = null);
      ref.invalidate(riderOrdersProvider);
      await ref.read(riderOrdersProvider.future);
      if (mounted) showSnack(context, 'Update sent to the customer');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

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
      ref.invalidate(riderOrdersProvider);
      await ref.read(riderOrdersProvider.future);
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
          _syncLocationSharing(order);
          final active = order.status == OrderStatuses.assigned ||
              order.status == OrderStatuses.outForDelivery;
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
                          if (order.customerPhone != null) ...[
                            IconButton(
                              tooltip: 'Text customer',
                              onPressed: () => textNumber(context, order.customerPhone),
                              icon: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.green),
                            ),
                            IconButton(
                              tooltip: 'Call customer',
                              onPressed: () => callNumber(context, order.customerPhone),
                              icon: const Icon(Icons.call_outlined, color: AppColors.green),
                            ),
                          ],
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
                            tooltip: 'Copy address',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: order.deliveryAddress));
                              if (context.mounted) showSnack(context, 'Address copied');
                            },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Open in maps',
                            icon: const Icon(Icons.map_outlined, size: 18, color: AppColors.green),
                            onPressed: () => openAddressInMap(context, order.deliveryAddress),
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
                if (order.status == OrderStatuses.outForDelivery) ...[
                  _LocationCard(
                    sharing: _sharing,
                    sending: _sending,
                    lastSent: _lastSent,
                    problem: _locationProblem,
                    onToggle: (on) => _toggleSharing(on, order),
                  ),
                  const SizedBox(height: 12),
                ],
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Package updates'),
                      if (active) ...[
                        const Text(
                          'Let the customer know how their package is doing. '
                          'They get a notification for each update.',
                          style: TextStyle(color: AppColors.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _note,
                          minLines: 1,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Picked up from the store, on my way',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (_photo != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(kRadius),
                                child: Image.file(File(_photo!.path),
                                    width: 48, height: 48, fit: BoxFit.cover),
                              ),
                              IconButton(
                                tooltip: 'Remove photo',
                                onPressed: () => setState(() => _photo = null),
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ] else
                              TextButton.icon(
                                onPressed: _pickPhoto,
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: const Text('Add photo'),
                              ),
                            const Spacer(),
                            FilledButton(
                              onPressed: _posting ? null : () => _postUpdate(order),
                              child: _posting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Send update'),
                            ),
                          ],
                        ),
                        if (order.deliveryUpdates.isNotEmpty) const Divider(height: 28),
                      ],
                      if (order.deliveryUpdates.isEmpty && !active)
                        const Text('No updates were posted.', style: TextStyle(color: AppColors.muted)),
                      DeliveryUpdatesList(updates: order.deliveryUpdates),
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

/// "Sharing your location" card with an on/off switch.
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.sharing,
    required this.sending,
    required this.lastSent,
    required this.problem,
    required this.onToggle,
  });

  final bool sharing;
  final bool sending;
  final DateTime? lastSent;
  final String? problem;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final String status;
    if (problem != null) {
      status = problem!;
    } else if (!sharing) {
      status = 'Paused. The customer sees your last known location.';
    } else if (lastSent == null) {
      status = sending ? 'Finding your location...' : 'Starting...';
    } else {
      status = 'Last sent ${timeAgo(lastSent)}. Keep this screen open while you ride.';
    }
    return AppCard(
      color: problem != null ? AppColors.redSoft : AppColors.greenSoft,
      child: Row(
        children: [
          Icon(
            sharing ? Icons.my_location_rounded : Icons.location_disabled_outlined,
            color: problem != null ? AppColors.red : AppColors.green,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Share my location', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 12,
                    color: problem != null ? AppColors.red : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: sharing, onChanged: onToggle),
        ],
      ),
    );
  }
}
