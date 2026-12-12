import 'package:bounce_ball/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import 'factory_chrome.dart';
import 'fruit_palette.dart';
import 'pet_balance.dart';
import 'progress.dart';
import 'pet_catalog.dart';
import 'home_simulation.dart';

void showPetProgress(
  BuildContext context,
  HomeSimulation simulation,
  PetDefinition pet,
) {
  final es = Localizations.localeOf(context).languageCode == 'es';

  final name = switch (pet.id) {
    'hamster_white' => es ? 'Hámster blanco' : 'White hamster',
    _ => pet.id,
  };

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

      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: FactoryGrass(
            shaded: true,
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
                            SizedBox(
                              width: double.infinity,
                              height: 108,
                              child: DecoratedBox(
                                decoration: const BoxDecoration(
                                  image: DecorationImage(
                                    image: AssetImage(
                                      'assets/images/placa-madera-mediana.png',
                                    ),
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        name,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                              color: FactoryPalette.plaqueText,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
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
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.pop(context),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              image: DecorationImage(
                                image: AssetImage(
                                  'assets/images/placa-madera-cuadrada.png',
                                ),
                                fit: BoxFit.contain,
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                Icons.close_rounded,
                                size: 24,
                                color: FactoryPalette.plaqueText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
