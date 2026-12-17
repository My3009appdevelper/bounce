import 'package:flutter/material.dart';

/// Moneda de oro del juego (`assets/images/materiales/moneda_oro.webp`, 128×128).
class GoldCoinIcon extends StatelessWidget {
  const GoldCoinIcon({this.size = 13, this.muted = false, super.key});

  static const asset = 'assets/images/materiales/moneda_oro.webp';

  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final coin = Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    return muted ? Opacity(opacity: .55, child: coin) : coin;
  }
}

class CoinAmount extends StatelessWidget {
  const CoinAmount(
    this.amount, {
    this.style,
    this.muted = false,
    this.iconSize = 13,
    this.color,
    super.key,
  });

  final String amount;
  final TextStyle? style;
  final bool muted;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return Semantics(
      label: spanish ? '$amount de oro' : '$amount gold',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GoldCoinIcon(size: iconSize, muted: muted),
          const SizedBox(width: 4),
          Text(
            amount,
            style: (style ?? theme.textTheme.labelMedium)?.copyWith(
              color: muted ? theme.colorScheme.onSurfaceVariant : color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
