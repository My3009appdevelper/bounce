import 'package:flutter/material.dart';

/// Source artwork used by [WoodPlaque]. The dimensions are encoded in each
/// asset filename so variants are easy to identify in the asset folder.
enum WoodPlaqueVariant {
  square256x256(256, 256),
  portrait256x512(256, 512),
  square512x512(512, 512),
  landscape384x256(384, 256),
  portrait384x512(384, 512),
  portraitTransparent384x512(
    384,
    512,
    assetFileName: 'placa-madera-trans-384x512.webp',
  ),
  landscape640x256(640, 256),
  landscape640x512(640, 512),
  landscape896x256(896, 256),
  landscape896x512(896, 512),
  landscape1280x256(1280, 256),
  landscape1280x512(1280, 512),
  round256x256(256, 256, isRound: true),
  round512x512(512, 512, isRound: true),
  round1024x1024(1024, 1024, isRound: true),
  flowerPlant1(1254, 1254, assetFileName: 'planta_flores1.webp'),
  flowerPlant2(1254, 1254, assetFileName: 'planta_flores2.webp'),
  flowerPlant3(1254, 1254, assetFileName: 'planta_flores3.webp'),
  flowerPlant4(1254, 1254, assetFileName: 'planta_flores4.webp'),
  flowerPlant5(1254, 1254, assetFileName: 'planta_flores5.webp');

  const WoodPlaqueVariant(
    this.pixelWidth,
    this.pixelHeight, {
    this.isRound = false,
    this.assetFileName,
  });

  final int pixelWidth;
  final int pixelHeight;
  final bool isRound;
  final String? assetFileName;

  String get assetPath {
    if (assetFileName case final fileName?) {
      return 'assets/images/ui/placas/$fileName';
    }
    return isRound
        ? 'assets/images/ui/placas/placa-redonda-${pixelWidth}x$pixelHeight.webp'
        : 'assets/images/ui/placas/placa-madera-${pixelWidth}x$pixelHeight.webp';
  }

  bool get isSquare => pixelWidth == pixelHeight;
  bool get isPortrait => pixelHeight > pixelWidth;
}

/// Fixed logical-pixel dimensions for square and rectangular plaque variants.
enum WoodPlaqueSize {
  small(squareSide: 32, rectangleWidth: 60, rectangleHeight: 30),
  medium(squareSide: 48, rectangleWidth: 112, rectangleHeight: 56),
  large(squareSide: 96, rectangleWidth: 192, rectangleHeight: 96),
  mega(squareSide: 180, rectangleWidth: 256, rectangleHeight: 128);

  const WoodPlaqueSize({
    required this.squareSide,
    required this.rectangleWidth,
    required this.rectangleHeight,
  });

  final double squareSide;
  final double rectangleWidth;
  final double rectangleHeight;
}

/// Draws the shared wooden sign with content sized for its safe inner area.
class WoodPlaque extends StatelessWidget {
  const WoodPlaque({
    required this.child,
    required this.size,
    this.variant,
    this.dimensions,
    this.contentInsets,
    this.fitChild = true,
    super.key,
  });

  final Widget child;
  final WoodPlaqueSize size;

  /// Overrides the default square or rectangular plaque artwork for this use.
  /// The selected image keeps its aspect ratio by default.
  final WoodPlaqueVariant? variant;

  /// Overrides the plaque's layout size while preserving its artwork variant.
  /// Omit this to use the fixed dimensions from [WoodPlaqueSize].
  final Size? dimensions;

  /// Absolute content insets. Defaults follow the safe area of each asset.
  final EdgeInsets? contentInsets;

  /// Scales the child down when it exceeds the sign's safe inner area.
  final bool fitChild;

  @override
  Widget build(BuildContext context) {
    final selectedVariant = variant ?? WoodPlaqueVariant.landscape640x256;
    final naturalSize = _sizeForVariant(size, variant);
    final plaqueWidth = dimensions?.width ?? naturalSize.width;
    final plaqueHeight = dimensions?.height ?? naturalSize.height;
    // The default rectangular asset keeps its legacy layout. Explicit variants
    // derive their geometry from the selected artwork and keep its aspect.
    final imageSize = variant == null
        ? Size(plaqueWidth, plaqueHeight)
        : applyBoxFit(
            BoxFit.contain,
            Size(
              selectedVariant.pixelWidth.toDouble(),
              selectedVariant.pixelHeight.toDouble(),
            ),
            Size(plaqueWidth, plaqueHeight),
          ).destination;
    final imageLeft = (plaqueWidth - imageSize.width) / 2;
    final imageTop = (plaqueHeight - imageSize.height) / 2;
    final useSquareInsets = selectedVariant.isSquare;
    final usePortraitInsets = selectedVariant.isPortrait;

    final plaqueImage = Positioned(
      left: imageLeft,
      top: imageTop,
      width: imageSize.width,
      height: imageSize.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final imageSize = constraints.biggest;
          final insets =
              contentInsets ??
              (useSquareInsets || usePortraitInsets
                  ? EdgeInsets.fromLTRB(
                      imageSize.width * .16,
                      imageSize.height * .16,
                      imageSize.width * .16,
                      imageSize.height * .16,
                    )
                  : EdgeInsets.fromLTRB(
                      imageSize.width * .10,
                      imageSize.height * .14,
                      imageSize.width * .10,
                      imageSize.height * .14,
                    ));
          final fittedChild = child is Stack
              ? LimitedBox(
                  maxWidth: (imageSize.width - insets.horizontal)
                      .clamp(0.0, imageSize.width)
                      .toDouble(),
                  maxHeight: (imageSize.height - insets.vertical)
                      .clamp(0.0, imageSize.height)
                      .toDouble(),
                  child: child,
                )
              : child;

          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                selectedVariant.assetPath,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
                excludeFromSemantics: true,
              ),
              Positioned.fill(
                left: insets.left,
                top: insets.top,
                right: insets.right,
                bottom: insets.bottom,
                child: fitChild
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: fittedChild,
                      )
                    : child,
              ),
            ],
          );
        },
      ),
    );

    return Center(
      child: SizedBox(
        width: plaqueWidth,
        height: plaqueHeight,
        child: Stack(fit: StackFit.expand, children: [plaqueImage]),
      ),
    );
  }

  Size _sizeForVariant(WoodPlaqueSize size, WoodPlaqueVariant? variant) {
    if (variant == null) {
      return Size(size.rectangleWidth, size.rectangleHeight);
    }
    if (variant.isSquare) return Size.square(size.squareSide);

    final longSide = size.rectangleWidth;
    final aspectRatio = variant.pixelWidth / variant.pixelHeight;
    return variant.isPortrait
        ? Size(longSide * aspectRatio, longSide)
        : Size(longSide, longSide / aspectRatio);
  }
}

class WoodPlaqueTitle extends StatelessWidget {
  const WoodPlaqueTitle({
    required this.child,
    required this.size,
    this.variant,
    super.key,
  });

  final Widget child;
  final WoodPlaqueSize size;
  final WoodPlaqueVariant? variant;

  @override
  Widget build(BuildContext context) => Center(
    child: WoodPlaque(size: size, variant: variant, child: child),
  );
}
