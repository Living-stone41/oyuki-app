import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

// ---------------------------------------------------------------- Menu tab

/// Vendor "Menu" tab: the seller's products, with search and
/// Update / Delete actions (Figma: MENU, MENU SEARCH, ACTION MENU,
/// EMPTY STATE).
class SellerProductsTab extends ConsumerStatefulWidget {
  const SellerProductsTab({super.key});

  @override
  ConsumerState<SellerProductsTab> createState() => _SellerProductsTabState();
}

class _SellerProductsTabState extends ConsumerState<SellerProductsTab> {
  final _search = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Product p) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return p.name.toLowerCase().contains(q) ||
        p.description.toLowerCase().contains(q) ||
        p.categoryName.toLowerCase().contains(q);
  }

  Future<void> _delete(Product p) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${p.name}?',
      message: 'This removes the item from your menu. It cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(apiProvider).deleteProduct(p.id);
      ref.invalidate(myProductsProvider);
      ref.invalidate(productsProvider);
      if (mounted) showSnack(context, '${p.name} deleted');
    } catch (e) {
      // Products that already have orders can't be deleted: hide them instead.
      if (mounted) {
        showSnack(
          context,
          "Couldn't delete this item (it may already have orders). "
          'Open Update and turn off "Show in shop" to hide it instead.',
          error: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(myProductsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _search.clear();
                _query = '';
              }
            }),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add new item',
        onPressed: () => context.push('/seller/products/new'),
        child: const Icon(Icons.add, size: 30),
      ),
      body: Column(
        children: [
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  hintText: 'Meals and fresh goods',
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadius),
                    borderSide: const BorderSide(color: AppColors.greenDark),
                  ),
                ),
              ),
            ),
          Expanded(
            child: asyncView(
              products,
              onRetry: () => ref.invalidate(myProductsProvider),
              data: (items) {
                if (items.isEmpty) {
                  return _EmptyMenu(onCreate: () => context.push('/seller/products/new'));
                }
                final shown = items.where(_matches).toList();
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(myProductsProvider.future),
                  child: shown.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 60),
                            EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matching items',
                              message: 'Try another name.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: shown.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 18),
                          itemBuilder: (context, i) => _MenuItemRow(
                            product: shown[i],
                            onUpdate: () => context.push('/seller/products/${shown[i].id}'),
                            onDelete: () => _delete(shown[i]),
                          ),
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuItemRow extends StatelessWidget {
  const _MenuItemRow({required this.product, required this.onUpdate, required this.onDelete});

  final Product product;
  final VoidCallback onUpdate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return InkWell(
      onTap: onUpdate,
      borderRadius: BorderRadius.circular(kRadius),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetImage(p.thumbnail, width: 96, height: 80, radius: kRadius, icon: Icons.eco_outlined),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 6),
                Text(
                  p.description.isEmpty ? 'Sold per ${unitLabel(p.unit)}' : p.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 6),
                if (!p.isActive)
                  const Text('Hidden from shop',
                      style: TextStyle(color: AppColors.muted, fontSize: 12))
                else if (!p.inStock)
                  const Text('Sold out', style: TextStyle(color: AppColors.red, fontSize: 12))
                else
                  Text(
                    '${p.quantityAvailable} ${unitLabel(p.unit, quantity: p.quantityAvailable)} in stock',
                    style: const TextStyle(color: AppColors.faint, fontSize: 12),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(height: 2),
              Text(naira(p.price), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              PopupMenuButton<String>(
                tooltip: 'Item actions',
                icon: const Icon(Icons.more_horiz_rounded, color: AppColors.green),
                position: PopupMenuPosition.under,
                onSelected: (v) => v == 'update' ? onUpdate() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'update',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18, color: AppColors.green),
                        SizedBox(width: 10),
                        Text('Update'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.red),
                        SizedBox(width: 10),
                        Text('Delete', style: TextStyle(color: AppColors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyMenu extends StatelessWidget {
  const _EmptyMenu({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shopping_basket_outlined, size: 88, color: AppColors.faint),
            const SizedBox(height: 16),
            const Text(
              'Nothing to display here.\nStart by creating something new',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onCreate,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: const Icon(Icons.add, size: 20),
              label: const Text('Create new item'),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------- add / edit item

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  /// null when adding a new item.
  final int? productId;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _quantity = TextEditingController();
  final _prep = TextEditingController();

  String _unit = 'KG';
  int? _categoryId;
  int? _marketId;
  String? _marketName;
  bool _changingMarket = false;
  int? _stateId;
  int? _lgaId;
  bool _isActive = true;

  List<ProductImage> _existingImages = [];
  final List<XFile> _newImages = [];

  bool _loading = false;
  bool _saving = false;
  Object? _loadError;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _price, _quantity, _prep]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final p = await ref.read(apiProvider).myProduct(widget.productId!);
      _name.text = p.name;
      _description.text = p.description;
      _price.text = p.price == p.price.roundToDouble()
          ? p.price.toStringAsFixed(0)
          : p.price.toStringAsFixed(2);
      _quantity.text = '${p.quantityAvailable}';
      _prep.text = p.preparationMinutes?.toString() ?? '';
      _unit = unitOptions.contains(p.unit) ? p.unit : 'KG';
      _categoryId = p.categoryId;
      _marketId = p.marketId;
      _marketName = p.marketName;
      _isActive = p.isActive;
      _existingImages = List.of(p.images);
    } catch (e) {
      _loadError = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickImages() async {
    final picked = await ImagePicker().pickMultiImage(imageQuality: 80, maxWidth: 1600);
    if (picked.isNotEmpty) setState(() => _newImages.addAll(picked));
  }

  Future<void> _deleteExisting(ProductImage image) async {
    final ok = await confirmDialog(
      context,
      title: 'Remove photo?',
      message: 'This photo will be deleted from the item.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(apiProvider).deleteProductImage(image.id);
      setState(() => _existingImages.remove(image));
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_categoryId == null) {
      showSnack(context, 'Select a category', error: true);
      return;
    }
    if (_marketId == null) {
      showSnack(context, 'Choose the market you sell from', error: true);
      return;
    }

    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'price': double.parse(_price.text.replaceAll(',', '')).toStringAsFixed(2),
      'unit': _unit,
      'quantity_available': int.parse(_quantity.text),
      'preparation_time_minutes': _prep.text.trim().isEmpty ? null : int.parse(_prep.text.trim()),
      'category': _categoryId,
      'market': _marketId,
      if (_isEdit) 'is_active': _isActive,
    };

    setState(() => _saving = true);
    final api = ref.read(apiProvider);
    try {
      final int productId;
      if (_isEdit) {
        productId = widget.productId!;
        await api.updateProduct(productId, body);
      } else {
        productId = await api.createProduct(body);
      }

      var failedUploads = 0;
      for (final image in _newImages) {
        try {
          await api.uploadProductImage(productId, image.path);
        } catch (_) {
          failedUploads++;
        }
      }

      ref.invalidate(myProductsProvider);
      ref.invalidate(productsProvider);
      if (!mounted) return;
      showSnack(
        context,
        failedUploads == 0
            ? (_isEdit ? 'Item updated' : 'Item added to your menu')
            : 'Item saved, but $failedUploads photo(s) failed to upload',
        error: failedUploads > 0,
      );
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEdit ? 'Update item' : 'Add new item';
    if (_loading) {
      return Scaffold(appBar: AppBar(title: Text(title)), body: const LoadingView());
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ErrorView(error: _loadError!, onRetry: _load),
      );
    }

    final categories = ref.watch(categoriesProvider);
    final hasPhotos = _existingImages.isNotEmpty || _newImages.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _ImageBox(onTap: _pickImages),
            if (hasPhotos) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 84,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final image in _existingImages)
                      _PhotoTile(
                        onRemove: () => _deleteExisting(image),
                        child: NetImage(image.url, width: 76, height: 76, radius: kRadius),
                      ),
                    for (final file in _newImages)
                      _PhotoTile(
                        onRemove: () => setState(() => _newImages.remove(file)),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(kRadius),
                          child: Image.file(File(file.path), width: 76, height: 76, fit: BoxFit.cover),
                        ),
                      ),
                  ],
                ),
              ),
              if (_newImages.isNotEmpty)
                const Text('New photos upload when you save.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
            const _Label('Item name'),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the item name' : null,
            ),
            const _Label('Category'),
            categories.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => TextButton(
                onPressed: () => ref.invalidate(categoriesProvider),
                child: const Text("Couldn't load categories. Tap to retry"),
              ),
              data: (items) => DropdownButtonFormField<int>(
                initialValue: items.any((c) => c.id == _categoryId) ? _categoryId : null,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                hint: const Text('Select a category',
                    style: TextStyle(color: AppColors.faint, fontSize: 13)),
                items: [for (final c in items) DropdownMenuItem(value: c.id, child: Text(c.name))],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
            ),
            const _Label('Description'),
            TextFormField(
              controller: _description,
              minLines: 4,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Enter a short description'),
            ),
            const _Label('Price'),
            TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              decoration: const InputDecoration(prefixText: '₦'),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', ''));
                return (value == null || value <= 0) ? 'Enter a price' : null;
              },
            ),
            // The fields below aren't in the Figma screen, but the backend
            // needs them for every product.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Label('Sold per'),
                      DropdownButtonFormField<String>(
                        initialValue: _unit,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        items: [
                          for (final u in unitOptions)
                            DropdownMenuItem(value: u, child: Text(unitLabel(u))),
                        ],
                        onChanged: (v) => setState(() => _unit = v ?? _unit),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Label('Quantity in stock'),
                      TextFormField(
                        controller: _quantity,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(suffixText: unitLabel(_unit, quantity: 2)),
                        validator: (v) => int.tryParse(v ?? '') == null ? 'Enter a number' : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const _Label('Preparation time (optional)'),
            TextFormField(
              controller: _prep,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                hintText: 'How long you need to get it ready',
                suffixText: 'minutes',
              ),
            ),
            const _Label('Market'),
            if (_marketId != null && !_changingMarket)
              Container(
                padding: const EdgeInsets.only(left: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.inputBorder),
                  borderRadius: BorderRadius.circular(kRadius),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.storefront_outlined, color: AppColors.green, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_marketName ?? 'Market #$_marketId')),
                    TextButton(
                      onPressed: () => setState(() => _changingMarket = true),
                      child: const Text('Change'),
                    ),
                  ],
                ),
              )
            else
              _MarketPicker(
                stateId: _stateId,
                lgaId: _lgaId,
                marketId: _marketId,
                onState: (id) => setState(() {
                  _stateId = id;
                  _lgaId = null;
                  _marketId = null;
                }),
                onLga: (id) => setState(() {
                  _lgaId = id;
                  _marketId = null;
                }),
                onMarket: (market) => setState(() {
                  _marketId = market.id;
                  _marketName = market.name;
                }),
              ),
            if (_isEdit) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isActive,
                title: const Text('Show in shop'),
                subtitle: const Text('Turn off to hide this item from customers',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                onChanged: (v) => setState(() => _isActive = v),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: PrimaryButton(label: 'Save Item', loading: _saving, onPressed: _save),
        ),
      ),
    );
  }
}

/// Big "Add images" box from the Figma "Add new item" screen.
class _ImageBox extends StatelessWidget {
  const _ImageBox({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.ink),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: const SizedBox(
          height: 178,
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.placeholder,
                child: Icon(Icons.add, color: AppColors.ink, size: 28),
              ),
              SizedBox(height: 10),
              Text('Add images'),
            ],
          ),
        ),
      ),
    );
  }
}

/// State → LGA → Market dropdowns (the backend owns this hierarchy).
class _MarketPicker extends ConsumerWidget {
  const _MarketPicker({
    required this.stateId,
    required this.lgaId,
    required this.marketId,
    required this.onState,
    required this.onLga,
    required this.onMarket,
  });

  final int? stateId;
  final int? lgaId;
  final int? marketId;
  final ValueChanged<int> onState;
  final ValueChanged<int> onLga;
  final ValueChanged<Place> onMarket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final states = ref.watch(statesProvider);
    final lgas = stateId == null ? null : ref.watch(lgasProvider(stateId!));
    final markets = lgaId == null ? null : ref.watch(marketsProvider(lgaId!));

    Widget dropdown(
      AsyncValue<List<Place>> value, {
      required String hint,
      required int? selected,
      required ValueChanged<Place> onChanged,
      String empty = 'No options yet. Ask Oyuki support to add them.',
      bool autoPickOnly = false,
    }) {
      return value.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        ),
        error: (e, _) => Text(e.toString(), style: const TextStyle(color: AppColors.red)),
        data: (items) {
          if (items.isEmpty) {
            return Text(empty, style: const TextStyle(color: AppColors.red));
          }
          // Only one choice: pick it, so the seller isn't told to choose
          // something that already looks chosen.
          if (autoPickOnly && items.length == 1 && selected != items.first.id) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onChanged(items.first));
          }
          return DropdownButtonFormField<int>(
            // A new key whenever the selection changes keeps the dropdown in
            // sync after a parent (State/LGA) is changed.
            key: ValueKey('$hint-$selected'),
            initialValue: items.any((p) => p.id == selected) ? selected : null,
            isExpanded: true,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            hint: Text(hint, style: const TextStyle(color: AppColors.faint, fontSize: 13)),
            items: [
              for (final p in items)
                // States/LGAs without markets are listed but can't be picked.
                DropdownMenuItem(
                  value: p.id,
                  enabled: !p.hasNoMarkets,
                  child: p.hasNoMarkets
                      ? Text.rich(
                          TextSpan(children: [
                            TextSpan(text: p.name),
                            const TextSpan(
                              text: '  · No markets yet',
                              style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                            ),
                          ]),
                          style: const TextStyle(color: AppColors.faint),
                        )
                      : Text(p.name),
                ),
            ],
            onChanged: (id) {
              if (id == null) return;
              onChanged(items.firstWhere((p) => p.id == id));
            },
          );
        },
      );
    }

    return Column(
      children: [
        dropdown(states, hint: 'Select a state', selected: stateId, onChanged: (p) => onState(p.id)),
        if (lgas != null) ...[
          const SizedBox(height: 10),
          dropdown(lgas, hint: 'Select an LGA', selected: lgaId, onChanged: (p) => onLga(p.id)),
        ],
        if (markets != null) ...[
          const SizedBox(height: 10),
          dropdown(
            markets,
            hint: 'Select a market',
            selected: marketId,
            onChanged: onMarket,
            empty: 'No markets in this LGA yet. Pick another LGA, '
                'or ask Oyuki support to add your market.',
            autoPickOnly: true,
          ),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.muted, fontSize: 13),
        ),
      );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, required this.onRemove});
  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10, top: 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            right: -6,
            top: -6,
            child: Material(
              color: AppColors.ink,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
