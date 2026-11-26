import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/json.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Adds a product to the cart and reports the result.
Future<bool> addToCart(BuildContext context, WidgetRef ref, Product product, int quantity) async {
  try {
    await ref.read(apiProvider).addToCart(product.id, quantity);
    ref.invalidate(cartProvider);
    if (context.mounted) showSnack(context, '${product.name} added to your cart');
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, e, error: true);
    return false;
  }
}

/// Green bag icon with the number of items, opens the cart.
class CartButton extends ConsumerWidget {
  const CartButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartProvider).asData?.value.itemCount ?? 0;
    return IconButton(
      tooltip: 'Cart',
      onPressed: () => context.push('/customer/cart'),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor: AppColors.red,
        child: const Icon(Icons.shopping_bag_outlined, color: AppColors.green, size: 26),
      ),
    );
  }
}

/// Product card from the Figma search results: picture, name, store,
/// price and a green "+" that adds one to the cart.
class ProductCard extends ConsumerWidget {
  const ProductCard({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    return InkWell(
      borderRadius: BorderRadius.circular(kRadius),
      onTap: () => context.push('/customer/product/${p.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: NetImage(p.thumbnail, radius: kRadius, icon: Icons.eco_outlined),
                ),
                if (!p.inStock || !p.storeIsOpen)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Pill(p.inStock ? 'Store closed' : 'Sold out',
                        color: AppColors.red, background: AppColors.redSoft),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            p.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  p.sellerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
              if (p.reviewCount > 0) RatingLabel(rating: p.rating, count: 0, size: 11),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: naira(p.price),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    TextSpan(
                      text: '  per ${unitLabel(p.unit)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Add to cart',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                onPressed: p.canOrder ? () => addToCart(context, ref, p, 1) : null,
                icon: Icon(Icons.add_rounded,
                    size: 28, color: p.canOrder ? AppColors.green : AppColors.faint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Two-column product grid as a sliver.
class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.products});
  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 20,
        crossAxisSpacing: 16,
        mainAxisExtent: 236,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, i) => ProductCard(product: products[i]),
        childCount: products.length,
      ),
    );
  }
}

// ---------------------------------------------------------- category screen

class CategoryScreen extends ConsumerWidget {
  const CategoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const Text('CATEGORY', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          SearchBox(
            hint: 'Search kitchen, foods and farm fresh goods',
            onSubmitted: (q) {
              if (q.trim().isEmpty) return;
              ref.read(recentSearchesProvider.notifier).add(q);
              context.push('/customer/products?search=${Uri.encodeQueryComponent(q.trim())}');
            },
          ),
          const SizedBox(height: 28),
          categories.when(
            loading: () => const Padding(padding: EdgeInsets.all(40), child: LoadingView()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(categoriesProvider)),
            data: (items) => items.isEmpty
                ? const EmptyState(icon: Icons.category_outlined, title: 'No categories yet')
                : Wrap(
                    spacing: 6,
                    runSpacing: 14,
                    children: [
                      for (final c in items)
                        CategoryTile(
                          name: c.name,
                          imageUrl: c.image,
                          onTap: () => context.push(
                            '/customer/products?category=${c.id}&title=${Uri.encodeQueryComponent(c.name)}',
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------- product list / results

/// Products in a category, or search results opened from another screen.
class ProductListScreen extends ConsumerWidget {
  const ProductListScreen({super.key, this.category, this.search = '', this.title});

  final int? category;
  final String search;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProductQuery query = (search: search, category: category);
    final products = ref.watch(productsProvider(query));
    return Scaffold(
      appBar: AppBar(
        title: Text(title ?? (search.isNotEmpty ? 'Search' : 'Products')),
        actions: const [CartButton(), SizedBox(width: 4)],
      ),
      body: asyncView(
        products,
        onRetry: () => ref.invalidate(productsProvider(query)),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(productsProvider(query).future),
          child: CustomScrollView(
            slivers: [
              if (search.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Text('Showing results for “$search”',
                        style: const TextStyle(fontSize: 13)),
                  ),
                ),
              if (items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No products found',
                    message: 'Try another search or category.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: ProductGrid(products: items),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- store page

/// Figma "STORE PAGE": banner, logo, name, rating, hours and prep time,
/// then the store's items by category, plus a Reviews tab.
class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key, required this.sellerId, this.name});

  final int sellerId;
  final String? name;

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  String? _category; // null = All
  bool _showReviews = false;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeProvider(widget.sellerId)).asData?.value;
    final products = ref.watch(storeProductsProvider(widget.sellerId));
    final loaded = products.asData?.value ?? const <Product>[];
    final storeName = store?.storeName ??
        widget.name ??
        (loaded.isNotEmpty ? loaded.first.sellerName : 'Store');
    final categories = loaded.map((p) => p.categoryName).where((c) => c.isNotEmpty).toSet().toList()
      ..sort();
    final shown = _category == null ? loaded : loaded.where((p) => p.categoryName == _category).toList();
    final hours = hoursLabel(store?.opensAt, store?.closesAt);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(storeProvider(widget.sellerId));
          ref.invalidate(storeReviewsProvider(widget.sellerId));
          ref.invalidate(storeProductsProvider(widget.sellerId));
          await ref.read(storeProductsProvider(widget.sellerId).future);
        },
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 170,
              backgroundColor: AppColors.greenSoft,
              leading: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => context.pop(),
                    child: const Icon(Icons.chevron_left_rounded, color: AppColors.green),
                  ),
                ),
              ),
              actions: const [CartButton(), SizedBox(width: 4)],
              flexibleSpace: FlexibleSpaceBar(
                background: store?.banner != null
                    ? NetImage(store!.banner, radius: 0, icon: Icons.storefront_outlined)
                    : Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.greenSoft, Color(0xFFCFE6D8)],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          storeName.isEmpty ? '?' : storeName[0].toUpperCase(),
                          style: const TextStyle(
                            fontSize: 64,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green,
                          ),
                        ),
                      ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (store?.logo != null) ...[
                          NetImage(store!.logo, width: 44, height: 44, radius: 22,
                              icon: Icons.storefront_outlined),
                          const SizedBox(width: 10),
                        ],
                        Flexible(
                          child: Text(storeName,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.verified_rounded, color: AppColors.green, size: 16),
                        const Spacer(),
                        if (store != null)
                          InkWell(
                            onTap: () => setState(() => _showReviews = true),
                            child: RatingLabel(rating: store.rating, count: store.reviewCount),
                          ),
                      ],
                    ),
                    if (store != null && !store.isOpen) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.redSoft,
                          borderRadius: BorderRadius.circular(kRadius),
                        ),
                        child: const Text(
                          "This store is closed right now. You can browse, but you can't order until it opens.",
                          style: TextStyle(color: AppColors.red, fontSize: 13),
                        ),
                      ),
                    ],
                    if ((store?.description ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(store!.description,
                          style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        if (hours != null) _StoreFact(Icons.schedule_rounded, hours),
                        if (store?.preparationMinutes != null)
                          _StoreFact(Icons.timer_outlined,
                              'Ready in ${minutesLabel(store!.preparationMinutes!)}'),
                        _StoreFact(Icons.inventory_2_outlined,
                            '${loaded.length} ${loaded.length == 1 ? 'item' : 'items'}'),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _StoreTab(
                            label: 'All',
                            selected: !_showReviews && _category == null,
                            onTap: () => setState(() {
                              _showReviews = false;
                              _category = null;
                            }),
                          ),
                          for (final c in categories)
                            _StoreTab(
                              label: c,
                              selected: !_showReviews && _category == c,
                              onTap: () => setState(() {
                                _showReviews = false;
                                _category = c;
                              }),
                            ),
                          _StoreTab(
                            label: 'Reviews',
                            selected: _showReviews,
                            onTap: () => setState(() => _showReviews = true),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.divider),
                  ],
                ),
              ),
            ),
            if (_showReviews)
              _ReviewsSliver(sellerId: widget.sellerId)
            else
              ...products.when<List<Widget>>(
                loading: () => const [
                  SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: LoadingView())),
                ],
                error: (e, _) => [
                  SliverToBoxAdapter(
                    child: ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(storeProductsProvider(widget.sellerId)),
                    ),
                  ),
                ],
                data: (_) => [
                  if (shown.isEmpty)
                    const SliverToBoxAdapter(
                      child: EmptyState(icon: Icons.storefront_outlined, title: 'Nothing here yet'),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.divider),
                        itemBuilder: (context, i) => _StoreItemRow(product: shown[i]),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _StoreFact extends StatelessWidget {
  const _StoreFact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.green),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      );
}

/// Customer reviews of a store.
class _ReviewsSliver extends ConsumerWidget {
  const _ReviewsSliver({required this.sellerId});
  final int sellerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(storeReviewsProvider(sellerId));
    return reviews.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(40), child: LoadingView()),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: ErrorView(error: e, onRetry: () => ref.invalidate(storeReviewsProvider(sellerId))),
      ),
      data: (items) => items.isEmpty
          ? const SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.star_outline_rounded,
                title: 'No reviews yet',
                message: 'Customers can rate this store after their order is delivered.',
              ),
            )
          : SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(height: 24, color: AppColors.border),
                itemBuilder: (context, i) {
                  final r = items[i];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(r.customerName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text(formatDate(r.createdAt),
                              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      StarRow(r.rating),
                      if (r.comment.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(r.comment, style: const TextStyle(height: 1.4)),
                      ],
                    ],
                  );
                },
              ),
            ),
    );
  }
}

class _StoreTab extends StatelessWidget {
  const _StoreTab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14, bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.green : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(color: selected ? Colors.white : AppColors.muted, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

class _StoreItemRow extends StatelessWidget {
  const _StoreItemRow({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return InkWell(
      onTap: () => context.push('/customer/product/${p.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text(
                    p.description.isEmpty ? 'Sold per ${unitLabel(p.unit)}' : p.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    p.inStock ? naira(p.price) : '${naira(p.price)} · Sold out',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            NetImage(p.thumbnail, width: 128, height: 92, radius: 0, icon: Icons.eco_outlined),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- product page

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final int productId;

  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  int _quantity = 1;
  int _page = 0;
  bool _adding = false;
  bool _savingWish = false;

  Future<void> _toggleWishlist(WishlistItem? existing) async {
    setState(() => _savingWish = true);
    try {
      final api = ref.read(apiProvider);
      if (existing == null) {
        await api.addToWishlist(widget.productId);
      } else {
        await api.removeFromWishlist(existing.id);
      }
      ref.invalidate(wishlistProvider);
      await ref.read(wishlistProvider.future);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _savingWish = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = ref.watch(productProvider(widget.productId));
    final wishlist = ref.watch(wishlistProvider).asData?.value ?? const <WishlistItem>[];
    final saved = firstWhereOrNull(wishlist, (w) => w.productId == widget.productId);

    return Scaffold(
      body: asyncView(
        product,
        onRetry: () => ref.invalidate(productProvider(widget.productId)),
        data: (p) {
          final unit = unitLabel(p.unit);
          final presets = [2, 3, 4, 5, 6].where((q) => q <= p.quantityAvailable).toList();
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 340,
                backgroundColor: Colors.white,
                leading: _RoundIcon(icon: Icons.chevron_left_rounded, onTap: () => context.pop()),
                actions: [
                  _RoundIcon(
                    icon: saved == null ? Icons.favorite_border_rounded : Icons.favorite_rounded,
                    color: saved == null ? AppColors.green : AppColors.red,
                    onTap: _savingWish ? null : () => _toggleWishlist(saved),
                  ),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: _Gallery(
                    images: p.images.isEmpty ? [p.thumbnail] : p.images.map((i) => i.url).toList(),
                    page: _page,
                    onPage: (i) => setState(() => _page = i),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                sliver: SliverList.list(
                  children: [
                    Text(p.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    RatingLabel(rating: p.rating, count: p.reviewCount),
                    if (!p.storeIsOpen) ...[
                      const SizedBox(height: 10),
                      const Text(
                        "This store is closed right now, so you can't order this item yet.",
                        style: TextStyle(color: AppColors.red, fontSize: 13),
                      ),
                    ],
                    if (p.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(p.description,
                          style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
                    ],
                    const SizedBox(height: 10),
                    Text.rich(TextSpan(children: [
                      TextSpan(
                        text: naira(p.price),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: ' per $unit',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ])),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 18,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InkWell(
                          onTap: p.sellerId == null
                              ? null
                              : () => context.push(
                                  '/customer/store/${p.sellerId}?name=${Uri.encodeQueryComponent(p.sellerName)}'),
                          child: _InfoChip(Icons.storefront_outlined, p.sellerName, link: p.sellerId != null),
                        ),
                        _InfoChip(
                          Icons.inventory_2_outlined,
                          p.inStock
                              ? '${p.quantityAvailable} ${unitLabel(p.unit, quantity: p.quantityAvailable)} left'
                              : 'Out of stock',
                        ),
                        if (p.marketName != null) _InfoChip(Icons.location_on_outlined, p.marketName!),
                        if (p.preparationMinutes != null)
                          _InfoChip(Icons.timer_outlined, 'Ready in ${minutesLabel(p.preparationMinutes!)}'),
                      ],
                    ),
                    if (presets.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          for (final q in presets)
                            _QtyChip(
                              label: '$q${p.unit == 'KG' ? 'kg' : ' ${unitLabel(p.unit, quantity: q)}'}',
                              selected: _quantity == q,
                              onTap: () => setState(() => _quantity = q),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Material(
                        color: AppColors.green,
                        borderRadius: BorderRadius.circular(kRadius),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(kRadius),
                          onTap: () => context.push('/customer/cart'),
                          child: const SizedBox(
                            width: 64,
                            height: 48,
                            child: Icon(Icons.shopping_bag_outlined, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: product.asData == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Builder(builder: (context) {
                  final p = product.asData!.value;
                  final max = p.quantityAvailable < 1 ? 1 : p.quantityAvailable;
                  return Row(
                    children: [
                      IconButton(
                        onPressed: p.inStock && _quantity > 1
                            ? () => setState(() => _quantity--)
                            : null,
                        icon: const Icon(Icons.remove_rounded, color: AppColors.green),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text(
                          p.unit == 'KG' ? '${_quantity}kg' : '$_quantity',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
                        ),
                      ),
                      IconButton(
                        onPressed: p.inStock && _quantity < max
                            ? () => setState(() => _quantity++)
                            : null,
                        icon: const Icon(Icons.add_rounded, color: AppColors.green),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PrimaryButton(
                          label: !p.storeIsOpen
                              ? 'Store closed'
                              : (p.inStock ? 'Add to cart' : 'Out of stock'),
                          loading: _adding,
                          onPressed: p.canOrder
                              ? () async {
                                  setState(() => _adding = true);
                                  await addToCart(context, ref, p, _quantity);
                                  if (mounted) setState(() => _adding = false);
                                }
                              : null,
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap, this.color = AppColors.green});
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 1,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Icon(icon, color: color)),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.icon, this.text, {this.link = false});
  final IconData icon;
  final String text;
  final bool link;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: AppColors.green),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            decoration: link ? TextDecoration.underline : null,
            decorationColor: AppColors.green,
          ),
        ),
      ],
    );
  }
}

class _QtyChip extends StatelessWidget {
  const _QtyChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.green : Colors.white,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.green),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.greenDark,
          ),
        ),
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.images, required this.page, required this.onPage});

  final List<String?> images;
  final int page;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PageView.builder(
          itemCount: images.length,
          onPageChanged: onPage,
          itemBuilder: (context, i) => NetImage(images[i], radius: 0, icon: Icons.eco_outlined),
        ),
        if (images.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < images.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == page ? AppColors.green : Colors.white,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
