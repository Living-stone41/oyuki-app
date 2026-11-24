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
  });

  final int id;
  final String username;
  final String email;
  final String? phone;
  final String role;
  final String status;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: toInt(j['id']),
        username: toStr(j['username']),
        email: toStr(j['email']),
        phone: toStrOrNull(j['phone']),
        role: toStr(j['role']),
        status: toStr(j['status']),
      );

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
  const ProductCategory({required this.id, required this.name});
  final int id;
  final String name;

  factory ProductCategory.fromJson(Map<String, dynamic> j) =>
      ProductCategory(id: toInt(j['id']), name: toStr(j['name']));
}

/// A State, LGA or Market (all have an id and a name).
class Place {
  const Place({required this.id, required this.name});
  final int id;
  final String name;

  factory Place.fromJson(Map<String, dynamic> j) =>
      Place(id: toInt(j['id']), name: toStr(j['name']));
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
  });

  final int id;
  final String name;
  final String description;
  final double price;
  final String unit;
  final int quantityAvailable;
  final int? sellerId;
  final String sellerName;
  final String categoryName;
  final int? categoryId;
  final int? marketId;
  final String? marketName;
  final String? thumbnail;
  final List<ProductImage> images;
  final bool isActive;
  final DateTime? createdAt;

  bool get inStock => quantityAvailable > 0;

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
      sellerName: toStr(j['seller_name']),
      categoryName: toStr(j['category_name']),
      categoryId: toIntOrNull(j['category']),
      marketId: toIntOrNull(j['market']),
      marketName: toStrOrNull(j['market_name']),
      thumbnail: toStrOrNull(j['thumbnail']) ??
          (images.isNotEmpty ? images.first.url : null),
      images: images,
      isActive: j['is_active'] != false,
      createdAt: toDate(j['created_at']),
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
        sellerName: toStr(j['seller_name']),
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
