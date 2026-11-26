import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/auth_screens.dart';
import '../features/customer/account_screens.dart';
import '../features/customer/cart_checkout_screens.dart';
import '../features/customer/customer_shell.dart';
import '../features/customer/order_screens.dart';
import '../features/customer/product_screens.dart';
import '../features/rider/rider_screens.dart';
import '../features/seller/seller_order_screens.dart';
import '../features/seller/seller_product_screens.dart';
import '../features/seller/seller_shell.dart';
import '../features/seller/store_profile_screen.dart';
import '../data/models.dart';
import '../features/shared/account_settings.dart';
import '../features/shared/shared_screens.dart';
import '../features/shared/support_screens.dart';

const _authPaths = {'/login', '/login-code', '/register', '/verify-otp', '/forgot-password'};

int _id(GoRouterState state) => int.tryParse(state.pathParameters['id'] ?? '') ?? 0;

/// Screens every role has: two-step login and support tickets.
List<RouteBase> _commonRoutes() => [
  GoRoute(path: 'two-factor', builder: (_, _) => const TwoFactorScreen()),
  GoRoute(path: 'support', builder: (_, _) => const SupportListScreen()),
  GoRoute(
    path: 'chat',
    builder: (_, state) => AssistantChatScreen(orderId: int.tryParse(state.uri.queryParameters['order'] ?? '')),
  ),
  GoRoute(
    path: 'support/new',
    builder: (_, state) => NewTicketScreen(orderId: int.tryParse(state.uri.queryParameters['order'] ?? '')),
  ),
  GoRoute(path: 'support/:id', builder: (_, state) => TicketScreen(ticketId: _id(state))),
];

int _tab(GoRouterState state) =>
    int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AuthState>(ref.read(authProvider));
  ref.listen<AuthState>(authProvider, (_, next) => auth.value = next);
  ref.onDispose(auth.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) {
      final session = auth.value;
      final location = state.matchedLocation;

      if (session.status == AuthStatus.unknown) {
        return location == '/splash' ? null : '/splash';
      }
      if (session.status == AuthStatus.signedOut) {
        return _authPaths.contains(location) ? null : '/login';
      }

      // Signed in: keep each role inside its own section of the app.
      final home = session.user!.homePath;
      if (location == '/splash' || _authPaths.contains(location)) return home;
      if (!location.startsWith(home)) return home;
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/verify-otp',
        builder: (_, state) => OtpScreen(args: state.extra as OtpArgs?),
      ),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/login-code',
        builder: (_, state) => LoginCodeScreen(challenge: state.extra as LoginChallenge?),
      ),
      GoRoute(path: '/unsupported', builder: (_, _) => const UnsupportedRoleScreen()),

      // ------------------------------------------------------------ customer
      GoRoute(
        path: '/customer',
        builder: (_, state) => CustomerShell(initialTab: _tab(state)),
        routes: [
          GoRoute(path: 'products', builder: (_, state) {
            final query = state.uri.queryParameters;
            return ProductListScreen(
              category: int.tryParse(query['category'] ?? ''),
              search: query['search'] ?? '',
              title: query['title'],
            );
          }),
          GoRoute(path: 'categories', builder: (_, _) => const CategoryScreen()),
          GoRoute(path: 'product/:id', builder: (_, state) => ProductDetailScreen(productId: _id(state))),
          GoRoute(
            path: 'store/:id',
            builder: (_, state) =>
                StoreScreen(sellerId: _id(state), name: state.uri.queryParameters['name']),
          ),
          GoRoute(path: 'cart', builder: (_, _) => const CartScreen()),
          GoRoute(path: 'orders/:id', builder: (_, state) => CustomerOrderScreen(orderId: _id(state))),
          GoRoute(path: 'profile-details', builder: (_, _) => const ProfileDetailsScreen()),
          GoRoute(path: 'change-password', builder: (_, _) => const ChangePasswordScreen()),
          ..._commonRoutes(),
          GoRoute(path: 'addresses', builder: (_, _) => const AddressesScreen()),
          GoRoute(path: 'faq', builder: (_, _) => const FaqScreen()),
          GoRoute(path: 'saved', builder: (_, _) => const SavedItemsScreen()),
          GoRoute(path: 'notifications', builder: (_, _) => const NotificationsScreen()),
        ],
      ),

      // -------------------------------------------------------------- seller
      GoRoute(
        path: '/seller',
        builder: (_, state) => SellerShell(initialTab: _tab(state)),
        routes: [
          GoRoute(path: 'orders/:id', builder: (_, state) => SellerOrderScreen(orderId: _id(state))),
          GoRoute(path: 'products/new', builder: (_, _) => const ProductFormScreen()),
          GoRoute(path: 'products/:id', builder: (_, state) => ProductFormScreen(productId: _id(state))),
          GoRoute(path: 'analytics', builder: (_, _) => const SellerAnalyticsScreen()),
          GoRoute(path: 'store-profile', builder: (_, _) => const StoreProfileScreen()),
          GoRoute(path: 'profile-details', builder: (_, _) => const ProfileDetailsScreen()),
          GoRoute(path: 'change-password', builder: (_, _) => const ChangePasswordScreen()),
          ..._commonRoutes(),
          GoRoute(path: 'notifications', builder: (_, _) => const NotificationsScreen()),
        ],
      ),

      // --------------------------------------------------------------- rider
      GoRoute(
        path: '/rider',
        builder: (_, state) => RiderShell(initialTab: _tab(state)),
        routes: [
          GoRoute(path: 'orders/:id', builder: (_, state) => RiderOrderScreen(orderId: _id(state))),
          GoRoute(path: 'profile-details', builder: (_, _) => const ProfileDetailsScreen()),
          GoRoute(path: 'change-password', builder: (_, _) => const ChangePasswordScreen()),
          ..._commonRoutes(),
          GoRoute(path: 'notifications', builder: (_, _) => const NotificationsScreen()),
        ],
      ),
    ],
  );
});
