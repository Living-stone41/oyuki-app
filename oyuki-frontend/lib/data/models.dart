import '../core/api/json.dart';

/// Order statuses used by the backend (orders/models.py).
class OrderStatuses {
  OrderStatuses._();
  static const pending = 'PENDING';
  static const accepted = 'ACCEPTED';
  static const rejected = 'REJECTED';
  static const assigned = 'ASSIGNED';
  static const outForDelivery = 'OUT_FOR_DELIVERY';
  static const delivered = 'DELIVERED';
  static const cancelled = 'CANCELLED';
}

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.email,
    required this.phone,
    required this.role,
    required this.status,
    this.fullName = '',
    this.phoneVerified = false,
    this.twoFactorMethod = 'NONE',
    this.smsCodesAvailable = false,
  });

  final int id;
  final String username;
  final String fullName;
  final bool phoneVerified;

  /// NONE, EMAIL or SMS (two-step login).
  final String twoFactorMethod;

  /// False until Oyuki sets up an SMS company ("Coming soon" in the app).
  final bool smsCodesAvailable;
  final String email;
  final String? phone;
  final String role;
  final String status;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: toInt(j['id']),
        username: toStr(j['username']),
        fullName: toStr(j['full_name']).trim(),
        phoneVerified: j['phone_verified'] == true,
        twoFactorMethod: toStrOrNull(j['two_factor_method']) ?? 'NONE',
        smsCodesAvailable: j['sms_codes_available'] == true,
        email: toStr(j['email']),
        phone: toStrOrNull(j['phone']),
        role: toStr(j['role']),
        status: toStr(j['status']),
      );

  /// Full name when set, otherwise the username.
  String get displayName => fullName.isNotEmpty ? fullName : username;

  bool get isCustomer => role == 'CUSTOMER';
  bool get isSeller => role == 'SELLER';
  bool get isRider => role == 'RIDER';

  /// The first screen for this role.
  String get homePath => switch (role) {
        'CUSTOMER' => '/customer',
        'SELLER' => '/seller',
        'RIDER' => '/rider',
        _ => '/unsupported',
      };

  String get roleLabel => switch (role) {
        'CUSTOMER' => 'Customer',
        'SELLER' => 'Seller',
        'RIDER' => 'Rider',
        'ADMIN' => 'Admin',
        'ACCOUNT_OFFICER' => 'Account officer',
        'LOGISTICS_ADMIN' => 'Logistics admin',
        'MARKET_AGENT' => 'Market agent',
        'MARKET_SUPERVISOR' => 'Market supervisor',
        'MARKETER' => 'Marketer',
        _ => role,
      };
}

class ProductCategory {
  const ProductCategory({required this.id, required this.name, this.image});
  final int id;
  final String name;

  /// Picture uploaded in Django admin (optional).
  final String? image;

  factory ProductCategory.fromJson(Map<String, dynamic> j) => ProductCategory(
        id: toInt(j['id']),
        name: toStr(j['name']),
        image: toStrOrNull(j['image']),
      );
}

/// A State, LGA or Market (all have an id and a name).
class Place {
  const Place({required this.id, required this.name, this.marketCount});
  final int id;
  final String name;

  /// Markets in this state/LGA, when the server sends it (null = unknown).
  final int? marketCount;

  /// True when we know this state/LGA has no markets yet.
  bool get hasNoMarkets => marketCount == 0;

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: toInt(j['id']),
        name: toStr(j['name']),
        marketCount: toIntOrNull(j['market_count']),
      );
}

class ProductImage {
  const ProductImage({required this.id, required this.url});
  final int id;
  final String url;
}

/// Works for both the list shape and the detail shape of a product.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.unit,
    required this.quantityAvailable,
    required this.sellerId,
    required this.sellerName,
    required this.categoryName,
    required this.categoryId,
    required this.marketId,
    required this.marketName,
    required this.thumbnail,
    required this.images,
    required this.isActive,
    required this.createdAt,
    this.preparationMinutes,
    this.storeIsOpen = true,
    this.rating,
    this.reviewCount = 0,
  });

  final int id;
  final String name;
  final String description;
  final double price;
  final String unit;
  final int quantityAvailable;
  final int? sellerId;

  /// The store's name (falls back to the seller's username).
  final String sellerName;
  final String categoryName;
  final int? categoryId;
  final int? marketId;
  final String? marketName;
  final String? thumbnail;
  final List<ProductImage> images;
  final bool isActive;
  final DateTime? createdAt;
  final int? preparationMinutes;
  final bool storeIsOpen;

  /// Average star rating (1-5), null when nobody has rated it yet.
  final double? rating;
  final int reviewCount;

  bool get inStock => quantityAvailable > 0;

  /// In stock and the store is taking orders.
  bool get canOrder => inStock && storeIsOpen;

  factory Product.fromJson(Map<String, dynamic> j) {
    final images = asMapList(j['images'])
        .map((m) => ProductImage(id: toInt(m['id']), url: toStr(m['image'])))
        .where((image) => image.url.isNotEmpty)
        .toList();
    return Product(
      id: toInt(j['id']),
      name: toStr(j['name']),
      description: toStr(j['description']),
      price: toDouble(j['price']),
      unit: toStr(j['unit']),
      quantityAvailable: toInt(j['quantity_available']),
      sellerId: toIntOrNull(j['seller']),
      sellerName: toStrOrNull(j['store_name']) ?? toStr(j['seller_name']),
      categoryName: toStr(j['category_name']),
      categoryId: toIntOrNull(j['category']),
      marketId: toIntOrNull(j['market']),
      marketName: toStrOrNull(j['market_name']),
      thumbnail: toStrOrNull(j['thumbnail']) ??
          (images.isNotEmpty ? images.first.url : null),
      images: images,
      isActive: j['is_active'] != false,
      createdAt: toDate(j['created_at']),
      preparationMinutes: toIntOrNull(j['preparation_time_minutes']),
      storeIsOpen: j['store_is_open'] != false,
      rating: j['rating'] == null ? null : toDouble(j['rating']),
      reviewCount: toInt(j['review_count']),
    );
  }
}

class WishlistItem {
  const WishlistItem({required this.id, required this.productId, required this.product});
  final int id;
  final int productId;
  final Product product;

  factory WishlistItem.fromJson(Map<String, dynamic> j) => WishlistItem(
        id: toInt(j['id']),
        productId: toInt(j['product']),
        product: Product.fromJson(asMap(j['product_detail'])),
      );
}

class CartItem {
  const CartItem({
    required this.id,
    required this.productId,
    required this.product,
    required this.quantity,
    required this.lineTotal,
  });

  final int id;
  final int productId;
  final Product product;
  final int quantity;
  final double lineTotal;

  factory CartItem.fromJson(Map<String, dynamic> j) => CartItem(
        id: toInt(j['id']),
        productId: toInt(j['product']),
        product: Product.fromJson(asMap(j['product_detail'])),
        quantity: toInt(j['quantity']),
        lineTotal: toDouble(j['line_total']),
      );
}

class Cart {
  const Cart({required this.items, required this.subtotal});
  final List<CartItem> items;
  final double subtotal;

  static const empty = Cart(items: [], subtotal: 0);

  bool get isEmpty => items.isEmpty;
  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);

  factory Cart.fromJson(Map<String, dynamic> j) => Cart(
        items: asMapList(j['items']).map(CartItem.fromJson).toList(),
        subtotal: toDouble(j['subtotal']),
      );
}

class OrderItem {
  const OrderItem({
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
  });

  final int productId;
  final String productName;
  final double unitPrice;
  final int quantity;
  final double lineTotal;

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
        productId: toInt(j['product']),
        productName: toStr(j['product_name']),
        unitPrice: toDouble(j['unit_price']),
        quantity: toInt(j['quantity']),
        lineTotal: toDouble(j['line_total']),
      );
}

class StatusEntry {
  const StatusEntry({
    required this.status,
    required this.changedBy,
    required this.note,
    required this.createdAt,
  });

  final String status;
  final String? changedBy;
  final String note;
  final DateTime? createdAt;

  factory StatusEntry.fromJson(Map<String, dynamic> j) => StatusEntry(
        status: toStr(j['status']),
        changedBy: toStrOrNull(j['changed_by_name']),
        note: toStr(j['note']),
        createdAt: toDate(j['created_at']),
      );
}

class Order {
  const Order({
    required this.id,
    required this.customerName,
    required this.sellerName,
    required this.riderName,
    required this.status,
    required this.deliveryAddress,
    required this.deliveryFee,
    required this.subtotal,
    required this.total,
    required this.paymentStatus,
    required this.rejectReason,
    required this.items,
    required this.history,
    required this.createdAt,
    this.customerPhone,
    this.riderPhone,
    this.deliveryUpdates = const [],
    this.riderLocation,
    this.review,
    this.canReview = false,
  });

  final int id;
  final String customerName;
  final String sellerName;
  final String? riderName;
  final String status;
  final String deliveryAddress;
  final double deliveryFee;
  final double subtotal;
  final double total;
  final String? paymentStatus;
  final String rejectReason;
  final List<OrderItem> items;
  final List<StatusEntry> history;
  final DateTime? createdAt;
  final String? customerPhone;
  final String? riderPhone;

  /// Notes and photos the rider posted about the package.
  final List<DeliveryUpdate> deliveryUpdates;

  /// Only set while the order is out for delivery.
  final RiderLocation? riderLocation;
  final OrderReview? review;
  final bool canReview;

  bool get isFinished => status == OrderStatuses.delivered ||
      status == OrderStatuses.rejected ||
      status == OrderStatuses.cancelled;

  bool get isClosedWithoutDelivery =>
      status == OrderStatuses.rejected || status == OrderStatuses.cancelled;

  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);

  String get itemsSummary {
    if (items.isEmpty) return 'No items';
    final first = '${items.first.quantity} × ${items.first.productName}';
    return items.length == 1 ? first : '$first + ${items.length - 1} more';
  }

  /// When the order last reached [status], from its history.
  DateTime? timeOf(String status) {
    DateTime? found;
    for (final entry in history) {
      if (entry.status == status) found = entry.createdAt;
    }
    return found;
  }

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: toInt(j['id']),
        customerName: toStr(j['customer_name']),
        sellerName: toStrOrNull(j['store_name']) ?? toStr(j['seller_name']),
        riderName: toStrOrNull(j['rider_name']),
        status: toStr(j['status']),
        deliveryAddress: toStr(j['delivery_address']),
        deliveryFee: toDouble(j['delivery_fee']),
        subtotal: toDouble(j['subtotal']),
        total: toDouble(j['total']),
        paymentStatus: toStrOrNull(j['payment_status']),
        rejectReason: toStr(j['reject_reason']),
        items: asMapList(j['items']).map(OrderItem.fromJson).toList(),
        history: asMapList(j['status_history']).map(StatusEntry.fromJson).toList(),
        createdAt: toDate(j['created_at']),
        customerPhone: toStrOrNull(j['customer_phone']),
        riderPhone: toStrOrNull(j['rider_phone']),
        deliveryUpdates: asMapList(j['delivery_updates']).map(DeliveryUpdate.fromJson).toList(),
        riderLocation: j['rider_location'] is Map
            ? RiderLocation.fromJson(asMap(j['rider_location']))
            : null,
        review: j['review'] is Map ? OrderReview.fromJson(asMap(j['review'])) : null,
        canReview: j['can_review'] == true,
      );
}

class DeliveryUpdate {
  const DeliveryUpdate({
    required this.id,
    required this.note,
    required this.photo,
    required this.riderName,
    required this.createdAt,
  });

  final int id;
  final String note;
  final String? photo;
  final String? riderName;
  final DateTime? createdAt;

  factory DeliveryUpdate.fromJson(Map<String, dynamic> j) => DeliveryUpdate(
        id: toInt(j['id']),
        note: toStr(j['note']),
        photo: toStrOrNull(j['photo']),
        riderName: toStrOrNull(j['rider_name']),
        createdAt: toDate(j['created_at']),
      );
}

class RiderLocation {
  const RiderLocation({required this.latitude, required this.longitude, required this.updatedAt});

  final double latitude;
  final double longitude;
  final DateTime? updatedAt;

  factory RiderLocation.fromJson(Map<String, dynamic> j) => RiderLocation(
        latitude: toDouble(j['latitude']),
        longitude: toDouble(j['longitude']),
        updatedAt: toDate(j['updated_at']),
      );
}

class OrderReview {
  const OrderReview({
    required this.storeRating,
    required this.riderRating,
    required this.comment,
    required this.createdAt,
  });

  final int storeRating;
  final int? riderRating;
  final String comment;
  final DateTime? createdAt;

  factory OrderReview.fromJson(Map<String, dynamic> j) => OrderReview(
        storeRating: toInt(j['store_rating']),
        riderRating: toIntOrNull(j['rider_rating']),
        comment: toStr(j['comment']),
        createdAt: toDate(j['created_at']),
      );
}

class Payment {
  const Payment({
    required this.id,
    required this.orderId,
    required this.reference,
    required this.method,
    required this.amount,
    required this.status,
    required this.proofUrl,
    required this.confirmedAt,
    required this.createdAt,
  });

  final int id;
  final int orderId;
  final String reference;
  final String method;
  final double amount;
  final String status;
  final String? proofUrl;
  final DateTime? confirmedAt;
  final DateTime? createdAt;

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: toInt(j['id']),
        orderId: toInt(j['order']),
        reference: toStr(j['reference']),
        method: toStr(j['method']),
        amount: toDouble(j['amount']),
        status: toStr(j['status']),
        proofUrl: toStrOrNull(j['proof_of_payment']),
        confirmedAt: toDate(j['confirmed_at']),
        createdAt: toDate(j['created_at']),
      );
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.entityType,
    required this.entityId,
    required this.isRead,
    required this.createdAt,
  });

  final int id;
  final String type;
  final String title;
  final String message;
  final String entityType;
  final int? entityId;
  final bool isRead;
  final DateTime? createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: toInt(j['id']),
        type: toStr(j['notification_type']),
        title: toStr(j['title']),
        message: toStr(j['message']),
        entityType: toStr(j['related_entity_type']),
        entityId: toIntOrNull(j['related_entity_id']),
        isRead: j['is_read'] == true,
        createdAt: toDate(j['created_at']),
      );
}

/// A saved delivery address (accounts/addresses/).
class Address {
  const Address({
    required this.id,
    required this.label,
    required this.address,
    required this.isDefault,
  });

  final int id;
  final String label;
  final String address;
  final bool isDefault;

  String get title => label.isNotEmpty ? label : (isDefault ? 'Default address' : 'Address');

  factory Address.fromJson(Map<String, dynamic> j) => Address(
        id: toInt(j['id']),
        label: toStr(j['label']),
        address: toStr(j['address']),
        isDefault: j['is_default'] == true,
      );
}

/// Where customers send bank-transfer payments (payments/bank-details/).
class BankDetails {
  const BankDetails({required this.bankName, required this.accountName, required this.accountNumber});

  final String bankName;
  final String accountName;
  final String accountNumber;

  factory BankDetails.fromJson(Map<String, dynamic> j) => BankDetails(
        bankName: toStr(j['bank_name']),
        accountName: toStr(j['account_name']),
        accountNumber: toStr(j['account_number']),
      );
}

typedef Clock = ({int hour, int minute});

/// "08:00:00" -> (hour: 8, minute: 0). null when empty.
Clock? parseClock(dynamic value) {
  final parts = toStr(value).split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return (hour: h, minute: m);
}

/// A seller's store, used both for the seller's own settings
/// (`marketplace/my-store/`) and the public store page (`marketplace/stores/<id>/`).
class StoreProfile {
  const StoreProfile({
    required this.sellerId,
    required this.storeName,
    required this.description,
    required this.logo,
    required this.banner,
    required this.phone,
    required this.address,
    required this.opensAt,
    required this.closesAt,
    required this.isOpen,
    required this.preparationMinutes,
    required this.rating,
    required this.reviewCount,
    required this.productCount,
  });

  final int? sellerId;
  final String storeName;
  final String description;
  final String? logo;
  final String? banner;

  /// Only in the seller's own view.
  final String phone;
  final String address;

  final Clock? opensAt;
  final Clock? closesAt;
  final bool isOpen;
  final int? preparationMinutes;
  final double? rating;
  final int reviewCount;
  final int? productCount;

  bool get hasHours => opensAt != null && closesAt != null;

  factory StoreProfile.fromJson(Map<String, dynamic> j) => StoreProfile(
        sellerId: toIntOrNull(j['seller_id']),
        storeName: toStr(j['store_name']),
        description: toStr(j['description']),
        logo: toStrOrNull(j['logo']),
        banner: toStrOrNull(j['banner']),
        phone: toStr(j['phone']),
        address: toStr(j['address']),
        opensAt: parseClock(j['opens_at']),
        closesAt: parseClock(j['closes_at']),
        isOpen: j['is_open'] != false,
        preparationMinutes: toIntOrNull(j['preparation_time_minutes']),
        rating: j['rating'] == null ? null : toDouble(j['rating']),
        reviewCount: toInt(j['review_count']),
        productCount: toIntOrNull(j['product_count']),
      );
}

class StoreReview {
  const StoreReview({
    required this.id,
    required this.rating,
    required this.comment,
    required this.customerName,
    required this.createdAt,
  });

  final int id;
  final int rating;
  final String comment;
  final String customerName;
  final DateTime? createdAt;

  factory StoreReview.fromJson(Map<String, dynamic> j) => StoreReview(
        id: toInt(j['id']),
        rating: toInt(j['rating']),
        comment: toStr(j['comment']),
        customerName: toStr(j['customer_name']),
        createdAt: toDate(j['created_at']),
      );
}

/// Home-screen promotion slide, managed in Django admin.
class PromoSlide {
  const PromoSlide({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.image,
    required this.linkType,
    required this.linkId,
  });

  final int id;
  final String title;
  final String subtitle;
  final String? image;

  /// NONE, CATEGORY, PRODUCT or STORE.
  final String linkType;
  final int? linkId;

  factory PromoSlide.fromJson(Map<String, dynamic> j) => PromoSlide(
        id: toInt(j['id']),
        title: toStr(j['title']),
        subtitle: toStr(j['subtitle']),
        image: toStrOrNull(j['image']),
        linkType: toStr(j['link_type']),
        linkId: toIntOrNull(j['link_id']),
      );
}

/// Login needs a code: the password was right, now the code we sent.
class LoginChallenge {
  const LoginChallenge({
    required this.challenge,
    required this.method,
    required this.sentTo,
    this.debugCode,
  });

  final String challenge;

  /// EMAIL or SMS.
  final String method;

  /// Masked email or phone the code went to.
  final String sentTo;

  /// Only when the server runs in DEBUG.
  final String? debugCode;

  factory LoginChallenge.fromJson(Map<String, dynamic> j) => LoginChallenge(
        challenge: toStr(j['challenge']),
        method: toStr(j['method']),
        sentTo: toStr(j['sent_to']),
        debugCode: toStrOrNull(j['debug_otp']),
      );
}

/// Support ticket categories, in the order shown in the app.
const ticketCategories = <(String, String)>[
  ('ORDER', 'An order'),
  ('PAYMENT', 'Payment'),
  ('DELIVERY', 'Delivery'),
  ('ACCOUNT', 'My account'),
  ('STORE', 'My store'),
  ('OTHER', 'Something else'),
];

String ticketCategoryLabel(String code) =>
    ticketCategories.firstWhere((c) => c.$1 == code, orElse: () => (code, code)).$2;

class TicketMessage {
  const TicketMessage({
    required this.id,
    required this.body,
    required this.attachment,
    required this.fromStaff,
    required this.senderName,
    required this.createdAt,
  });

  final int id;
  final String body;
  final String? attachment;
  final bool fromStaff;
  final String senderName;
  final DateTime? createdAt;

  factory TicketMessage.fromJson(Map<String, dynamic> j) => TicketMessage(
        id: toInt(j['id']),
        body: toStr(j['body']),
        attachment: toStrOrNull(j['attachment']),
        fromStaff: j['from_staff'] == true,
        senderName: toStr(j['sender_name']),
        createdAt: toDate(j['created_at']),
      );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    required this.category,
    required this.status,
    required this.orderId,
    required this.lastMessage,
    required this.lastMessageAt,
    required this.createdAt,
    required this.messages,
  });

  final int id;
  final String subject;
  final String category;

  /// OPEN (waiting for Oyuki), ANSWERED or CLOSED.
  final String status;
  final int? orderId;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;

  /// Empty in the list; filled when one ticket is loaded.
  final List<TicketMessage> messages;

  bool get isClosed => status == 'CLOSED';

  factory SupportTicket.fromJson(Map<String, dynamic> j) => SupportTicket(
        id: toInt(j['id']),
        subject: toStr(j['subject']),
        category: toStr(j['category']),
        status: toStr(j['status']),
        orderId: toIntOrNull(j['order']),
        lastMessage: toStr(j['last_message']),
        lastMessageAt: toDate(j['last_message_at']),
        createdAt: toDate(j['created_at']),
        messages: asMapList(j['messages']).map(TicketMessage.fromJson).toList(),
      );
}

/// One line in the Oyuki Assistant chat.
class ChatTurn {
  const ChatTurn({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;

  Map<String, dynamic> toJson() => {'from': fromUser ? 'user' : 'bot', 'text': text};
}

class BotAnswer {
  const BotAnswer({required this.reply, required this.suggestions, required this.offerHandoff});
  final String reply;
  final List<String> suggestions;

  /// Show "Talk to a person" prominently.
  final bool offerHandoff;

  factory BotAnswer.fromJson(Map<String, dynamic> j) => BotAnswer(
        reply: toStr(j['reply']),
        suggestions: [for (final s in (j['suggestions'] is List ? j['suggestions'] as List : const [])) toStr(s)],
        offerHandoff: j['offer_handoff'] == true,
      );
}
