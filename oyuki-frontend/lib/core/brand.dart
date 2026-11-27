import 'package:flutter/material.dart';

import 'theme.dart';

/// The Oyuki "O" (blue and green swirl), from assets/images/oyuki_logo.png.
class OyukiLogo extends StatelessWidget {
  const OyukiLogo({super.key, this.size = 40});

  /// Height of the "O".
  final double size;

  static const asset = 'assets/images/oyuki_logo.png';

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Oyuki',
      );
}

/// "Oyuki" written with the logo as its "O", as on the Oyuki banners.
class OyukiWordmark extends StatelessWidget {
  const OyukiWordmark({super.key, this.height = 34, this.color = AppColors.greenDark});

  /// Height of the "O"; the letters are sized to match it.
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Oyuki',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          OyukiLogo(size: height),
          const SizedBox(width: 2),
          Padding(
            // Sit the letters on the same baseline as the bottom of the "O".
            padding: EdgeInsets.only(bottom: height * 0.02),
            child: Text(
              'yuki',
              style: TextStyle(
                fontSize: height * 0.82,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
