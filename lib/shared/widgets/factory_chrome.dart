import 'package:flutter/material.dart';

import '../../core/formatting/coin_amount.dart';
import '../artwork/fruit_palette.dart';
import 'wood_plaque.dart';

const factoryPlaqueText = FactoryPalette.plaqueText;

class FactoryGrass extends StatelessWidget {
  const FactoryGrass({required this.child, this.shaded = false, super.key});

  final Widget child;
  final bool shaded;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FactoryPalette.grass,
      image: DecorationImage(
        image: const AssetImage(
          'assets/images/backgrounds/cesped-fruteria.webp',
        ),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        colorFilter: shaded
            ? const ColorFilter.mode(Color(0x54000000), BlendMode.srcOver)
            : null,
      ),
    ),
    child: child,
  );
}

class FactoryHud extends StatelessWidget {
  const FactoryHud({
    required this.floorTitle,
    required this.gold,
    required this.incomeRate,
    super.key,
  });

  final String floorTitle;
  final String gold;
  final String incomeRate;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    const shadows = [
      Shadow(
        color: FactoryPalette.woodShadow,
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ];
    final titleStyle = type.titleMedium?.copyWith(
      color: factoryPlaqueText,
      shadows: shadows,
      fontWeight: FontWeight.w800,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Row(
          children: [
            Expanded(
              child: WoodPlaque(
                size: WoodPlaqueSize.medium,
                child: Text(floorTitle, style: titleStyle),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: WoodPlaque(
                size: WoodPlaqueSize.medium,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CoinAmount(gold, style: titleStyle, iconSize: 18),
                    const SizedBox(width: 6),
                    Text(
                      '$incomeRate/s',
                      style: type.bodyMedium?.copyWith(
                        color: factoryPlaqueText,
                        shadows: shadows,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FactoryPlaqueTab extends StatelessWidget {
  const FactoryPlaqueTab(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Tab(
    height: 64,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 112, maxHeight: 56),
        child: WoodPlaque(size: WoodPlaqueSize.medium, child: Text(label)),
      ),
    ),
  );
}
