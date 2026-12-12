import 'package:flutter/material.dart';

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
    final gold = color ?? theme.colorScheme.tertiary;
    return Semantics(
      label: spanish ? '$amount de oro' : '$amount gold',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.monetization_on_rounded,
            size: iconSize,
            color: gold.withValues(alpha: muted ? .55 : 1),
          ),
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
