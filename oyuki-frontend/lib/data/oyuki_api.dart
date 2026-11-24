import 'package:dio/dio.dart';

import '../core/api/api_client.dart';
import '../core/api/json.dart';
import 'models.dart';

typedef TokenPair = ({String access, String refresh});

/// Every backend endpoint the app uses, in one place.
/// Paths are relative to `/api/v1/` (see AppConfig.apiBaseUrl).
class OyukiApi {
  OyukiApi(this._client);

  final ApiClient _client;

  static const _all = {'page_size': 100};

  // ------------------------------------------------------------------ auth

  Future<({TokenPair tokens, AppUser user})> login(
    String username,
    String password,
  ) async {
    final data = asMap(await _client.post(
      'accounts/login/',
      data: {'username': username, 'password': password},
    ));
    return (
      tokens: (access: toStr(data['access']), refresh: toStr(data['refresh'])),
      user: AppUser.fromJson(asMap(data['user'])),
    );
  }

  /// Returns the new user's id, plus the OTP when the server runs in DEBUG.
  Future<({int userId, String? debugOtp})> register({
    required String username,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) async {
    final data = asMap(await _client.post('accounts/register/', data: {
      'username': username,
      'email': email,
      if (phone.isNotEmpty) 'phone': phone,
      'password': password,
      'role': role,
    }));
    return (userId: toInt(data['user_id']), debugOtp: toStrOrNull(data['debug_otp']));
  }

  Future<TokenPair> verifyOtp(int userId, String code) async {
    final data = asMap(await _client.post(
      'accounts/verify-otp/',
      data: {'user_id': userId, 'code': code},
    ));
    return (access: toStr(data['access']), refresh: toStr(data['refresh']));
  }

  Future<String?> forgotPassword(String email) async {
    final data = await _client.post('accounts/forgot-password/', data: {'email': email});
    return data is Map ? toStrOrNull(data['debug_otp']) : null;
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _client.post('accounts/reset-password/', data: {
      'email': email,
      'code': code,
      'new_password': newPassword,
    });
  }

  Future<AppUser> me() async =>
      AppUser.fromJson(asMap(await _client.get('accounts/me/')));

  Future<void> logout(String refreshToken) async {
    await _client.post('accounts/logout/', data: {'refresh': refreshToken});
  }

  // ----------------------------------------------------------- marketplace

  Future<List<ProductCategory>> categories() async =>
      ApiClient.results(await _client.get('marketplace/categories/', query: _all))
          .map(ProductCategory.fromJson)
          .toList();

  Future<List<Product>> products({String search = '', int? category, int? seller}) async {
    final data = await _client.get('marketplace/products/', query: {
      'page_size': 100,
      if (search.isNotEmpty) 'search': search,
      if (category != null) 'category': category,
      if (seller != null) 'seller': seller,
    });
    return ApiClient.results(data).map(Product.fromJson).toList();
  }

  Future<Product> product(int id) async =>
      Product.fromJson(asMap(await _client.get('marketplace/products/$id/')));

  Future<List<Place>> states() async =>
      ApiClient.results(await _client.get('marketplace/states/', query: _all))
          .map(Place.fromJson)
          .toList();

  Future<List<Place>> lgas(int stateId) async => ApiClient.results(await _client
          .get('marketplace/lgas/', query: {..._all, 'state': stateId}))
      .map(Place.fromJson)
      .toList();

  Future<List<Place>> markets(int lgaId) async => ApiClient.results(await _client
          .get('marketplace/markets/', query: {..._all, 'lga': lgaId}))
      .map(Place.fromJson)
      .toList();

  // -------------------------------------------------------------- wishlist

  Future<List<WishlistItem>> wishlist() async =>
      ApiClient.results(await _client.get('marketplace/wishlist/', query: _all))
          .map(WishlistItem.fromJson)
          .toList();

  Future<void> addToWishlist(int productId) async {
    await _client.post('marketplace/wishlist/', data: {'product': productId});
  }

  Future<void> removeFromWishlist(int wishlistId) async {
    await _client.delete('marketplace/wishlist/$wishlistId/');
  }

  // ------------------------------------------------------ seller products

  Future<List<Product>> myProducts() async =>
      ApiClient.results(await _client.get('marketplace/my-products/', query: _all))
          .map(Product.fromJson)
          .toList();

  Future<Product> myProduct(int id) async =>
      Product.fromJson(asMap(await _client.get('marketplace/my-products/$id/')));

  /// Returns the new product's id.
  Future<int> createProduct(Map<String, dynamic> body) async {
    final data = asMap(await _client.post('marketplace/my-products/', data: body));
    return toInt(data['id']);
  }

  Future<void> updateProduct(int id, Map<String, dynamic> body) async {
    await _client.patch('marketplace/my-products/$id/', data: body);
  }

  Future<void> deleteProduct(int id) async {
    await _client.delete('marketplace/my-products/$id/');
  }

  Future<void> uploadProductImage(int productId, String filePath) async {
    final form = FormData.fromMap({
      'image': await MultipartFile.fromFile(filePath, filename: _fileName(filePath)),
    });
    await _client.post('marketplace/my-products/$productId/images/', data: form);
  }

  Future<void> deleteProductImage(int imageId) async {
    await _client.delete('marketplace/product-images/$imageId/');
  }

  // ------------------------------------------------------------------ cart

  Future<Cart> cart() async => Cart.fromJson(asMap(await _client.get('cart/')));

  Future<void> addToCart(int productId, int quantity) async {
    await _client.post('cart/add/', data: {'product_id': productId, 'quantity': quantity});
  }

  Future<void> updateCartItem(int itemId, int quantity) async {
    await _client.put('cart/items/$itemId/', data: {'quantity': quantity});
  }

  Future<void> removeCartItem(int itemId) async {
    await _client.delete('cart/items/$itemId/remove/');
  }

  // ---------------------------------------------------------------- orders

  /// The backend creates one order per seller in the cart.
  Future<List<Order>> checkout(String deliveryAddress) async =>
      asMapList(await _client.post(
        'orders/checkout/',
        data: {'delivery_address': deliveryAddress},
      )).map(Order.fromJson).toList();

  Future<List<Order>> myOrders() async =>
      ApiClient.results(await _client.get('orders/my-orders/', query: _all))
          .map(Order.fromJson)
          .toList();

  Future<Order> myOrder(int id) async =>
      Order.fromJson(asMap(await _client.get('orders/my-orders/$id/')));

  Future<List<Order>> sellerOrders() async =>
      ApiClient.results(await _client.get('orders/seller-orders/', query: _all))
          .map(Order.fromJson)
          .toList();

  Future<void> sellerOrderAction(int orderId, {required bool accept, String reason = ''}) async {
    await _client.post('orders/seller-orders/$orderId/action/', data: {
      'action': accept ? 'ACCEPT' : 'REJECT',
      if (!accept) 'reject_reason': reason,
    });
  }

  Future<List<Order>> riderOrders() async =>
      ApiClient.results(await _client.get('orders/rider-orders/', query: _all))
          .map(Order.fromJson)
          .toList();

  /// [status] is OUT_FOR_DELIVERY or DELIVERED.
  Future<void> riderUpdateStatus(int orderId, String status) async {
    await _client.post('orders/rider-orders/$orderId/update-status/', data: {'status': status});
  }

  // -------------------------------------------------------------- payments

  Future<List<Payment>> myPayments() async =>
      ApiClient.results(await _client.get('payments/my-payments/', query: _all))
          .map(Payment.fromJson)
          .toList();

  Future<Payment> initiateBankTransfer(int orderId) async =>
      Payment.fromJson(asMap(await _client.post(
        'payments/initiate/',
        data: {'order_id': orderId, 'method': 'BANK_TRANSFER'},
      )));

  Future<void> uploadPaymentProof(int paymentId, String filePath) async {
    final form = FormData.fromMap({
      'proof': await MultipartFile.fromFile(filePath, filename: _fileName(filePath)),
    });
    await _client.post('payments/$paymentId/upload-proof/', data: form);
  }

  // --------------------------------------------------------- notifications

  Future<List<AppNotification>> notifications() async =>
      ApiClient.results(await _client.get('notifications/', query: _all))
          .map(AppNotification.fromJson)
          .toList();

  Future<int> unreadCount() async {
    final data = await _client.get('notifications/unread-count/');
    return data is Map ? toInt(data['unread']) : 0;
  }

  Future<void> markNotificationRead(int id) async {
    await _client.patch('notifications/$id/read/');
  }

  Future<void> markAllNotificationsRead() async {
    await _client.post('notifications/read-all/');
  }

  static String _fileName(String path) => path.split(RegExp(r'[\\/]')).last;
}
