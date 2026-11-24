import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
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
/// exist yet (addresses, cards, referrals, 2FA, account deletion, support).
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
                    initialsOf(user.username),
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
            child: Text(user.username, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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
            soon: true,
            onTap: () => _soon(context, 'Saved addresses'),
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
            soon: true,
            onTap: () => _soon(context, 'Two-factor verification'),
          ),
          MenuRow(
            icon: Icons.logout_rounded,
            label: 'Sign Out',
            onTap: () => confirmLogout(context, ref),
          ),
          MenuRow(
            icon: Icons.delete_outline_rounded,
            label: 'Delete account',
            soon: true,
            onTap: () => _soon(context, 'Deleting your account from the app'),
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
            soon: true,
            onTap: () => _soon(context, 'Support chat'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- profile details

class ProfileDetailsScreen extends ConsumerWidget {
  const ProfileDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const Scaffold();

    Widget field(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kRadius),
                border: Border.all(color: AppColors.inputBorder),
              ),
              child: Text(value, style: const TextStyle(fontSize: 15)),
            ),
            const SizedBox(height: 22),
          ],
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Profile Details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          field('Username', user.username),
          field('Email address', user.email),
          field('Phone number', user.phone ?? 'Not added'),
          const SizedBox(height: 6),
          PrimaryButton(
            label: 'Edit profile',
            icon: Icons.edit_outlined,
            onPressed: () => _soon(context, 'Editing your profile'),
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
