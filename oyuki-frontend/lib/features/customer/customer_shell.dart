import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/brand.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import '../shared/order_widgets.dart';
import 'account_screens.dart';
import 'product_screens.dart';

/// Customer app: Home, Search, Orders, Wallet, Profile (Figma navigation).
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  late int _index = widget.initialTab.clamp(0, 4).toInt();

  @override
  void didUpdateWidget(CustomerShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 4).toInt();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          CustomerHomeTab(onSearch: () => setState(() => _index = 1)),
          const SearchTab(),
          const CustomerOrdersTab(),
          const WalletTab(),
          const CustomerProfileTab(),
        ],
      ),
      bottomNavigationBar: FloatingNavBar(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          NavItem(Icons.search_rounded, Icons.saved_search_rounded, 'Search'),
          NavItem(Icons.shopping_bag_outlined, Icons.shopping_bag_rounded, 'Orders'),
          NavItem(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Wallet'),
          NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- home tab

/// Home isn't in the Figma export, so it's built from the design's
/// components: location row, search box, category tiles, product cards.
class CustomerHomeTab extends ConsumerWidget {
  const CustomerHomeTab({super.key, required this.onSearch});

  final VoidCallback onSearch;

  static const ProductQuery _latest = (search: '', category: null);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final categories = ref.watch(categoriesProvider);
    final products = ref.watch(productsProvider(_latest));
    final saved = ref.watch(addressesProvider).asData?.value ?? const <Address>[];
    final past = ref.watch(pastAddressesProvider);
    final deliverTo = saved.isNotEmpty ? saved.first.address : (past.isEmpty ? null : past.first);

    Future<void> refresh() async {
      ref.invalidate(categoriesProvider);
      ref.invalidate(bannersProvider);
      ref.invalidate(addressesProvider);
      ref.invalidate(cartProvider);
      ref.invalidate(myOrdersProvider);
      ref.invalidate(unreadCountProvider);
      ref.invalidate(productsProvider(_latest));
      await ref.read(productsProvider(_latest).future);
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2, right: 10),
                      child: OyukiLogo(size: 34),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${greeting()}, ${user?.displayName ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.location_on, color: AppColors.green, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: InkWell(
                                  onTap: () => context.push('/customer/addresses'),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        deliverTo ?? 'Deliver to',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                      Text(
                                        saved.isNotEmpty
                                            ? 'Default delivery address'
                                            : (deliverTo == null
                                                ? 'Tap to add your address'
                                                : 'Last delivery address'),
                                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Chat with us',
                      onPressed: () => context.push('/customer/chat'),
                      icon: const Icon(Icons.support_agent_rounded, color: AppColors.green),
                    ),
                    const NotificationBell(),
                    const CartButton(),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverList.list(
                children: [
                  SearchBox(onTap: onSearch),
                  const SizedBox(height: 16),
                  const PromoBanner(),
                  const SizedBox(height: 22),
                  SectionHeader(
                    'Categories',
                    actionLabel: 'See all',
                    onAction: () => context.push('/customer/categories'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 108,
                    child: categories.when(
                      loading: () => const LoadingView(),
                      error: (e, _) => Center(
                        child: TextButton(
                          onPressed: () => ref.invalidate(categoriesProvider),
                          child: const Text("Couldn't load categories. Tap to retry"),
                        ),
                      ),
                      data: (items) => ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 4),
                        itemBuilder: (context, i) => CategoryTile(
                          name: items[i].name,
                          imageUrl: items[i].image,
                          size: 60,
                          onTap: () => context.push(
                            '/customer/products?category=${items[i].id}&title=${Uri.encodeQueryComponent(items[i].name)}',
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const SectionHeader('Fresh in the market'),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            ...products.when<List<Widget>>(
              loading: () => const [
                SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: LoadingView())),
              ],
              error: (e, _) => [
                SliverToBoxAdapter(
                  child: ErrorView(error: e, onRetry: () => ref.invalidate(productsProvider(_latest))),
                ),
              ],
              data: (items) => [
                if (items.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.storefront_outlined,
                      title: 'No products yet',
                      message: 'Sellers have not listed anything yet. Check back soon.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: ProductGrid(products: items),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Home promo slides. They come from Django admin (Promo banners); until
/// any are added there, the Oyuki banners bundled with the app are shown.
///
/// Banner pictures carry their own text, so they're shown whole (16:9,
/// e.g. 1536 x 864) with nothing drawn on top. A banner without a picture
/// falls back to its title and subtitle on green.
class PromoBanner extends ConsumerStatefulWidget {
  const PromoBanner({super.key});

  @override
  ConsumerState<PromoBanner> createState() => _PromoBannerState();
}

class _PromoBannerState extends ConsumerState<PromoBanner> {
  final _pages = PageController();
  Timer? _auto;
  int _page = 0;

  static const _bundled = [
    'assets/banners/banner_1.jpg',
    'assets/banners/banner_2.jpg',
    'assets/banners/banner_3.jpg',
  ];

  static const _colors = [AppColors.green, AppColors.greenDark, Color(0xFF2E7D5B)];

  @override
  void initState() {
    super.initState();
    // Move to the next slide every 5 seconds.
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pages.hasClients) return;
      final count = _count;
      if (count < 2) return;
      _pages.animateToPage(
        (_page + 1) % count,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    super.dispose();
  }

  List<PromoSlide> get _fromServer =>
      ref.read(bannersProvider).asData?.value ?? const <PromoSlide>[];

  int get _count => _fromServer.isEmpty ? _bundled.length : _fromServer.length;

  void _open(PromoSlide slide) {
    final id = slide.linkId;
    if (id == null) return;
    switch (slide.linkType) {
      case 'CATEGORY':
        context.push('/customer/products?category=$id&title=${Uri.encodeQueryComponent(slide.title)}');
      case 'PRODUCT':
        context.push('/customer/product/$id');
      case 'STORE':
        context.push('/customer/store/$id');
    }
  }

  Widget _frame({required int index, required Widget child, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _colors[index % _colors.length],
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      ),
    );
  }

  Widget _textSlide(PromoSlide slide) => Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(slide.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  if (slide.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(slide.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ],
              ),
            ),
            const Icon(Icons.local_offer_outlined, color: Colors.white54, size: 52),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fromServer = ref.watch(bannersProvider).asData?.value ?? const <PromoSlide>[];
    final useBundled = fromServer.isEmpty;
    final count = useBundled ? _bundled.length : fromServer.length;
    final page = _page.clamp(0, count - 1).toInt();

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: PageView.builder(
            controller: _pages,
            itemCount: count,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) {
              if (useBundled) {
                return _frame(
                  index: i,
                  child: Image.asset(_bundled[i], fit: BoxFit.cover),
                );
              }
              final slide = fromServer[i];
              return _frame(
                index: i,
                onTap: () => _open(slide),
                child: slide.image != null
                    ? NetImage(slide.image, radius: 0, icon: Icons.local_offer_outlined)
                    : _textSlide(slide),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == page ? AppColors.green : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// -------------------------------------------------------------- search tab

class SearchTab extends ConsumerStatefulWidget {
  const SearchTab({super.key});

  @override
  ConsumerState<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<SearchTab> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _search(String text, {bool remember = false}) {
    _debounce?.cancel();
    final q = text.trim();
    setState(() => _query = q);
    if (remember && q.isNotEmpty) ref.read(recentSearchesProvider.notifier).add(q);
  }

  void _useTerm(String term) {
    _controller.text = term;
    _search(term, remember: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Text('Search', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBox(
              controller: _controller,
              hint: 'Ready meals, farm fresh goods',
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 450), () {
                  if (mounted) setState(() => _query = v.trim());
                });
              },
              onSubmitted: (v) => _search(v, remember: true),
              onClear: _query.isEmpty && _controller.text.isEmpty
                  ? null
                  : () {
                      _controller.clear();
                      _search('');
                    },
            ),
          ),
          Expanded(child: _query.isEmpty ? _browse() : _results()),
        ],
      ),
    );
  }

  Widget _browse() {
    final categories = ref.watch(categoriesProvider).asData?.value ?? const <ProductCategory>[];
    final recent = ref.watch(recentSearchesProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('Search by categories', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 12),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 2),
            itemBuilder: (context, i) => CategoryTile(
              name: categories[i].name,
              imageUrl: categories[i].image,
              size: 58,
              onTap: () => context.push(
                '/customer/products?category=${categories[i].id}&title=${Uri.encodeQueryComponent(categories[i].name)}',
              ),
            ),
          ),
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: Text('Recent search', style: TextStyle(fontSize: 20))),
              TextButton(
                onPressed: () => ref.read(recentSearchesProvider.notifier).clear(),
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final term in recent)
                InkWell(
                  onTap: () => _useTerm(term),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.greenDark),
                    ),
                    child: Text(term, style: const TextStyle(fontSize: 12)),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _results() {
    final ProductQuery query = (search: _query, category: null);
    final products = ref.watch(productsProvider(query));
    return asyncView(
      products,
      onRetry: () => ref.invalidate(productsProvider(query)),
      data: (items) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Text('Showing results for “$_query”', style: const TextStyle(fontSize: 13)),
            ),
          ),
          if (items.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No products found',
                message: 'Try another word.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: ProductGrid(products: items),
            ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- orders tab

class CustomerOrdersTab extends ConsumerWidget {
  const CustomerOrdersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(myOrdersProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Orders'),
          automaticallyImplyLeading: false,
          bottom: const TabBar(
            indicatorColor: AppColors.green,
            labelColor: AppColors.green,
            unselectedLabelColor: AppColors.muted,
            tabs: [Tab(text: 'Active'), Tab(text: 'Past')],
          ),
        ),
        body: asyncView(
          orders,
          onRetry: () => ref.invalidate(myOrdersProvider),
          data: (items) {
            final sorted = [...items]
              ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
            return TabBarView(
              children: [
                _OrderList(
                  orders: sorted.where((o) => !o.isFinished).toList(),
                  emptyTitle: 'No active orders',
                  onRefresh: () => ref.refresh(myOrdersProvider.future),
                ),
                _OrderList(
                  orders: sorted.where((o) => o.isFinished).toList(),
                  emptyTitle: 'No past orders yet',
                  onRefresh: () => ref.refresh(myOrdersProvider.future),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders, required this.emptyTitle, required this.onRefresh});

  final List<Order> orders;
  final String emptyTitle;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: orders.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyState(
                  icon: Icons.shopping_bag_outlined,
                  title: emptyTitle,
                  message: 'Orders you place will appear here.',
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, i) => _CustomerOrderCard(order: orders[i]),
            ),
    );
  }
}

class _CustomerOrderCard extends StatelessWidget {
  const _CustomerOrderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final (label, color) = vendorStatusLabel(order.status);
    return AppCard(
      onTap: () => context.push('/customer/orders/${order.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(order.sellerName,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              Text(label, style: TextStyle(color: color, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Order #${order.id} · ${formatDate(order.createdAt)}',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          OrderLines(order: order, maxItems: 2),
          if (order.canReview) ...[
            const SizedBox(height: 10),
            const Row(
              children: [
                Icon(Icons.star_outline_rounded, color: AppColors.star, size: 18),
                SizedBox(width: 6),
                Text('Delivered. Tap to rate your order',
                    style: TextStyle(color: AppColors.green, fontSize: 13)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- wallet tab

/// The Figma Wallet screen needs Paystack and wallet endpoints, which the
/// backend doesn't have yet.
class WalletTab extends StatelessWidget {
  const WalletTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wallet'),
        automaticallyImplyLeading: false,
        actions: const [NotificationBell(), SizedBox(width: 4)],
      ),
      body: const EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Your wallet is coming soon',
        message: 'Deposits, refunds and card payments will live here. '
            'For now, pay for orders by bank transfer.',
      ),
    );
  }
}
