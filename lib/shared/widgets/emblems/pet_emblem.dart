import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../game_icons.dart';
import '../../rendering/construction_picture.dart';
import '../../../features/gacha/presentation/pet_stars.dart';
import '../../../features/pets/catalog/pet_catalog.dart';
import '../wood_plaque.dart';
import '../wood_plaque_config.dart';
import '../wood_plaque_text.dart';

/// Reusable pet emblem with its construction progress and availability state.
class PetEmblem extends StatelessWidget {
  const PetEmblem({
    required this.pet,
    required this.construction,
    required this.available,
    required this.size,
    required this.onTap,
    this.plaqueVariant,
    this.stars = 0,
    this.caption,
    super.key,
  });

  final PetDefinition pet;
  final ValueListenable<int> construction;
  final bool available;
  final double size;
  final VoidCallback onTap;
  final WoodPlaqueVariant? plaqueVariant;
  final int stars;

  /// Texto de la plaquita en vez del nivel: los pedazos de una mascota que aún
  /// no se tiene. Con él no se dibuja el candado.
  final String? caption;

  Widget _petImage() => Image.asset(
    pet.constructionAsset,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {
      if (!available) return;
      onTap();
    },
    child: SizedBox(
      width: size,
      height: size,
      child: WoodPlaque(
        size: WoodPlaqueSize.mega,
        dimensions: Size.square(size),
        variant: plaqueVariant ?? WoodPlaqueConfig.petEmblem,
        contentInsets: EdgeInsets.zero,
        fitChild: false,
        child: ValueListenableBuilder<int>(
          valueListenable: construction,
          builder: (context, pixels, _) {
            final level = pet.levelAt(pixels);
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: FractionallySizedBox(
                    widthFactor: .72,
                    heightFactor: .72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColorFiltered(
                          colorFilter: constructionShadow,
                          child: _petImage(),
                        ),
                        ClipPath(
                          clipper: ConstructionClipper(
                            pet.constructionWidth,
                            pet.constructionHeight,
                            // Sin conseguirla se ve toda en sombra.
                            caption == null ? pet.revealedCells(pixels) : 0,
                          ),
                          clipBehavior: Clip.hardEdge,
                          child: _petImage(),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: -2,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: WoodPlaqueText(
                      type: WoodPlaqueTextType.smallChip,
                      text: caption ?? 'Lv. $level',
                      dimensions: Size(size * .62, size * .28),
                      contentInsets: EdgeInsets.symmetric(
                        horizontal: size * .04,
                        vertical: size * .01,
                      ),
                    ),
                  ),
                ),
                if (stars > 0)
                  Positioned(
                    top: size * .06,
                    left: 0,
                    right: 0,
                    child: Center(child: PetStars(stars, size: size * .14)),
                  ),
                if (!available && caption == null)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: GameIcon(GameIcon.lock, size: 26),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
