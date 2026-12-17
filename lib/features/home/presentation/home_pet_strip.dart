import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../shared/widgets/emblems/pet_emblem.dart';
import '../../floors/game_floor_catalog.dart';
import '../../gacha/domain/gacha.dart';
import '../../pets/presentation/pet_progress_dialog.dart';
import '../../scenarios/scenario_catalog.dart';
import '../domain/home_object_catalog.dart';
import '../domain/home_simulation.dart';
import 'home_construction_row.dart';

/// Las mascotas del piso en un deslizador. La construcción que cada una tiene
/// en marcha va como un distintivo chico en su esquina de arriba.
class HomePetStrip extends StatelessWidget {
  const HomePetStrip({
    required this.simulation,
    required this.workingCommunityPetIds,
    required this.floor,
    super.key,
  });

  /// Tamaño de todos los emblemas: el de las mascotas.
  static const double emblemSize = 56.0 * 1.12;
  static const double emblemSpacing = 8;
  static const double verticalPadding = 8;

  /// El distintivo de la construcción y lo que se sale de la esquina.
  static const double badgeSize = 28;
  static const double _badgeOverhang = 4;

  /// Alto de la franja.
  static const double height = emblemSize + verticalPadding * 2;

  final HomeSimulation simulation;
  final ValueListenable<Set<String>> workingCommunityPetIds;
  final GameFloorDefinition floor;

  @override
  Widget build(BuildContext context) {
    // El catálogo de escenarios se carga una sola vez. Mientras no esté listo,
    // las mascotas ya se ven y las construcciones dejan su hueco vacío.
    if (scenarioAssets.isNotEmpty) return _content(context);
    return FutureBuilder<void>(
      future: loadScenarioCatalog(),
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: simulation.unlockedHomeObjects,
    builder: (context, _, _) => ValueListenableBuilder<int>(
      valueListenable: simulation.unlockedPets,
      builder: (context, _, _) => ValueListenableBuilder<int>(
        valueListenable: simulation.gachaPulls,
        builder: (context, _, _) => ValueListenableBuilder<Set<String>>(
          valueListenable: workingCommunityPetIds,
          builder: (context, _, _) {
            final pending = {
              for (final object in pendingHomeConstructions(simulation, floor))
                object.petId: object,
            };
            return Center(child: _scrollable(context, pending));
          },
        ),
      ),
    ),
  );

  // El LayoutBuilder va fuera del scroll: dentro recibiría un ancho infinito.
  Widget _scrollable(
    BuildContext context,
    Map<String, HomeUnlockableObjectDefinition> pending,
  ) => LayoutBuilder(
    builder: (context, viewport) => SizedBox(
      height: height,
      child: SingleChildScrollView(
        key: const ValueKey('home-pet-emblems-scroll'),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(vertical: verticalPadding),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: viewport.maxWidth),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final pet in floor.pets)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: emblemSpacing / 2,
                  ),
                  child: Stack(
                    key: ValueKey('home-pet-column-${pet.id}'),
                    clipBehavior: Clip.none,
                    children: [
                      PetEmblem(
                        pet: pet,
                        construction: simulation.constructionFor(pet),
                        available: simulation.isUnlocked(pet),
                        stars: simulation.progress.petStars(pet),
                        // Sin conseguirla: le falta su primer pedazo.
                        caption: simulation.isUnlocked(pet) ? null : '0/1',
                        size: emblemSize,
                        onTap: () => showPetProgress(context, simulation, pet),
                      ),
                      if (pending[pet.id] case final object?)
                        Positioned(
                          top: -_badgeOverhang,
                          right: -_badgeOverhang,
                          child: HomeConstructionEmblem(
                            simulation: simulation,
                            workingCommunityPetIds: workingCommunityPetIds,
                            object: object,
                            size: badgeSize,
                            compact: true,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
