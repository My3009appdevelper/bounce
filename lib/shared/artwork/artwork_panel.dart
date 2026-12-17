import '../../core/formatting/coin_amount.dart';
import '../widgets/game_icons.dart';
import '../rendering/construction_picture.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'pixel_art.dart';
import '../../features/factory/domain/progress.dart';

import 'fruit_palette.dart';
import '../../features/factory/domain/special_ball_balance.dart';
import '../widgets/emblems/fruit_emblem.dart';
import '../widgets/dialogs/bounce_dialog.dart';
import '../widgets/dialogs/completion_celebration.dart';
import '../widgets/stat_plaque.dart';
import '../widgets/wood_plaque_text.dart';

Color _fruitPlaqueColor(PixelArt art) => FactoryPalette.fruit(art).foreground;

const _plaqueTextShadows = [
  Shadow(color: FactoryPalette.woodShadow, blurRadius: 3, offset: Offset(0, 1)),
];

class FruitStandHeader extends StatelessWidget {
  const FruitStandHeader({
    required this.art,
    required this.paintedCells,
    required this.price,
    required this.stock,
    required this.canBuy,
    required this.onOpen,
    super.key,
  });

  final PixelArt art;
  final int paintedCells;
  final String price;
  final int stock;
  final bool canBuy;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final name = art.name(spanish);
    return FruitEmblem(
      showBottomWood: false,
      showCaptionBelowCircle: true,
      fruit: Tooltip(
        message: name,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                ColorFiltered(
                  colorFilter: constructionShadow,
                  child: PixelPicture(
                    art,
                    (pigment) => art.requirements[pigment]!,
                  ),
                ),
                PixelPicture(
                  art,
                  (pigment) => art.pigmentInPrefix(pigment, paintedCells),
                ),
              ],
            ),
          ),
        ),
      ),
      plaque: Semantics(
        label: spanish
            ? 'Ver parcela de $name, bola por $price de oro'
            : 'View $name plot, ball price $price gold',
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('open-stand-sign-${art.id}'),
            onTap: onOpen,
            child: ExcludeSemantics(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: canBuy ? 1.0 : .50,
                child: WoodPlaqueText.content(
                  type: WoodPlaqueTextType.smallChip,
                  text: price,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    shadows: _plaqueTextShadows,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      chip: PlotCountBadge(
        value: stock,
        label: spanish ? '$stock disponibles' : '$stock in stock',
        textKey: ValueKey('fruit-stock-${art.id}'),
      ),
    );
  }
}

class PlotCountBadge extends StatelessWidget {
  const PlotCountBadge({
    required this.value,
    required this.label,
    required this.textKey,
    super.key,
  });

  final int value;
  final String label;
  final Key textKey;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Semantics(
      label: label,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => WoodPlaqueText(
          type: WoodPlaqueTextType.smallChip,
          text: formatCompactQuantity(value),
          dimensions: Size(constraints.maxWidth, constraints.maxHeight),
          contentInsets: FruitEmblem.plaqueInsetsFor(
            Size(constraints.maxWidth, constraints.maxHeight),
          ),
          textKey: textKey,
        ),
      ),
    ),
  );
}

class PurchaseAppearance extends StatelessWidget {
  const PurchaseAppearance({
    required this.enabled,
    required this.child,
    super.key,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => enabled
      ? DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: FactoryPalette.purchaseGlow.withValues(alpha: .15),
                blurRadius: 10,
                spreadRadius: 0,
              ),
            ],
          ),
          child: child,
        )
      : ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            .2126,
            .7152,
            .0722,
            0,
            0,
            .2126,
            .7152,
            .0722,
            0,
            0,
            .2126,
            .7152,
            .0722,
            0,
            0,
            0,
            0,
            0,
            1,
            0,
          ]),
          child: Opacity(opacity: .65, child: child),
        );
}

class _FruitDetail {
  const _FruitDetail(this.icon, this.label, this.value) : asset = null;
  const _FruitDetail.image(this.asset, this.label, this.value) : icon = null;

  final IconData? icon;

  /// Ícono del juego, en lugar de [icon].
  final String? asset;
  final String label;
  final String value;
}

abstract final class ArtworkDialog {
  static Future<void> showPreview(
    BuildContext context,
    PixelArt art,
    int Function(Pigment) pigmentCount,
  ) => _showArtwork(context, art, pigmentCount);

  static Future<void> showStand(
    BuildContext context,
    Progress progress,
    FruitStand stand,
  ) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return _showFruitDetails(
      context,
      stand.art,
      [
        _FruitDetail.image(
          GameIcon.pixels,
          spanish
              ? 'Pigmentos por rebote de color'
              : 'Pigments per color bounce',
          formatWholeNumber(stand.pigmentMultiplier),
        ),
        _FruitDetail.image(
          GameIcon.customerSale,
          spanish ? 'Oro por fruta vendida' : 'Gold per fruit sold',
          formatWholeNumber(progress.fruitSalePrice(stand)),
        ),
        _FruitDetail.image(
          GoldCoinIcon.asset,
          spanish ? 'Oro por rebote' : 'Gold per bounce',
          formatRewardCoins(progress.rewardAt(stand)),
        ),
      ],
      closeKey: const ValueKey('close-stand-details'),
      showFruitTitleAboveEmblem: true,
    );
  }

  static Future<void> showSpecialBall(
    BuildContext context,
    PixelArt art,
    int level,
  ) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return _showFruitDetails(context, art, [
      _FruitDetail.image(
        GameIcon.level,
        spanish ? 'Nivel' : 'Level',
        formatWholeNumber(level),
      ),
      _FruitDetail.image(
        GameIcon.pixels,
        spanish ? 'Valor por rebote' : 'Value per bounce',
        '${formatWholeNumber(SpecialBallBalance.valueAt(level))} px',
      ),
      _FruitDetail.image(
        GameIcon.speed,
        spanish ? 'Velocidad' : 'Speed',
        '${formatWholeNumber(SpecialBallBalance.speedAt(level).round())} px/s',
      ),
    ], closeKey: const ValueKey('close-special-ball-details'));
  }

  static Future<void> _showFruitDetails(
    BuildContext context,
    PixelArt art,
    List<_FruitDetail> details, {
    required Key closeKey,
    bool showFruitTitleAboveEmblem = false,
  }) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final name = art.name(spanish);
    final screen = MediaQuery.sizeOf(context);
    final frameWidth = math.min(
      250.0,
      math.min(screen.width * .65, screen.height * .45),
    );
    final fruitColor = _fruitPlaqueColor(art);
    final fruitImage = Semantics(
      image: true,
      label: name,
      child: PixelPicture(art, (pigment) => art.requirements[pigment]!),
    );

    return showDialog<void>(
      context: context,
      builder: (context) => BounceDialog(
        maxWidth: 330,
        padding: EdgeInsets.zero,
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 42, 20, 20),
              child: SizedBox(
                // Las tres placas necesitan más ancho que el emblema.
                width: math.max(
                  frameWidth,
                  3 * StatPlaque.side + 2 * StatPlaque.gap,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showFruitTitleAboveEmblem) ...[
                      BounceDialogTitle(
                        child: Text(name, textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: 8),
                      SizedBox.square(
                        dimension: frameWidth,
                        child: FruitEmblem(
                          fruit: fruitImage,
                          showBottomWood: false,
                          showChip: false,
                        ),
                      ),
                    ] else
                      SizedBox(
                        width: frameWidth,
                        child: FruitEmblem(
                          fruit: fruitImage,
                          plaque: CelebrationNamePlaque(
                            name,
                            colors: FactoryPalette.fruit(art),
                          ),
                          showChip: false,
                        ),
                      ),
                    SizedBox(height: showFruitTitleAboveEmblem ? 16 : 12),
                    StatPlaqueRow([
                      for (final detail in details)
                        if (detail.asset case final asset?)
                          FruitDetailStat.image(
                            asset,
                            detail.label,
                            detail.value,
                            color: fruitColor,
                          )
                        else
                          FruitDetailStat(
                            detail.icon!,
                            detail.label,
                            detail.value,
                            color: fruitColor,
                          ),
                    ]),
                  ],
                ),
              ),
            ),
            BounceDialogCloseButton(
              buttonKey: closeKey,
              tooltip: spanish ? 'Cerrar' : 'Close',
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showCompletion(
    BuildContext context,
    PixelArt art,
    List<Pigment?> balls,
  ) => _showArtwork(
    context,
    art,
    (pigment) => art.requirements[pigment]!,
    balls: balls,
  );

  static Future<void> _showArtwork(
    BuildContext context,
    PixelArt art,
    int Function(Pigment) pigmentCount, {
    List<Pigment?>? balls,
  }) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final name = art.name(spanish);
    final visible = {
      for (final pigment in art.requirements.keys)
        pigment: pigmentCount(pigment),
    };
    final picture = Semantics(
      image: true,
      label: name,
      child: PixelPicture(art, (p) => visible[p]!),
    );
    if (balls != null) {
      return CompletionCelebration.show(
        context,
        name: name,
        image: picture,
        backgroundPigments: balls,
      );
    }

    return showDialog<void>(
      context: context,
      useSafeArea: true,
      animationStyle: reduceMotion ? AnimationStyle.noAnimation : null,
      builder: (context) {
        final screen = MediaQuery.sizeOf(context);
        final size = math.min(
          280.0,
          math.min(screen.width * .68, screen.height * .55),
        );
        return BounceAlertDialog(
          title: Text(name, textAlign: TextAlign.center),
          content: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox.square(dimension: size, child: picture),
          ),
        );
      },
    );
  }
}

/// Cuadrado de madera con icono y valor, usado por los diálogos de frutas y
/// de mascotas para mostrar características.
class FruitDetailStat extends StatelessWidget {
  const FruitDetailStat(
    this.icon,
    this.label,
    this.value, {
    required this.color,
    super.key,
  }) : asset = null;

  const FruitDetailStat.image(
    this.asset,
    this.label,
    this.value, {
    required this.color,
    super.key,
  }) : icon = null;

  final IconData? icon;
  final String? asset;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: StatPlaque(
          children: [
            if (asset case final asset?)
              GameIcon(asset, size: 26)
            else
              Icon(icon, size: 22, color: color, shadows: _plaqueTextShadows),
            const SizedBox(height: 2),
            WoodPlaqueText.content(
              type: WoodPlaqueTextType.smallChip,
              text: value,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                shadows: _plaqueTextShadows,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PixelPicture extends StatelessWidget {
  const PixelPicture(this.art, this.pigmentCount, {this.silhouette, super.key});

  final PixelArt art;
  final int Function(Pigment) pigmentCount;
  final Color? silhouette;

  @override
  Widget build(BuildContext context) {
    final asset = art.asset;
    if (asset != null) {
      final cells = silhouette != null
          ? art.canvasCells
          : pigmentCount(art.mainPigment).clamp(0, art.canvasCells).toInt();
      if (cells == 0) return const SizedBox.expand();
      Widget image = Image.asset(
        asset,
        width: art.width.toDouble(),
        height: art.rows.length.toDouble(),
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
        color: silhouette,
        colorBlendMode: BlendMode.srcIn,
        excludeFromSemantics: true,
      );
      if (cells < art.canvasCells) {
        image = ClipPath(
          clipper: ConstructionClipper(art.width, art.rows.length, cells),
          clipBehavior: Clip.hardEdge,
          child: image,
        );
      }
      return RepaintBoundary(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: art.width.toDouble(),
            height: art.rows.length.toDouble(),
            child: image,
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: _PixelPainter(art, [
          for (final entry in art.requirements.entries)
            silhouette == null
                ? math.min(pigmentCount(entry.key), entry.value)
                : entry.value,
        ], silhouette),
      ),
    );
  }
}

class _PixelPainter extends CustomPainter {
  _PixelPainter(this.art, this.amounts, this.silhouette);

  final PixelArt art;
  final List<int> amounts;
  final Color? silhouette;
  @override
  void paint(Canvas canvas, Size size) {
    if (art.width == 0 || size.isEmpty) return;
    final units = math.min(
      size.width / art.width,
      size.height / art.rows.length,
    );
    final offset = Offset(
      (size.width - units * art.width) / 2,
      (size.height - units * art.rows.length) / 2,
    );
    final paint = Paint()..isAntiAlias = false;
    var paletteIndex = 0;
    for (final entry in art.pixelsByColor.entries) {
      final amount = amounts[paletteIndex++];
      paint.color = silhouette ?? Color(entry.key.argb);
      for (var index = 0; index < amount; index++) {
        final pixel = entry.value[index];
        canvas.drawRect(
          Rect.fromLTWH(
            offset.dx + pixel.x * units,
            offset.dy + pixel.y * units,
            units,
            units,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PixelPainter oldDelegate) =>
      oldDelegate.art != art ||
      oldDelegate.silhouette != silhouette ||
      !listEquals(amounts, oldDelegate.amounts);
}
