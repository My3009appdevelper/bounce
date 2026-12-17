import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/artwork/fruit_palette.dart';

/// Las estrellas ganadas de una mascota, en una fila.
class PetStars extends StatelessWidget {
  const PetStars(
    this.stars, {
    this.size = 10,
    this.color = FactoryPalette.hudTitle,
    super.key,
  });

  final int stars;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < stars; i++)
        GameIcon(GameIcon.star, size: size),
    ],
  );
}

/// Las estrellas ganadas, juntas: hasta tres arriba y las demás debajo. Sin
/// ninguna se ve una vacía.
class PetStarCluster extends StatelessWidget {
  const PetStarCluster(
    this.stars, {
    this.size = 22,
    this.color = FactoryPalette.hudTitle,
    super.key,
  });

  final int stars;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => stars == 0
      ? Opacity(
          opacity: .35,
          child: GameIcon(GameIcon.star, size: size),
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PetStars(math.min(stars, 3), size: size, color: color),
            if (stars > 3) PetStars(stars - 3, size: size, color: color),
          ],
        );
}
