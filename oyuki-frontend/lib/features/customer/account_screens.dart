import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import '../shared/account_settings.dart';
import '../shared/shared_screens.dart';
import 'product_screens.dart';

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'[\s_.-]+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final p = parts.first;
    return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
  }
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

void _soon(BuildContext context, String what) => showSnack(context, '$what is coming soon');

// -------------------------------------------------------------- profile tab

/// Figma "PROFILE". Rows marked "Soon" need backend features that don't
/// exist yet (cards, referrals).
class CustomerProfileTab extends ConsumerWidget {
  const CustomerProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('PROFILE'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SizedBox(height: 8),
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: AppColors.placeholder,
                  child: Text(
                    initialsOf(user.displayName),
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w500, color: AppColors.ink),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: 2,
                  child: Material(
                    color: AppColors.green,
                    shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _soon(context, 'Profile photos'),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(Icons.edit_outlined, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(user.displayName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 4),
          Center(child: Text(user.email, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
          const SizedBox(height: 8),
          const MenuSectionHeader('Personal'),
          MenuRow(
            icon: Icons.person_outline_rounded,
            label: 'Profile Detail',
            onTap: () => context.push('/customer/profile-details'),
          ),
          MenuRow(
            icon: Icons.favorite_border_rounded,
            label: 'Saved items',
            onTap: () => context.push('/customer/saved'),
          ),
          MenuRow(
            icon: Icons.location_on_outlined,
            label: 'Addresses',
            onTap: () => context.push('/customer/addresses'),
          ),
          MenuRow(
            icon: Icons.credit_card_rounded,
            label: 'Manage Cards',
            soon: true,
            onTap: () => _soon(context, 'Card payments'),
          ),
          MenuRow(
            icon: Icons.card_giftcard_rounded,
            label: 'Referrals',
            soon: true,
            onTap: () => _soon(context, 'Referrals'),
          ),
          const MenuSectionHeader('Security'),
          MenuRow(
            icon: Icons.shield_outlined,
            label: '2FA Verification',
            onTap: () => context.push('/customer/two-factor'),
          ),
          MenuRow(
            icon: Icons.lock_outline_rounded,
            label: 'Change password',
            onTap: () => context.push('/customer/change-password'),
          ),
          MenuRow(
            icon: Icons.logout_rounded,
            label: 'Sign Out',
            onTap: () => confirmLogout(context, ref),
          ),
          MenuRow(
            icon: Icons.delete_outline_rounded,
            label: 'Delete account',
            color: AppColors.red,
            onTap: () => confirmDeleteAccount(context, ref),
          ),
          const MenuSectionHeader('Support'),
          MenuRow(
            icon: Icons.help_outline_rounded,
            label: 'FAQ',
            onTap: () => context.push('/customer/faq'),
          ),
          MenuRow(
            icon: Icons.forum_outlined,
            label: 'Contact Support',
            onTap: () => context.push('/customer/support'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------- FAQ

/// FAQ text lives here so it's easy to edit. Review the answers with the
/// client before launch.
const faqItems = [
  (
    'What is Oyuki?',
    'Oyuki is a marketplace that connects you with sellers in local markets. '
        'You order fresh farm produce and groceries in the app, and a delivery '
        'partner brings them to your door.',
  ),
  (
    'How do I sell on Oyuki?',
    'Create an account and tap "Want to sell on oyuki? Join here" on the sign-up '
        'screen. Once your account is verified, add your items from the Menu tab.',
  ),
  (
    'How do I make payments?',
    'For now, orders are paid by bank transfer. After placing an order, open it '
        "from Orders, tap \"I'm ready to pay\", transfer the exact amount using the "
        'reference shown, then upload a photo of your receipt. Card and wallet '
        'payments are coming soon.',
  ),
  (
    'As a seller how do I manage inventory?',
    'Open the Menu tab to add items, change prices and stock, hide an item from '
        'the shop, or delete it.',
  ),
  (
    'Are my bought goods guaranteed fresh?',
    'Sellers are responsible for the quality of what they list. If an item '
        'arrives in poor condition, contact Oyuki support so we can help.',
  ),
];

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("FAQ's")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text('Need Help?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text('Find answers to the most common questions',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 18),
          for (final (q, a) in faqItems) ...[
            _FaqCard(question: q, answer: a),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _FaqCard extends StatefulWidget {
  const _FaqCard({required this.question, required this.answer});
  final String question;
  final String answer;

  @override
  State<_FaqCard> createState() => _FaqCardState();
}

class _FaqCardState extends State<_FaqCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _open ? Colors.white : const Color(0xFFF3F4F6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: const BorderSide(color: AppColors.green),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(widget.question,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 8),
                Text(widget.answer, style: const TextStyle(fontSize: 15, height: 1.45)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- saved items

class SavedItemsScreen extends ConsumerWidget {
  const SavedItemsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wishlist = ref.watch(wishlistProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved items')),
      body: asyncView(
        wishlist,
        onRetry: () => ref.invalidate(wishlistProvider),
        data: (items) => items.isEmpty
            ? const EmptyState(
                icon: Icons.favorite_border_rounded,
                title: 'Nothing saved yet',
                message: 'Tap the heart on a product to save it for later.',
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(wishlistProvider.future),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      sliver: ProductGrid(products: items.map((w) => w.product).toList()),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// --------------------------------------------------------------- addresses

/// Saved delivery addresses: add, edit, delete, choose the default.
class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(addressesProvider);

    Future<void> run(Future<void> Function() action, String done) async {
      try {
        await action();
        ref.invalidate(addressesProvider);
        if (context.mounted) showSnack(context, done);
      } catch (e) {
        if (context.mounted) showSnack(context, e, error: true);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Addresses')),
      body: asyncView(
        addresses,
        onRetry: () => ref.invalidate(addressesProvider),
        data: (items) => items.isEmpty
            ? EmptyState(
                icon: Icons.location_on_outlined,
                title: 'No saved addresses',
                message: 'Save where you want your orders delivered so checkout is quicker.',
                actionLabel: 'Add address',
                onAction: () => showAddressForm(context, ref),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(addressesProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final a = items[i];
                    return AppCard(
                      onTap: () => showAddressForm(context, ref, existing: a),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            a.isDefault ? Icons.location_on_rounded : Icons.location_on_outlined,
                            color: AppColors.green,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(a.title,
                                          style: const TextStyle(fontWeight: FontWeight.w600)),
                                    ),
                                    if (a.isDefault) ...[
                                      const SizedBox(width: 8),
                                      const Pill('Default',
                                          color: AppColors.green,
                                          background: AppColors.greenSoft,
                                          dot: false),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(a.address, style: const TextStyle(color: AppColors.muted)),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded, color: AppColors.muted),
                            onSelected: (choice) async {
                              if (choice == 'edit') {
                                await showAddressForm(context, ref, existing: a);
                              } else if (choice == 'default') {
                                await run(() => ref.read(apiProvider).setDefaultAddress(a.id),
                                    'Default address updated');
                              } else if (choice == 'delete') {
                                final ok = await confirmDialog(
                                  context,
                                  title: 'Delete address?',
                                  message: a.address,
                                  confirmLabel: 'Delete',
                                  destructive: true,
                                );
                                if (ok) {
                                  await run(() => ref.read(apiProvider).deleteAddress(a.id),
                                      'Address deleted');
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Edit')),
                              if (!a.isDefault)
                                const PopupMenuItem(value: 'default', child: Text('Make default')),
                              const PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
      floatingActionButton: (addresses.asData?.value.isEmpty ?? true)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showAddressForm(context, ref),
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add address'),
            ),
    );
  }
}

/// Bottom sheet to add or edit an address. Returns the saved address text.
Future<String?> showAddressForm(BuildContext context, WidgetRef ref, {Address? existing}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _AddressForm(existing: existing),
  );
}

class _AddressForm extends ConsumerStatefulWidget {
  const _AddressForm({this.existing});
  final Address? existing;

  @override
  ConsumerState<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<_AddressForm> {
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late final _address = TextEditingController(text: widget.existing?.address ?? '');
  bool _makeDefault = false;
  bool _saving = false;

  @override
  void dispose() {
    _label.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final address = _address.text.trim();
    if (address.length < 8) {
      showSnack(context, 'Please enter the full address', error: true);
      return;
    }
    setState(() => _saving = true);
    final api = ref.read(apiProvider);
    try {
      final existing = widget.existing;
      if (existing == null) {
        await api.addAddress(address: address, label: _label.text.trim(), makeDefault: _makeDefault);
      } else {
        await api.updateAddress(existing.id, address: address, label: _label.text.trim());
        if (_makeDefault) await api.setDefaultAddress(existing.id);
      }
      ref.invalidate(addressesProvider);
      if (mounted) Navigator.of(context).pop(address);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(editing ? 'Edit address' : 'New address',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const FieldLabel('Label (optional)'),
              TextField(
                controller: _label,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Home, Office...'),
              ),
              const FieldLabel('Address'),
              TextField(
                controller: _address,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. No 15 Dosunmu Street, Orile Agege, Lagos',
                ),
              ),
              if (!(widget.existing?.isDefault ?? false))
                CheckboxListTile(
                  value: _makeDefault,
                  onChanged: (v) => setState(() => _makeDefault = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.green,
                  title: const Text('Use as my default address', style: TextStyle(fontSize: 14)),
                ),
              const SizedBox(height: 12),
              PrimaryButton(label: 'Save address', loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
