import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// "My Cart" from the Figma design: items, delivery address and payment
/// method on one screen, then "Place order".
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final Set<int> _busy = {};
  final _newAddress = TextEditingController();

  /// Id of the chosen saved address, or -1 for "new address".
  /// null = not chosen yet (use the default).
  int? _addressId;
  bool _saveNewAddress = true;
  bool _placing = false;

  @override
  void dispose() {
    _newAddress.dispose();
    super.dispose();
  }

  Future<void> _run(int itemId, Future<void> Function() action) async {
    setState(() => _busy.add(itemId));
    try {
      await action();
      ref.invalidate(cartProvider);
      await ref.read(cartProvider.future);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(itemId));
    }
  }

  int _selectedId(List<Address> saved) {
    final id = _addressId;
    if (id != null && (id == -1 || saved.any((a) => a.id == id))) return id;
    return saved.isEmpty ? -1 : saved.first.id;
  }

  Future<void> _placeOrder(List<Address> saved) async {
    final id = _selectedId(saved);
    final isNew = id == -1;
    final address = isNew
        ? _newAddress.text.trim()
        : saved.firstWhere((a) => a.id == id).address;
    if (address.length < 8) {
      showSnack(context, 'Please enter your full delivery address', error: true);
      return;
    }
    setState(() => _placing = true);
    final api = ref.read(apiProvider);
    try {
      final orders = await api.checkout(address);
      ref.invalidate(cartProvider);
      ref.invalidate(myOrdersProvider);
      if (isNew && _saveNewAddress) {
        // Nice to have: don't fail the order if saving the address fails.
        try {
          await api.addAddress(address: address);
          ref.invalidate(addressesProvider);
        } catch (_) {}
      }
      if (!mounted) return;
      await _showSuccess(orders);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  Future<void> _showSuccess(List<Order> orders) async {
    final single = orders.length == 1;
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 44),
              ),
              const SizedBox(height: 18),
              const Text('Order placed!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                single
                    ? 'Pay by bank transfer and upload your receipt so the store can start.'
                    : 'Your items come from ${orders.length} stores, so we created '
                        '${orders.length} orders. Pay for each one from Orders.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: single ? 'Make payment' : 'Go to my orders',
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  context.go(single ? '/customer/orders/${orders.first.id}' : '/customer?tab=2');
                },
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Back to home',
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  context.go('/customer?tab=0');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final saved = ref.watch(addressesProvider).asData?.value ?? const <Address>[];
    final api = ref.read(apiProvider);
    final selectedId = _selectedId(saved);

    return Scaffold(
      appBar: AppBar(title: const Text('My Cart')),
      body: asyncView(
        cart,
        onRetry: () => ref.invalidate(cartProvider),
        data: (c) {
          if (c.isEmpty) {
            return EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: 'Your cart is empty',
              message: 'Add fresh produce from the market to get started.',
              actionLabel: 'Start shopping',
              onAction: () => context.go('/customer'),
            );
          }
          final sellers = c.items.map((i) => i.product.sellerName).toSet();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(cartProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (final item in c.items) ...[
                  _CartItemTile(
                    item: item,
                    busy: _busy.contains(item.id),
                    onQuantity: (q) => _run(item.id, () => api.updateCartItem(item.id, q)),
                    onRemove: () => _run(item.id, () => api.removeCartItem(item.id)),
                  ),
                  const SizedBox(height: 16),
                ],
                const SizedBox(height: 4),
                const _Heading('Delivery Address'),
                RadioGroup<int>(
                  groupValue: selectedId,
                  onChanged: (v) => setState(() => _addressId = v),
                  child: Column(
                    children: [
                      for (final a in saved)
                        _RadioRow(value: a.id, title: a.title, subtitle: a.address),
                      _RadioRow(
                        value: -1,
                        title: saved.isEmpty ? 'Enter your address' : 'New address',
                        subtitle: 'House number, street, area, city and state',
                      ),
                    ],
                  ),
                ),
                if (selectedId == -1) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TextField(
                      controller: _newAddress,
                      minLines: 2,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'e.g. No 15 Dosunmu Street, Orile Agege, Lagos',
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    value: _saveNewAddress,
                    onChanged: (v) => setState(() => _saveNewAddress = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: AppColors.green,
                    title: const Text('Save this address for next time'),
                  ),
                ],
                const SizedBox(height: 16),
                const _Heading('Payment Method'),
                const _PaymentOption(
                  icon: Icons.credit_card_rounded,
                  label: 'Card',
                  enabled: false,
                ),
                const Divider(color: AppColors.border),
                const _PaymentOption(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Wallet',
                  enabled: false,
                ),
                const Divider(color: AppColors.border),
                const _PaymentOption(
                  icon: Icons.account_balance_outlined,
                  label: 'Bank transfer',
                  enabled: true,
                ),
                const SizedBox(height: 20),
                InfoRow('Subtotal (${c.itemCount} items)', naira(c.subtotal)),
                const InfoRow('Delivery fee', 'Not charged yet'),
                InfoRow('Total', naira(c.subtotal), bold: true),
                if (sellers.length > 1) ...[
                  const SizedBox(height: 10),
                  Text(
                    'These items come from ${sellers.length} stores, so they will be placed '
                    'as ${sellers.length} separate orders.',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: (cart.asData?.value.isEmpty ?? true)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: PrimaryButton(
                  label: 'Place order · ${naira(cart.asData!.value.subtotal)}',
                  loading: _placing,
                  onPressed: _busy.isEmpty ? () => _placeOrder(saved) : null,
                ),
              ),
            ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.value, required this.title, required this.subtitle});
  final int value;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return RadioListTile<int>(
      value: value,
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.trailing,
      activeColor: AppColors.green,
      title: Text(title, style: const TextStyle(fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    );
  }
}

class _PaymentOption extends StatelessWidget {
  const _PaymentOption({required this.icon, required this.label, required this.enabled});

  final IconData icon;
  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: enabled ? AppColors.ink : AppColors.faint, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: TextStyle(color: enabled ? AppColors.ink : AppColors.faint)),
          ),
          if (!enabled)
            const Pill('Soon', color: AppColors.muted, background: AppColors.field, dot: false)
          else
            const Icon(Icons.radio_button_checked_rounded, color: AppColors.green, size: 20),
        ],
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.item,
    required this.busy,
    required this.onQuantity,
    required this.onRemove,
  });

  final CartItem item;
  final bool busy;
  final ValueChanged<int> onQuantity;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = item.product;
    final max = p.quantityAvailable < item.quantity ? item.quantity : p.quantityAvailable;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => context.push('/customer/product/${p.id}'),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Container(
                color: Colors.white,
                child: NetImage(p.thumbnail, width: 112, height: 88, radius: 0, icon: Icons.eco_outlined),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                        ),
                        InkWell(
                          onTap: busy ? null : onRemove,
                          customBorder: const CircleBorder(),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(Icons.delete_outline_rounded, color: AppColors.red, size: 20),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${naira(p.price)} per ${unitLabel(p.unit)} · ${p.sellerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    if (!p.storeIsOpen)
                      const Text(
                        'Store closed right now. Remove this item to check out.',
                        style: TextStyle(color: AppColors.red, fontSize: 12),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(naira(item.lineTotal),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        if (busy)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else ...[
                          _MiniStep(
                            icon: Icons.remove_rounded,
                            onTap: item.quantity > 1 ? () => onQuantity(item.quantity - 1) : null,
                          ),
                          SizedBox(
                            width: 28,
                            child: Text('${item.quantity}', textAlign: TextAlign.center),
                          ),
                          _MiniStep(
                            icon: Icons.add_rounded,
                            onTap: item.quantity < max ? () => onQuantity(item.quantity + 1) : null,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStep extends StatelessWidget {
  const _MiniStep({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 18, color: onTap == null ? AppColors.faint : AppColors.green),
      ),
    );
  }
}
