import 'package:bounce_ball/shared/widgets/progress/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../domain/pet_balance.dart';
import '../../factory/domain/progress.dart';
import '../catalog/pet_catalog.dart';
import '../../home/domain/home_simulation.dart';

void showPetProgress(
  BuildContext context,
  HomeSimulation simulation,
  PetDefinition pet,
) {
  final es = Localizations.localeOf(context).languageCode == 'es';

  final name = es ? pet.nameEs : pet.nameEn;

  showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);

      final textStyle = theme.textTheme.bodyMedium?.copyWith(
        color: FactoryPalette.plaqueText,
        fontWeight: FontWeight.w800,
        shadows: const [
          Shadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 1)),
        ],
      );

      return BounceDialog(
        maxWidth: 360,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        padding: EdgeInsets.zero,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
                child: ValueListenableBuilder<int>(
                  valueListenable: simulation.constructionFor(pet),
                  builder: (context, pixels, _) {
                    final level = pet.levelAt(pixels);

                    final required = PetBalance.requiredPixels(
                      level + 1,
                      pet.basePixels,
                    );

                    final done =
                        (pixels -
                                PetBalance.cumulativePixels(
                                  level,
                                  pet.basePixels,
                                ))
                            .clamp(0, required);

                    final fraction = required > 0
                        ? (done / required).clamp(0.0, 1.0).toDouble()
                        : 0.0;

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Nombre de la mascota.
                        // Cartel rectangular largo de madera.
                        WoodPlaque(
                          size: WoodPlaqueSize.large,
                          fitChild: false,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                name,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: FactoryPalette.plaqueText,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Imagen transparente de la mascota.
                        SizedBox(
                          width: 144,
                          height: 144,
                          child: Image.asset(
                            pet.constructionAsset,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Nivel actual y siguiente nivel.
                        Text(
                          '${es ? 'Nivel' : 'Level'} '
                          '$level → ${level + 1}',
                          textAlign: TextAlign.center,
                          style: textStyle?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Barra de progreso y píxeles construidos.
                        Row(
                          children: [
                            Expanded(
                              flex: 6,
                              child: FactoryProgressBar(
                                value: fraction,
                                height: 20,
                              ),
                            ),

                            const SizedBox(width: 10),

                            // Píxeles hechos / requeridos.
                            Expanded(
                              flex: 4,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${formatWholeNumber(done.toInt())} / ${formatWholeNumber(required.toInt())} px',
                                  textAlign: TextAlign.center,
                                  style: textStyle?.copyWith(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 4),
                      ],
                    );
                  },
                ),
              ),

              // Botón cuadrado de madera para cerrar.
              // Esquina superior derecha.
              Positioned(
                top: 8,
                right: 8,
                child: Tooltip(
                  message: es ? 'Cerrar' : 'Close',
                  child: SizedBox.square(
                    dimension: 40,
                    child: WoodPlaqueButton(
                      onPressed: () => Navigator.pop(context),
                      size: WoodPlaqueSize.small,
                      square: true,
                      fitChild: false,
                      child: Icon(
                        Icons.close_rounded,
                        size: 24,
                        color: FactoryPalette.plaqueText,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
