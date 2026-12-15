import 'package:flutter/material.dart';

import '../../core/formatting/coin_amount.dart';
import '../artwork/fruit_palette.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';
import 'wood_plaque_text.dart';

const factoryPlaqueText = FactoryPalette.plaqueText;

class FactoryGrass extends StatelessWidget {
  const FactoryGrass({
    required this.child,
    this.shaded = false,
    this.backgroundAsset,
    super.key,
  });

  final Widget child;
  final bool shaded;
  final String? backgroundAsset;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FactoryPalette.grass,
      image: DecorationImage(
        image: AssetImage(
          backgroundAsset ?? 'assets/images/backgrounds/cesped-fruteria.webp',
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
    this.onFloorPressed,
    super.key,
  });

  final String floorTitle;
  final String gold;
  final String incomeRate;
  final VoidCallback? onFloorPressed;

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
    final titleStyle = WoodPlaqueText.styleFor(
      context,
      WoodPlaqueTextType.primaryTitle,
      style: type.labelMedium?.copyWith(
        shadows: shadows,
        fontWeight: FontWeight.w800,
      ),
      color: factoryPlaqueText,
    );
    final hudValueStyle = WoodPlaqueText.styleFor(
      context,
      WoodPlaqueTextType.smallChip,
      style: type.labelSmall?.copyWith(
        shadows: shadows,
        fontWeight: FontWeight.w700,
      ),
      color: factoryPlaqueText,
    );
    final titlePlaque = WoodPlaque(
      size: WoodPlaqueSize.medium,
      variant: WoodPlaqueConfig.buildingHeader,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.primaryTitle,
            text: floorTitle,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: titleStyle,
          ),
        ),
      ),
    );
    final titleControl = onFloorPressed != null
        ? Tooltip(
            message: Localizations.localeOf(context).languageCode == 'es'
                ? 'Cambiar piso'
                : 'Change floor',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onFloorPressed,
              child: titlePlaque,
            ),
          )
        : titlePlaque;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Row(
          children: [
            Expanded(child: titleControl),
            const SizedBox(width: 6),
            Expanded(
              child: WoodPlaque(
                size: WoodPlaqueSize.medium,
                variant: WoodPlaqueConfig.buildingHeader,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CoinAmount(gold, style: hudValueStyle, iconSize: 13),
                    const SizedBox(width: 4),
                    WoodPlaqueText.content(
                      type: WoodPlaqueTextType.smallChip,
                      text: '$incomeRate/s',
                      maxLines: 1,
                      style: hudValueStyle.copyWith(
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
        child: WoodPlaque(
          size: WoodPlaqueSize.medium,
          variant: WoodPlaqueConfig.buildingHeader,
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.longTitle,
            text: label,
          ),
        ),
      ),
    ),
  );
}
