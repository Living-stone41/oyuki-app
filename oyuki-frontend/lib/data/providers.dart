import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api/api_client.dart';
import '../core/storage/token_storage.dart';
import '../features/auth/auth_controller.dart';
import 'models.dart';
import 'oyuki_api.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider =
    Provider<ApiClient>((ref) => ApiClient(ref.watch(tokenStorageProvider)));

final apiProvider = Provider<OyukiApi>((ref) => OyukiApi(ref.watch(apiClientProvider)));

/// Watching the user id makes user-specific data reload after login/logout.
int? _userId(Ref ref) => ref.watch(authProvider.select((s) => s.user?.id));

// ------------------------------------------------------------- marketplace

final categoriesProvider = FutureProvider.autoDispose<List<ProductCategory>>(
  (ref) => ref.watch(apiProvider).categories(),
);

typedef ProductQuery = ({String search, int? category});

final productsProvider =
    FutureProvider.autoDispose.family<List<Product>, ProductQuery>(
  (ref, query) => ref
      .watch(apiProvider)
      .products(search: query.search, category: query.category),
);

final productProvider = FutureProvider.autoDispose.family<Product, int>(
  (ref, id) => ref.watch(apiProvider).product(id),
);

/// All active products from one seller ("store page").
final storeProductsProvider = FutureProvider.autoDispose.family<List<Product>, int>(
  (ref, sellerId) => ref.watch(apiProvider).products(seller: sellerId),
);

/// Store page header: name, pictures, hours, rating.
final storeProvider = FutureProvider.autoDispose.family<StoreProfile, int>(
  (ref, sellerId) => ref.watch(apiProvider).store(sellerId),
);

final storeReviewsProvider = FutureProvider.autoDispose.family<List<StoreReview>, int>(
  (ref, sellerId) => ref.watch(apiProvider).storeReviews(sellerId),
);

/// Promo slides for the home screen (empty list = show the built-in placeholders).
final bannersProvider = FutureProvider.autoDispose<List<PromoSlide>>(
  (ref) => ref.watch(apiProvider).banners(),
);

// All states/LGAs; each carries marketCount so the picker can mark empty ones.
final statesProvider = FutureProvider.autoDispose<List<Place>>(
  (ref) => ref.watch(apiProvider).states(),
);

final lgasProvider = FutureProvider.autoDispose.family<List<Place>, int>(
  (ref, stateId) => ref.watch(apiProvider).lgas(stateId),
);

final marketsProvider = FutureProvider.autoDispose.family<List<Place>, int>(
  (ref, lgaId) => ref.watch(apiProvider).markets(lgaId),
);

// --------------------------------------------------------------- customer

final cartProvider = FutureProvider<Cart>((ref) async {
  if (_userId(ref) == null) return Cart.empty;
  return ref.watch(apiProvider).cart();
});

final wishlistProvider = FutureProvider<List<WishlistItem>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).wishlist();
});

final myOrdersProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).myOrders();
});

final myOrderProvider = FutureProvider.autoDispose.family<Order, int>(
  (ref, id) => ref.watch(apiProvider).myOrder(id),
);

/// Saved delivery addresses, default first.
final addressesProvider = FutureProvider<List<Address>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).addresses();
});

/// Oyuki's bank account for transfers. null until it's set on the server.
final bankDetailsProvider = FutureProvider.autoDispose<BankDetails?>((ref) async {
  if (_userId(ref) == null) return null;
  return ref.watch(apiProvider).bankDetails();
});

final myPaymentsProvider = FutureProvider.autoDispose<List<Payment>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).myPayments();
});

// ----------------------------------------------------------------- seller

final sellerOrdersProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).sellerOrders();
});

/// The seller's own store settings.
final myStoreProvider = FutureProvider.autoDispose<StoreProfile>((ref) async {
  _userId(ref);
  return ref.watch(apiProvider).myStore();
});

final myProductsProvider = FutureProvider.autoDispose<List<Product>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).myProducts();
});

// ------------------------------------------------------------------ rider

final riderOrdersProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).riderOrders();
});

// ---------------------------------------------------------------- support

final myTicketsProvider = FutureProvider.autoDispose<List<SupportTicket>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).tickets();
});

final ticketProvider = FutureProvider.autoDispose.family<SupportTicket, int>(
  (ref, id) => ref.watch(apiProvider).ticket(id),
);

// ---------------------------------------------------------- notifications

final notificationsProvider =
    FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  if (_userId(ref) == null) return const [];
  return ref.watch(apiProvider).notifications();
});

final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  if (_userId(ref) == null) return 0;
  return ref.watch(apiProvider).unreadCount();
});

// ---------------------------------------------------------- recent searches

/// The customer's last searches, kept on the phone only.
final recentSearchesProvider =
    NotifierProvider<RecentSearches, List<String>>(RecentSearches.new);

class RecentSearches extends Notifier<List<String>> {
  static const _key = 'oyuki_recent_searches';
  static const _max = 8;
  final _storage = const FlutterSecureStorage();

  @override
  List<String> build() {
    _load();
    return const [];
  }

  Future<void> _load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null) state = List<String>.from(jsonDecode(raw) as List);
    } catch (_) {}
  }

  Future<void> add(String term) async {
    final t = term.trim();
    if (t.isEmpty) return;
    state = [t, ...state.where((s) => s.toLowerCase() != t.toLowerCase())].take(_max).toList();
    try {
      await _storage.write(key: _key, value: jsonEncode(state));
    } catch (_) {}
  }

  Future<void> clear() async {
    state = const [];
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

/// Delivery addresses the customer used on past orders, newest first.
/// Used as a fallback on the home screen when nothing is saved yet.
final pastAddressesProvider = Provider.autoDispose<List<String>>((ref) {
  final orders = ref.watch(myOrdersProvider).asData?.value ?? const <Order>[];
  final sorted = [...orders]
    ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  final seen = <String>{};
  final out = <String>[];
  for (final o in sorted) {
    final a = o.deliveryAddress.trim();
    if (a.isNotEmpty && seen.add(a.toLowerCase())) out.add(a);
    if (out.length == 3) break;
  }
  return out;
});
