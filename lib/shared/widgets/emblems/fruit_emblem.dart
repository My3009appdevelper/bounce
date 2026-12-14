import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared fruit frame used by plot signs, Home and fruit details.
class FruitEmblem extends StatelessWidget {
  const FruitEmblem({
    required this.fruit,
    this.plaque,
    this.chip,
    this.showBottomWood = true,
    this.showChip = true,
    super.key,
  });

  static const _plotSprite =
      'assets/images/plots/cartel-parcela-sin-boton.webp';
  static const _circleSprite = 'assets/images/ui/aro-bola-especial.webp';
  static const _aspectRatio = 1312 / 1199;
  static const _badgeWidth = .30;
  static const _badgeHeight = .18;

  static Size badgeSizeFor(Size bounds) {
    final width = math.min(bounds.width, bounds.height * _aspectRatio);
    return Size(width * _badgeWidth, width / _aspectRatio * _badgeHeight);
  }

  final Widget fruit;
  final Widget? plaque;
  final Widget? chip;
  final bool showBottomWood;
  final bool showChip;

  @override
  Widget build(BuildContext context) =>
      showBottomWood ? _buildPlotEmblem() : _buildCircularEmblem();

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
              Image.asset(
                _plotSprite,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
                excludeFromSemantics: true,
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
            Image(
              image: ResizeImage(AssetImage(_circleSprite), width: 144),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              excludeFromSemantics: true,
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
}
