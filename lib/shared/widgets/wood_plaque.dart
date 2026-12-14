import 'package:flutter/material.dart';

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
    this.square = false,
    this.contentInsets,
    this.fitChild = true,
    super.key,
  });

  final Widget child;
  final WoodPlaqueSize size;
  final bool square;

  /// Absolute content insets. Defaults follow the safe area of each asset.
  final EdgeInsets? contentInsets;

  /// Scales the child down when it exceeds the sign's safe inner area.
  final bool fitChild;

  @override
  Widget build(BuildContext context) {
    final plaqueWidth = square ? size.squareSide : size.rectangleWidth;
    final plaqueHeight = square ? size.squareSide : size.rectangleHeight;
    final asset = square
        ? 'assets/images/ui/placa-madera-cuadrada.webp'
        : 'assets/images/ui/placa-madera-mediana.webp';

    final plaque = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final insets =
            contentInsets ??
            (square
                ? EdgeInsets.fromLTRB(
                    size.width * .16,
                    size.height * .16,
                    size.width * .16,
                    size.height * .16,
                  )
                : EdgeInsets.fromLTRB(
                    size.width * .10,
                    size.height * .32,
                    size.width * .10,
                    size.height * .32,
                  ));

        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              asset,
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
                  ? FittedBox(fit: BoxFit.scaleDown, child: child)
                  : child,
            ),
          ],
        );
      },
    );

    return Center(
      child: SizedBox(width: plaqueWidth, height: plaqueHeight, child: plaque),
    );
  }
}

class WoodPlaqueTitle extends StatelessWidget {
  const WoodPlaqueTitle({required this.child, required this.size, super.key});

  final Widget child;
  final WoodPlaqueSize size;

  @override
  Widget build(BuildContext context) => Center(
    child: WoodPlaque(size: size, child: child),
  );
}
