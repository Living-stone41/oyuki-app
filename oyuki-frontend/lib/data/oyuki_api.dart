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

  /// Either signs in (tokens + user) or, with two-step login on, returns a
  /// [LoginChallenge] to finish with [verifyLoginCode].
  Future<({TokenPair? tokens, AppUser? user, LoginChallenge? challenge})> login(
    String username,
    String password,
  ) async {
    final data = asMap(await _client.post(
      'accounts/login/',
      data: {'username': username, 'password': password},
    ));
    if (data['two_factor_required'] == true) {
      return (tokens: null, user: null, challenge: LoginChallenge.fromJson(data));
    }
    return _signedIn(data);
  }

  ({TokenPair? tokens, AppUser? user, LoginChallenge? challenge}) _signedIn(Map<String, dynamic> data) => (
        tokens: (access: toStr(data['access']), refresh: toStr(data['refresh'])),
        user: AppUser.fromJson(asMap(data['user'])),
        challenge: null,
      );

  Future<({TokenPair? tokens, AppUser? user, LoginChallenge? challenge})> verifyLoginCode(
    String challenge,
    String code,
  ) async =>
      _signedIn(asMap(await _client.post(
        'accounts/login/verify-code/',
        data: {'challenge': challenge, 'code': code},
      )));

  Future<LoginChallenge> resendLoginCode(String challenge) async => LoginChallenge.fromJson(
      asMap(await _client.post('accounts/login/resend-code/', data: {'challenge': challenge})));

  /// Texts a code to the phone on the account. Returns the code in DEBUG.
  Future<String?> sendPhoneCode() async {
    final data = await _client.post('accounts/phone/send-code/');
    return data is Map ? toStrOrNull(data['debug_otp']) : null;
  }

  Future<AppUser> verifyPhone(String code) async =>
      AppUser.fromJson(asMap(await _client.post('accounts/phone/verify/', data: {'code': code})));

  /// [method] is NONE, EMAIL or SMS.
  Future<AppUser> setTwoFactor(String method, String password) async => AppUser.fromJson(asMap(
      await _client.post('accounts/two-factor/', data: {'method': method, 'password': password})));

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

  /// Sends a new sign-up code. Returns the code when the server runs in DEBUG.
  Future<String?> resendOtp(int userId) async {
    final data = await _client.post('accounts/resend-otp/', data: {'user_id': userId});
    return data is Map ? toStrOrNull(data['debug_otp']) : null;
  }

  Future<AppUser> me() async =>
      AppUser.fromJson(asMap(await _client.get('accounts/me/')));

  /// Any of [fullName], [email], [phone]; null fields are left unchanged.
  Future<AppUser> updateProfile({String? fullName, String? email, String? phone}) async {
    final data = await _client.patch('accounts/me/', data: {
      'full_name': ?fullName,
      'email': ?email,
      'phone': ?phone,
    });
    return AppUser.fromJson(asMap(data));
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    await _client.post('accounts/change-password/', data: {
      'old_password': oldPassword,
      'new_password': newPassword,
    });
  }

  Future<void> deleteAccount(String password) async {
    await _client.post('accounts/delete-account/', data: {'password': password});
  }

  Future<void> logout(String refreshToken) async {
    await _client.post('accounts/logout/', data: {'refresh': refreshToken});
  }

  // ------------------------------------------------------------- addresses

  Future<List<Address>> addresses() async =>
      ApiClient.results(await _client.get('accounts/addresses/', query: _all))
          .map(Address.fromJson)
          .toList();

  Future<Address> addAddress({required String address, String label = '', bool makeDefault = false}) async =>
      Address.fromJson(asMap(await _client.post('accounts/addresses/', data: {
        'address': address,
        'label': label,
        if (makeDefault) 'is_default': true,
      })));

  Future<void> updateAddress(int id, {required String address, required String label}) async {
    await _client.patch('accounts/addresses/$id/', data: {'address': address, 'label': label});
  }

  Future<void> deleteAddress(int id) async {
    await _client.delete('accounts/addresses/$id/');
  }

  Future<void> setDefaultAddress(int id) async {
    await _client.post('accounts/addresses/$id/set-default/');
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
      'category': ?category,
      'seller': ?seller,
    });
    return ApiClient.results(data).map(Product.fromJson).toList();
  }

  Future<Product> product(int id) async =>
      Product.fromJson(asMap(await _client.get('marketplace/products/$id/')));

  /// [withMarkets] leaves out states that have no markets yet.
  Future<List<Place>> states({bool withMarkets = false}) async => ApiClient.results(
          await _client.get('marketplace/states/',
              query: {..._all, if (withMarkets) 'with_markets': 1}))
      .map(Place.fromJson)
      .toList();

  /// [withMarkets] leaves out LGAs that have no markets yet.
  Future<List<Place>> lgas(int stateId, {bool withMarkets = false}) async =>
      ApiClient.results(await _client.get('marketplace/lgas/',
              query: {..._all, 'state': stateId, if (withMarkets) 'with_markets': 1}))
          .map(Place.fromJson)
          .toList();

  Future<List<Place>> markets(int lgaId) async => ApiClient.results(await _client
          .get('marketplace/markets/', query: {..._all, 'lga': lgaId}))
      .map(Place.fromJson)
      .toList();

  Future<List<PromoSlide>> banners() async {
    final data = await _client.get('marketplace/banners/');
    return ApiClient.results(data).map(PromoSlide.fromJson).toList();
  }

  // ---------------------------------------------------------------- stores

  Future<StoreProfile> store(int sellerId) async =>
      StoreProfile.fromJson(asMap(await _client.get('marketplace/stores/$sellerId/')));

  Future<List<StoreReview>> storeReviews(int sellerId) async => ApiClient.results(
          await _client.get('marketplace/stores/$sellerId/reviews/', query: _all))
      .map(StoreReview.fromJson)
      .toList();

  Future<StoreProfile> myStore() async =>
      StoreProfile.fromJson(asMap(await _client.get('marketplace/my-store/')));

  /// [body] uses the backend's field names (store_name, opens_at, is_open...).
  Future<StoreProfile> updateMyStore(Map<String, dynamic> body) async =>
      StoreProfile.fromJson(asMap(await _client.patch('marketplace/my-store/', data: body)));

  /// Uploads a new logo and/or banner.
  Future<StoreProfile> uploadStoreImages({String? logoPath, String? bannerPath}) async {
    final form = FormData.fromMap({
      if (logoPath != null)
        'logo': await MultipartFile.fromFile(logoPath, filename: _fileName(logoPath)),
      if (bannerPath != null)
        'banner': await MultipartFile.fromFile(bannerPath, filename: _fileName(bannerPath)),
    });
    return StoreProfile.fromJson(asMap(await _client.patch('marketplace/my-store/', data: form)));
  }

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

  /// Note (and optional photo) about the package, shown to the customer.
  Future<void> postDeliveryUpdate(int orderId, String note, {String? photoPath}) async {
    final Object body = photoPath == null
        ? {'note': note}
        : FormData.fromMap({
            'note': note,
            'photo': await MultipartFile.fromFile(photoPath, filename: _fileName(photoPath)),
          });
    await _client.post('orders/rider-orders/$orderId/updates/', data: body);
  }

  Future<void> sendRiderLocation(int orderId, double latitude, double longitude) async {
    await _client.post('orders/rider-orders/$orderId/location/', data: {
      // The backend keeps 6 decimal places (about 10 cm).
      'latitude': latitude.toStringAsFixed(6),
      'longitude': longitude.toStringAsFixed(6),
    });
  }

  /// Customer review of a delivered order. [productRatings] maps product id to stars.
  Future<void> reviewOrder(
    int orderId, {
    required int storeRating,
    int? riderRating,
    String comment = '',
    Map<int, int> productRatings = const {},
  }) async {
    await _client.post('orders/my-orders/$orderId/review/', data: {
      'store_rating': storeRating,
      'rider_rating': ?riderRating,
      'comment': comment,
      'products': [
        for (final e in productRatings.entries) {'product': e.key, 'rating': e.value},
      ],
    });
  }

  // -------------------------------------------------------------- payments

  /// null when the bank details haven't been set on the server yet.
  Future<BankDetails?> bankDetails() async {
    try {
      final data = await _client.get('payments/bank-details/');
      return data is Map ? BankDetails.fromJson(asMap(data)) : null;
    } on ApiException catch (e) {
      if (e.statusCode == 503) return null;
      rethrow;
    }
  }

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

  // --------------------------------------------------------------- support
  Future<List<SupportTicket>> tickets() async =>
      ApiClient.results(await _client.get('support/tickets/')).map(SupportTicket.fromJson).toList();

  Future<SupportTicket> ticket(int id) async =>
      SupportTicket.fromJson(asMap(await _client.get('support/tickets/$id/')));

  Future<SupportTicket> openTicket({
    required String subject,
    required String category,
    required String message,
    int? orderId,
    String? photoPath,
  }) async {
    final fields = <String, dynamic>{
      'subject': subject,
      'category': category,
      'message': message,
      'order': ?orderId,
    };
    final Object body = photoPath == null
        ? fields
        : FormData.fromMap({
            ...fields,
            'attachment': await MultipartFile.fromFile(photoPath, filename: _fileName(photoPath)),
          });
    return SupportTicket.fromJson(asMap(await _client.post('support/tickets/', data: body)));
  }

  Future<SupportTicket> replyToTicket(int id, String text, {String? photoPath}) async {
    final Object body = photoPath == null
        ? {'body': text}
        : FormData.fromMap({
            'body': text,
            'attachment': await MultipartFile.fromFile(photoPath, filename: _fileName(photoPath)),
          });
    return SupportTicket.fromJson(asMap(await _client.post('support/tickets/$id/messages/', data: body)));
  }

  /// One message to the Oyuki Assistant (an empty message gets the greeting).
  Future<BotAnswer> askAssistant(String message, List<ChatTurn> history) async =>
      BotAnswer.fromJson(asMap(await _client.post('support/chat/', data: {
        'message': message,
        'history': [for (final t in history) t.toJson()],
      })));

  /// "Talk to a person": the chat becomes a support ticket.
  Future<SupportTicket> handOffChat(List<ChatTurn> history, {int? orderId}) async =>
      SupportTicket.fromJson(asMap(await _client.post('support/chat/handoff/', data: {
        'history': [for (final t in history) t.toJson()],
        'order': ?orderId,
      })));

  Future<SupportTicket> closeTicket(int id) async =>
      SupportTicket.fromJson(asMap(await _client.post('support/tickets/$id/close/')));

  static String _fileName(String path) => path.split(RegExp(r'[\\/]')).last;
}
