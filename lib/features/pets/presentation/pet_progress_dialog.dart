import '../../../shared/widgets/progress/pixel_progress.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../gacha/presentation/pet_stat_plaques.dart';
import '../domain/pet_balance.dart';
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

                    return SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Nombre de la mascota.
                          // Cartel rectangular largo de madera.
                          BounceDialogTitle(
                            child: Text(name, textAlign: TextAlign.center),
                          ),

                          const SizedBox(height: 8),

                          // Imagen transparente de la mascota.
                          SizedBox(
                            width: 144,
                            height: 144,
                            child: Image.asset(
                              pet.constructionAsset,
                              key: const ValueKey('pet-progress-image'),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.none,
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Nivel actual.
                          Text(
                            '${es ? 'Nivel' : 'Level'} $level',
                            key: const ValueKey('pet-progress-level'),
                            textAlign: TextAlign.center,
                            style: textStyle?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(height: 8),

                          // "Nivel N:" a la izquierda, la barra a la derecha y
                          // los píxeles debajo (igual que en las construcciones).
                          PixelProgress(
                            done: done.toInt(),
                            required: required.toInt(),
                            label: '${es ? 'Nivel' : 'Level'} ${level + 1}:',
                            labelKey: const ValueKey('pet-progress-next-level'),
                            barKey: const ValueKey('pet-progress-bar'),
                            pixelsKey: const ValueKey('pet-progress-pixels'),
                          ),

                          const SizedBox(height: 14),

                          // Pedazos, estrellas y px/s en cuadrados de madera.
                          PetStatPlaques(
                            progress: simulation.progress,
                            pet: pet,
                            level: level,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              BounceDialogCloseButton(
                tooltip: es ? 'Cerrar' : 'Close',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      );
    },
  );
}
