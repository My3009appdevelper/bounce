import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../wood_plaque.dart';
import '../wood_plaque_config.dart';
import '../wood_plaque_text.dart';

/// Shared fruit frame used by plot signs, Home and fruit details.
class FruitEmblem extends StatelessWidget {
  const FruitEmblem({
    required this.fruit,
    this.plaque,
    this.chip,
    this.secondaryChip,
    this.plaqueVariant,
    this.showBottomWood = true,
    this.showChip = true,
    this.showCaptionBelowCircle = false,
    super.key,
  });

  static const _aspectRatio = 1312 / 1199;
  static const _badgeWidth = .30;
  static const _badgeHeight = .18;
  // Match the pet emblem plaque proportions. Fruit stock sits at the top of
  // the circle and the price plaque overlaps its bottom edge.
  static const _captionWidth = .62;
  static const _captionHeight = .28;
  static const _captionedPanelWidth = 1.9;

  static Size _quantityPlaqueSizeFor(double circleSize) =>
      Size(circleSize * _captionWidth, circleSize * _captionHeight);

  static Size badgeSizeFor(Size bounds) =>
      _quantityPlaqueSizeFor(math.min(bounds.width, bounds.height));

  static EdgeInsets plaqueInsetsFor(Size plaqueSize) {
    final circleSize = plaqueSize.height / _captionHeight;
    return EdgeInsets.symmetric(
      horizontal: circleSize * .04,
      vertical: circleSize * .01,
    );
  }

  final Widget fruit;
  final Widget? plaque;
  final Widget? chip;
  final Widget? secondaryChip;
  final WoodPlaqueVariant? plaqueVariant;
  final bool showBottomWood;
  final bool showChip;
  final bool showCaptionBelowCircle;

  @override
  Widget build(BuildContext context) => showCaptionBelowCircle
      ? _buildCaptionedCircle()
      : showBottomWood
      ? _buildPlotEmblem()
      : _buildCircularEmblem();

  Widget _buildPlotEmblem() => Center(
    child: AspectRatio(
      aspectRatio: _aspectRatio,
      child: LayoutBuilder(
        builder: (context, space) {
          // Artwork, optional chip and lower plaque share the plot sprite.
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
              Positioned.fill(
                child: WoodPlaque(
                  size: WoodPlaqueSize.mega,
                  dimensions: Size(space.maxWidth, space.maxHeight),
                  variant: plaqueVariant ?? WoodPlaqueConfig.fruitPlotFrame,
                  contentInsets: EdgeInsets.zero,
                  fitChild: false,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: region(.26, .16, .48, .48),
                child: fruit,
              ),
              if (showChip && chip != null)
                Positioned.fromRect(
                  rect: region(.53, .55, _badgeWidth, _badgeHeight),
                  child: chip!,
                ),
              if (plaque case final label?)
                Positioned.fromRect(
                  rect: region(.15, .75, .70, .18),
                  child: label,
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _buildCircularEmblem() => Center(
    child: AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, space) => Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: WoodPlaque(
                size: WoodPlaqueSize.mega,
                dimensions: Size(space.maxWidth, space.maxHeight),
                variant:
                    plaqueVariant ??
                    (space.maxWidth > 144
                        ? WoodPlaqueConfig.fruitEmblemLarge
                        : WoodPlaqueConfig.fruitEmblemCompact),
                contentInsets: EdgeInsets.zero,
                fitChild: false,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              left: space.maxWidth * .225,
              right: space.maxWidth * .225,
              top: space.maxHeight * .225,
              bottom: space.maxHeight * .225,
              child: fruit,
            ),
            if (showChip && chip != null)
              Positioned.fromRect(
                rect: Rect.fromLTWH(
                  space.maxWidth * .64,
                  space.maxHeight * .06,
                  space.maxWidth * .30,
                  space.maxHeight * .20,
                ),
                child: chip!,
              ),
          ],
        ),
      ),
    ),
  );

  Widget _buildCaptionedCircle() => Center(
    child: AspectRatio(
      aspectRatio: secondaryChip == null ? 1 : _captionedPanelWidth,
      child: LayoutBuilder(
        builder: (context, space) {
          final panelWidthFactor = secondaryChip == null
              ? 1.0
              : _captionedPanelWidth;
          final circleSize = math.min(
            space.maxWidth / panelWidthFactor,
            space.maxHeight,
          );
          final badgeSize = _quantityPlaqueSizeFor(circleSize);
          final circleLeft = (space.maxWidth - circleSize) / 2;
          final frameVariant =
              plaqueVariant ??
              (circleSize > 144
                  ? WoodPlaqueConfig.fruitEmblemLarge
                  : WoodPlaqueConfig.fruitEmblemCompact);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: circleLeft,
                top: 0,
                width: circleSize,
                height: circleSize,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child: WoodPlaque(
                        size: WoodPlaqueSize.mega,
                        dimensions: Size.square(circleSize),
                        variant: frameVariant,
                        contentInsets: EdgeInsets.zero,
                        fitChild: false,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Positioned.fill(
                      left: circleSize * .225,
                      right: circleSize * .225,
                      top: circleSize * _captionHeight,
                      bottom: circleSize * _captionHeight,
                      child: fruit,
                    ),
                  ],
                ),
              ),
              if (showChip && chip != null)
                Positioned(
                  top: -2,
                  left: circleLeft + (circleSize - badgeSize.width) / 2,
                  width: badgeSize.width,
                  height: badgeSize.height,
                  child: chip!,
                ),
              if (showChip && secondaryChip != null)
                Positioned(
                  top: 0,
                  right: 0,
                  width: badgeSize.width,
                  height: badgeSize.height,
                  child: secondaryChip!,
                ),
              if (plaque != null)
                Positioned(
                  left: circleLeft,
                  bottom: -2,
                  width: circleSize,
                  child: Center(
                    child: WoodPlaqueText(
                      type: WoodPlaqueTextType.smallChip,
                      dimensions: badgeSize,
                      contentInsets: plaqueInsetsFor(badgeSize),
                      child: plaque!,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
