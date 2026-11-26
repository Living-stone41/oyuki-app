import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'theme.dart';

// --------------------------------------------------------------- feedback

void showSnack(BuildContext context, Object message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message.toString()),
      backgroundColor: error ? AppColors.red : AppColors.ink,
    ));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Yes',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: destructive ? AppColors.red : AppColors.green,
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

// ------------------------------------------------------------------ images

/// Media URLs can be absolute or relative ("/media/..."): make them absolute.
String? resolveMediaUrl(String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  return url.startsWith('/')
      ? '${AppConfig.serverOrigin}$url'
      : '${AppConfig.serverOrigin}/$url';
}

/// Loads an image from the backend. No pictures are bundled with the app,
/// so a neutral placeholder is shown when there is no image.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.radius = 14,
    this.fit = BoxFit.cover,
    this.icon = Icons.image_outlined,
  });

  final String? url;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveMediaUrl(url);
    final placeholder = Container(
      width: width,
      height: height,
      color: const Color(0xFFF1F1EF),
      alignment: Alignment.center,
      child: Icon(icon, color: AppColors.faint, size: 28),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: resolved == null
          ? placeholder
          : Image.network(
              resolved,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: (context, error, stack) => placeholder,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : placeholder,
            ),
    );
  }
}

// ----------------------------------------------------------------- buttons

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: color == null
            ? null
            : OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(color: color!),
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// Round icon button used in headers (bell, cart, back).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: AppColors.surface,
          shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22)),
          ),
        ),
        if (badge > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              constraints: const BoxConstraints(minWidth: 18),
              decoration: BoxDecoration(
                color: AppColors.red,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                badge > 99 ? '99+' : '$badge',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ layout

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = AppColors.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(kRadius),
      side: const BorderSide(color: AppColors.border),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: AppColors.muted),
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.bold = false, this.valueColor});

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 16 : 14,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: valueColor ?? AppColors.ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: bold ? AppColors.ink : AppColors.muted,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                fontSize: bold ? 16 : 14,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: style)),
        ],
      ),
    );
  }
}

class LetterAvatar extends StatelessWidget {
  const LetterAvatar(this.text, {super.key, this.size = 44, this.color = AppColors.greenSoft});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final letter = text.trim().isEmpty ? '?' : text.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: AppColors.green,
        ),
      ),
    );
  }
}

/// "Oyuki" wordmark (text only until there is a logo file).
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'O', style: TextStyle(color: AppColors.green, fontSize: size)),
        TextSpan(text: 'yuki', style: TextStyle(color: AppColors.ink, fontSize: size)),
      ]),
      style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5),
    );
  }
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max,
    this.enabled = true,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int? max;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final canDecrease = enabled && value > min;
    final canIncrease = enabled && (max == null || value < max!);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.field,
        borderRadius: BorderRadius.circular(30),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: Icons.remove,
            filled: false,
            onTap: canDecrease ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 34,
            child: Text(
              value.toString().padLeft(2, '0'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          _StepButton(
            icon: Icons.add,
            filled: true,
            onTap: canIncrease ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.filled, required this.onTap});

  final IconData icon;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: filled ? (enabled ? AppColors.green : const Color(0xFFBDBDBD)) : AppColors.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            icon,
            size: 18,
            color: filled ? Colors.white : (enabled ? AppColors.ink : AppColors.faint),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------- empty, error, loading

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.below,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Optional extra widget under the button.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: 220,
                child: PrimaryButton(label: actionLabel!, onPressed: onAction),
              ),
            ],
            ?below,
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.wifi_off_rounded,
      title: 'Something went wrong',
      message: error.toString(),
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

/// Shows loading / error / data for an [AsyncValue].
Widget asyncView<T>(
  AsyncValue<T> value, {
  required Widget Function(T data) data,
  VoidCallback? onRetry,
}) {
  return value.when(
    data: data,
    loading: () => const LoadingView(),
    error: (error, _) => ErrorView(error: error, onRetry: onRetry),
  );
}

// ----------------------------------------------------------------- chips

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, required this.color, required this.background, this.dot = true});

  final String label;
  final Color color;
  final Color background;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip(this.status, {super.key, this.sellerView = false});

  final String status;

  /// Sellers see "New" instead of "Pending".
  final bool sellerView;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      'PENDING' => (sellerView ? 'New' : 'Pending', sellerView ? AppColors.red : AppColors.amber,
          sellerView ? AppColors.redSoft : AppColors.amberSoft),
      'ACCEPTED' => ('Accepted', AppColors.blue, AppColors.blueSoft),
      'ASSIGNED' => ('Rider assigned', AppColors.purple, AppColors.purpleSoft),
      'OUT_FOR_DELIVERY' => ('On the way', AppColors.amber, AppColors.amberSoft),
      'DELIVERED' => ('Delivered', AppColors.green, AppColors.greenSoft),
      'REJECTED' => ('Rejected', AppColors.red, AppColors.redSoft),
      'CANCELLED' => ('Cancelled', AppColors.red, AppColors.redSoft),
      _ => (status, AppColors.muted, AppColors.field),
    };
    return Pill(label, color: color, background: background);
  }
}

class PaymentStatusChip extends StatelessWidget {
  const PaymentStatusChip(this.status, {super.key});

  /// null means no payment has been started.
  final String? status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      'PENDING' => ('Awaiting confirmation', AppColors.amber, AppColors.amberSoft),
      'CONFIRMED' => ('Paid', AppColors.green, AppColors.greenSoft),
      'FAILED' => ('Payment failed', AppColors.red, AppColors.redSoft),
      'REFUNDED' => ('Refunded', AppColors.blue, AppColors.blueSoft),
      'CANCELLED' => ('Payment cancelled', AppColors.red, AppColors.redSoft),
      _ => ('Not paid', AppColors.muted, AppColors.field),
    };
    return Pill(label, color: color, background: background);
  }
}

// ----------------------------------------------------------- bottom nav

class NavItem {
  const NavItem(this.icon, this.activeIcon, this.label);
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// The dark-green bottom navigation bar from the Figma design.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.greenDark,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          i == index ? items[i].activeIcon : items[i].icon,
                          color: Colors.white,
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------- Figma design components

/// Six code boxes (OTP / reset code), as in the Figma design. One hidden
/// text field holds the code, so typing, backspace and paste all behave
/// like a normal input.
class OtpBoxes extends StatefulWidget {
  const OtpBoxes({super.key, required this.onChanged, this.length = 6, this.onCompleted});

  final int length;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;

  @override
  State<OtpBoxes> createState() => OtpBoxesState();
}

class OtpBoxesState extends State<OtpBoxes> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  String get code => _controller.text;

  /// Fills the boxes, e.g. with a code the dev server returned.
  void setCode(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    _controller.text = digits.length > widget.length ? digits.substring(0, widget.length) : digits;
    _changed(_controller.text);
  }

  void _changed(String value) {
    setState(() {});
    widget.onChanged(value);
    if (value.length == widget.length) widget.onCompleted?.call(value);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focus.requestFocus(),
      child: Stack(
        children: [
          // Invisible field that actually receives the keyboard input.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: widget.length,
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: _changed,
                decoration: const InputDecoration(counterText: '', border: InputBorder.none),
              ),
            ),
          ),
          IgnorePointer(
            child: Row(
              children: [
                for (var i = 0; i < widget.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 0.78,
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(kRadius),
                          border: Border.all(
                            color: AppColors.green,
                            width: _focus.hasFocus && i == text.length.clamp(0, widget.length - 1)
                                ? 2
                                : 1,
                          ),
                        ),
                        child: Text(
                          i < text.length ? text[i] : '',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Green-outlined search box ("Search for products or stores").
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    this.controller,
    this.hint = 'Search for products or stores',
    this.onTap,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String hint;

  /// When set, the box is read-only and acts as a button.
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadius),
      borderSide: const BorderSide(color: AppColors.greenDark),
    );
    return TextField(
      controller: controller,
      readOnly: onTap != null,
      onTap: onTap,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 14),
        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.green),
        suffixIcon: onClear == null
            ? null
            : IconButton(
                icon: const Icon(Icons.cancel_outlined, color: AppColors.green),
                onPressed: onClear,
              ),
        enabledBorder: border,
        border: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AppColors.greenDark, width: 1.5),
        ),
      ),
    );
  }
}

/// Square tile for a product category. Shows the category's picture when
/// one was uploaded in Django admin, otherwise a pastel square with an icon
/// picked from the name.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.name,
    required this.onTap,
    this.size = 66,
    this.imageUrl,
  });

  final String name;
  final VoidCallback onTap;
  final double size;
  final String? imageUrl;

  static const _palette = [
    (Color(0xFFB9C6DE), Color(0xFF3C5A8C)),
    (Color(0xFFD8B4B4), Color(0xFF9B2C2C)),
    (Color(0xFFF7D9B5), Color(0xFFC7741A)),
    (Color(0xFFF3C9CB), Color(0xFFC0393F)),
    (Color(0xFFF2DFAE), Color(0xFFB7871B)),
    (Color(0xFFE6DCCB), Color(0xFF8A6D3B)),
    (Color(0xFFBFDCCB), Color(0xFF2E7D4F)),
    (Color(0xFFF2C9B6), Color(0xFFB4532A)),
    (Color(0xFFE9C6E3), Color(0xFFA23D93)),
  ];

  static IconData iconFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('dairy') || n.contains('milk')) return Icons.local_drink_outlined;
    if (n.contains('egg')) return Icons.egg_outlined;
    if (n.contains('meat') || n.contains('beef') || n.contains('chicken')) {
      return Icons.kebab_dining_outlined;
    }
    if (n.contains('fish') || n.contains('sea')) return Icons.set_meal_outlined;
    if (n.contains('spice') || n.contains('pepper')) return Icons.local_fire_department_outlined;
    if (n.contains('oil')) return Icons.oil_barrel_outlined;
    if (n.contains('flour') || n.contains('grain') || n.contains('rice') || n.contains('bean')) {
      return Icons.grass_rounded;
    }
    if (n.contains('vegetable') || n.contains('leaf') || n.contains('green')) {
      return Icons.eco_outlined;
    }
    if (n.contains('root') || n.contains('tuber') || n.contains('yam')) {
      return Icons.agriculture_outlined;
    }
    if (n.contains('fruit')) return Icons.spa_outlined;
    if (n.contains('pastr') || n.contains('cake') || n.contains('bread')) return Icons.cake_outlined;
    if (n.contains('pizza')) return Icons.local_pizza_outlined;
    if (n.contains('drink') || n.contains('beverage')) return Icons.local_cafe_outlined;
    return Icons.shopping_basket_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _palette[name.hashCode.abs() % _palette.length];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(kRadius),
      child: SizedBox(
        width: size + 18,
        child: Column(
          children: [
            if (imageUrl != null)
              NetImage(imageUrl, width: size, height: size, radius: 4, icon: iconFor(name))
            else
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
                child: Icon(iconFor(name), color: fg, size: size * 0.5),
              ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// "PERSONAL" / "SECURITY" headings on profile and settings menus.
class MenuSectionHeader extends StatelessWidget {
  const MenuSectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      );
}

/// One row of a profile/settings menu: green icon, label, chevron.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.soon = false,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Shows a "Soon" chip for features the backend doesn't support yet.
  final bool soon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color ?? AppColors.green, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: TextStyle(fontSize: 13, color: color ?? AppColors.ink)),
            ),
            if (soon)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Pill('Soon', color: AppColors.muted, background: AppColors.field, dot: false),
              ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.green, size: 20),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ ratings

/// "★ 4.5 (120)". Shows "New" when nobody has rated yet.
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, required this.count, this.size = 13});

  final double? rating;
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, color: AppColors.star, size: size + 3),
        const SizedBox(width: 3),
        Text(
          rating == null ? 'New' : rating!.toStringAsFixed(1),
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
        ),
        if (count > 0)
          Text(' ($count)', style: TextStyle(fontSize: size, color: AppColors.muted)),
      ],
    );
  }
}

/// Five stars, read-only.
class StarRow extends StatelessWidget {
  const StarRow(this.stars, {super.key, this.size = 16});
  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
            color: i <= stars ? AppColors.star : AppColors.faint,
            size: size,
          ),
      ],
    );
  }
}

/// Five tappable stars for leaving a rating. 0 = not rated yet.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged, this.size = 36});

  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          InkResponse(
            onTap: () => onChanged(i),
            radius: size * 0.6,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                color: i <= value ? AppColors.star : AppColors.faint,
                size: size,
              ),
            ),
          ),
      ],
    );
  }
}
