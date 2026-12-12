import 'construction_picture.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'completion_backdrop.dart';
import 'pixel_art.dart';
import 'progress.dart';

import 'fruit_palette.dart';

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
    return FruitStandFrame(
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
                child: _FramePlaque(
                  price,
                  colors: FactoryPalette.fruit(art),
                  fontSize: 24,
                ),
              ),
            ),
          ),
        ),
      ),
      badge: PlotCountBadge(
        value: stock,
        label: spanish ? '$stock disponibles' : '$stock in stock',
        textKey: ValueKey('fruit-stock-${art.id}'),
      ),
    );
  }
}

class FruitStandFrame extends StatelessWidget {
  const FruitStandFrame({
    required this.fruit,
    required this.plaque,
    this.badge,
    super.key,
  });

  static const _sprite = 'assets/images/cartel-parcela-sin-boton.webp';
  static const _aspectRatio = 1312 / 1199;
  static const _badgeWidth = .30;
  static const _badgeHeight = .18;

  static Size badgeSizeFor(Size bounds) {
    final width = math.min(bounds.width, bounds.height * _aspectRatio);
    return Size(width * _badgeWidth, width / _aspectRatio * _badgeHeight);
  }

  final Widget fruit;
  final Widget plaque;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: _aspectRatio,
      child: LayoutBuilder(
        builder: (context, space) {
          // The artwork, plaque and counter share the original sprite units.
          Rect region(double x, double y, double width, double height) =>
              Rect.fromLTWH(
                space.maxWidth * x,
                space.maxHeight * y,
                space.maxWidth * width,
                space.maxHeight * height,
              );

          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                _sprite,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
                excludeFromSemantics: true,
              ),
              Positioned.fromRect(
                rect: region(.26, .16, .48, .48),
                child: fruit,
              ),
              if (badge case final counter?)
                Positioned.fromRect(
                  rect: region(.53, .55, _badgeWidth, _badgeHeight),
                  child: counter,
                ),
              Positioned.fromRect(
                rect: region(.15, .75, .70, .18),
                child: plaque,
              ),
            ],
          );
        },
      ),
    ),
  );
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
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatCompactQuantity(value),
              key: textKey,
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FramePlaque extends StatelessWidget {
  const _FramePlaque(this.text, {required this.colors, this.fontSize = 16});

  final String text;
  final FruitColors colors;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: DecoratedBox(
          decoration: colors.badge,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.foreground,
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WoodPlaque extends StatelessWidget {
  const WoodPlaque({required this.child, this.square = false, super.key});

  final Widget child;
  final bool square;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: square ? 1 : 2,
    child: LayoutBuilder(
      builder: (context, space) => Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            square
                ? 'assets/images/placa-madera-cuadrada.png'
                : 'assets/images/placa-madera-mediana.png',
            filterQuality: FilterQuality.none,
            excludeFromSemantics: true,
          ),
          Positioned.fill(
            left: space.maxWidth * (square ? .16 : .10),
            right: space.maxWidth * (square ? .16 : .10),
            top: space.maxHeight * (square ? .16 : .32),
            bottom: space.maxHeight * (square ? .16 : .32),
            child: FittedBox(fit: BoxFit.scaleDown, child: child),
          ),
        ],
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
  ) => showDialog<void>(
    context: context,
    builder: (context) {
      final spanish = Localizations.localeOf(context).languageCode == 'es';
      final art = stand.art;
      final name = art.name(spanish);
      final screen = MediaQuery.sizeOf(context);
      final frameWidth = math.min(
        250.0,
        math.min(screen.width * .65, screen.height * .45),
      );
      final sale = formatWholeNumber(progress.fruitSalePrice(stand));
      final reward = (progress.rewardAt(stand) / 10).toStringAsFixed(1);
      final fruitColor = _fruitPlaqueColor(art);

      return Dialog(
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            const Positioned.fill(
              child: Image(
                image: AssetImage('assets/images/cesped-fruteria.webp'),
                fit: BoxFit.cover,
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 42, 20, 20),
              child: SizedBox(
                width: frameWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FruitStandFrame(
                      fruit: Semantics(
                        image: true,
                        label: name,
                        child: PixelPicture(
                          art,
                          (pigment) => art.requirements[pigment]!,
                        ),
                      ),
                      plaque: _FramePlaque(
                        name,
                        colors: FactoryPalette.fruit(art),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _StandStat(
                            Icons.palette_outlined,
                            spanish
                                ? 'Pigmentos por rebote de color'
                                : 'Pigments per color bounce',
                            formatWholeNumber(stand.pigmentMultiplier),
                            color: fruitColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StandStat(
                            Icons.storefront_outlined,
                            spanish
                                ? 'Oro por fruta vendida'
                                : 'Gold per fruit sold',
                            sale,
                            color: fruitColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StandStat(
                            Icons.monetization_on_outlined,
                            spanish ? 'Oro por rebote' : 'Gold per bounce',
                            reward,
                            color: fruitColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filledTonal(
                key: const ValueKey('close-stand-details'),
                tooltip: spanish ? 'Cerrar' : 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      );
    },
  );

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
    return showDialog<void>(
      context: context,
      useSafeArea: balls == null,
      animationStyle: reduceMotion ? AnimationStyle.noAnimation : null,
      builder: (context) {
        final screen = MediaQuery.sizeOf(context);
        final size = math.min(
          280.0,
          math.min(screen.width * .68, screen.height * .55),
        );
        final picture = Semantics(
          image: true,
          label: name,
          child: PixelPicture(art, (p) => visible[p]!),
        );
        if (balls == null) {
          return AlertDialog(
            title: Text(name, textAlign: TextAlign.center),
            content: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: SizedBox.square(dimension: size, child: picture),
            ),
          );
        }
        final dialog = Dialog(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          constraints: const BoxConstraints(),
          child: SizedBox.square(
            dimension: size,
            child: FruitStandFrame(
              fruit: picture,
              plaque: _FramePlaque(name, colors: FactoryPalette.fruit(art)),
            ),
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            CompletionBackdrop(balls),
            SafeArea(
              child: Center(
                child: reduceMotion
                    ? dialog
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: .94, end: 1),
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        child: dialog,
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StandStat extends StatelessWidget {
  const _StandStat(this.icon, this.label, this.value, {required this.color});
  final IconData icon;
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
        child: WoodPlaque(
          square: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: color, shadows: _plaqueTextShadows),
              const SizedBox(height: 4),
              Text(
                value,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: color,
                  shadows: _plaqueTextShadows,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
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
