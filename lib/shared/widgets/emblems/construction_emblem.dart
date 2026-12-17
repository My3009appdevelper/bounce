import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../game_icons.dart';
import '../../rendering/construction_picture.dart';
import '../wood_plaque.dart';
import '../wood_plaque_config.dart';
import '../wood_plaque_text.dart';

/// Estado de una construcción local según su mascota.
enum ConstructionEmblemState {
  /// La mascota dueña todavía no se desbloquea: la construcción no avanza.
  locked,

  /// La mascota está en casa y la construcción avanza.
  building,

  /// La mascota está en una obra comunitaria y no puede construir aquí.
  petAway,
}

/// Emblema circular de una construcción local en progreso.
///
/// Usa el mismo marco de madera, tamaño del dibujo y revelado por píxeles que
/// `PetEmblem`. La insignia inferior muestra el porcentaje construido y el
/// icono central, si lo hay, indica por qué la construcción no avanza.
class ConstructionEmblem extends StatelessWidget {
  const ConstructionEmblem({
    required this.imagePath,
    required this.gridWidth,
    required this.gridHeight,
    required this.totalPixels,
    required this.progress,
    required this.size,
    required this.onTap,
    this.state = ConstructionEmblemState.building,
    this.plaqueVariant,
    this.compact = false,
    super.key,
  });

  /// Como distintivo en la esquina de otro emblema: sin porcentaje y con el
  /// dibujo más grande dentro del marco.
  final bool compact;

  final String imagePath;

  /// Cuadrícula de píxeles sobre la que se revela la construcción.
  final int gridWidth, gridHeight;

  /// Píxeles necesarios para terminar la construcción.
  final int totalPixels;
  final ValueListenable<int> progress;
  final double size;
  final VoidCallback onTap;

  final ConstructionEmblemState state;
  final WoodPlaqueVariant? plaqueVariant;

  Widget _image() => Image.asset(
    imagePath,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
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
          valueListenable: progress,
          builder: (context, pixels, _) {
            final done = pixels.clamp(0, totalPixels);
            final percent = totalPixels == 0 ? 0 : done * 100 ~/ totalPixels;
            final stateIcon = switch (state) {
              ConstructionEmblemState.locked => Icons.lock_rounded,
              ConstructionEmblemState.petAway => Icons.work_rounded,
              ConstructionEmblemState.building => null,
            };
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: FractionallySizedBox(
                    widthFactor: compact ? .8 : .72,
                    heightFactor: compact ? .8 : .72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColorFiltered(
                          colorFilter: constructionShadow,
                          child: _image(),
                        ),
                        ClipPath(
                          clipper: ConstructionClipper(
                            gridWidth,
                            gridHeight,
                            done,
                          ),
                          clipBehavior: Clip.hardEdge,
                          child: _image(),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!compact)
                  Positioned(
                    bottom: -2,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: WoodPlaqueText(
                        type: WoodPlaqueTextType.smallChip,
                        text: '$percent%',
                        dimensions: Size(size * .62, size * .28),
                        contentInsets: EdgeInsets.symmetric(
                          horizontal: size * .04,
                          vertical: size * .01,
                        ),
                      ),
                    ),
                  ),
                if (stateIcon != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: state == ConstructionEmblemState.locked
                            ? GameIcon(
                                GameIcon.lock,
                                size: compact ? size * .5 : 26,
                              )
                            : Icon(
                                stateIcon,
                                size: compact ? size * .5 : 18,
                                color: Colors.white,
                              ),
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
