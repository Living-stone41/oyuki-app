import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import 'account_settings.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wordmark(size: 40),
            SizedBox(height: 8),
            Text('Fresh from the market', style: TextStyle(color: AppColors.muted)),
            SizedBox(height: 32),
            SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
          ],
        ),
      ),
    );
  }
}

/// For roles that have no mobile screens yet (admins, market agents...).
class UnsupportedRoleScreen extends ConsumerWidget {
  const UnsupportedRoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: '${user?.roleLabel ?? 'This'} accounts use the admin dashboard',
          message: 'The mobile app is for customers, sellers and riders. '
              'Please sign in on the web dashboard instead.',
          actionLabel: 'Log out',
          onAction: () => ref.read(authProvider.notifier).logout(),
        ),
      ),
    );
  }
}

/// Profile tab for riders (customers have their own, richer profile).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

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
            child: CircleAvatar(
              radius: 46,
              backgroundColor: AppColors.placeholder,
              child: Text(
                user.displayName.isEmpty ? '?' : user.displayName.substring(0, 1).toUpperCase(),
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w500, color: AppColors.ink),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(user.displayName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 4),
          Center(child: Text(user.email, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
          const SizedBox(height: 8),
          Center(
            child: Pill(user.roleLabel, color: AppColors.green, background: AppColors.greenSoft, dot: false),
          ),
          const MenuSectionHeader('Account'),
          MenuRow(
            icon: Icons.notifications_none_rounded,
            label: 'Notifications',
            onTap: () => context.push('${user.homePath}/notifications'),
          ),
          MenuRow(
            icon: Icons.person_outline_rounded,
            label: 'Profile details',
            onTap: () => context.push('${user.homePath}/profile-details'),
          ),
          MenuRow(
            icon: Icons.phone_outlined,
            label: user.phone ?? 'Add your phone number',
            onTap: () => context.push('${user.homePath}/profile-details'),
          ),
          const MenuSectionHeader('Security'),
          MenuRow(
            icon: Icons.lock_outline_rounded,
            label: 'Change password',
            onTap: () => context.push('${user.homePath}/change-password'),
          ),
          MenuRow(
            icon: Icons.shield_outlined,
            label: 'Two-step login',
            onTap: () => context.push('${user.homePath}/two-factor'),
          ),
          MenuRow(
            icon: Icons.headset_mic_outlined,
            label: 'Support',
            onTap: () => context.push('${user.homePath}/support'),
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
        ],
      ),
    );
  }
}

/// "Log out" dialog from the Figma design (Cancel filled, Log out outlined).
Future<void> confirmLogout(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Log out', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text(
              'Are you sure you want to log out of your account?',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Log out'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (ok == true) await ref.read(authProvider.notifier).logout();
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static IconData _iconFor(AppNotification n) {
    final text = '${n.title} ${n.message}'.toLowerCase();
    if (n.type == 'PAYMENT' || text.contains('payment')) return Icons.payments_outlined;
    if (text.contains('rider') || text.contains('deliver') || text.contains('pick')) {
      return Icons.pedal_bike_outlined;
    }
    return Icons.notifications_none_rounded;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final user = ref.watch(authProvider).user;

    Future<void> refresh() async {
      ref.invalidate(unreadCountProvider);
      ref.invalidate(notificationsProvider);
      await ref.read(notificationsProvider.future);
    }

    Future<void> open(AppNotification n) async {
      if (!n.isRead) {
        try {
          await ref.read(apiProvider).markNotificationRead(n.id);
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadCountProvider);
        } catch (_) {}
      }
      if (n.entityId == null || user == null || !context.mounted) return;
      if (n.entityType == 'order') {
        context.push('${user.homePath}/orders/${n.entityId}');
      } else if (n.entityType == 'ticket') {
        context.push('${user.homePath}/support/${n.entityId}');
      }
    }

    Future<void> markAll() async {
      try {
        await ref.read(apiProvider).markAllNotificationsRead();
        ref.invalidate(notificationsProvider);
        ref.invalidate(unreadCountProvider);
      } catch (e) {
        if (context.mounted) showSnack(context, e, error: true);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification'),
        actions: [
          IconButton(
            tooltip: 'Mark all as read',
            onPressed: markAll,
            icon: const Icon(Icons.done_all_rounded),
          ),
        ],
      ),
      body: asyncView(
        notifications,
        onRetry: () => ref.invalidate(notificationsProvider),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'No notifications yet',
              message: 'Order and payment updates will show up here.',
            );
          }
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final n = items[i];
                return InkWell(
                  onTap: () => open(n),
                  borderRadius: BorderRadius.circular(kRadius),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(_iconFor(n), color: AppColors.green, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      n.title,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (!n.isRead) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: const BoxDecoration(
                                        color: AppColors.green,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (n.message.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(n.message,
                                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                              ],
                              const SizedBox(height: 4),
                              Text(timeAgo(n.createdAt),
                                  style: const TextStyle(color: AppColors.faint, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
