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

/// Mascotas del piso con su construcción local justo debajo, en un solo
/// deslizador: al mover uno se mueven los dos y cada construcción queda bajo
/// la mascota que la hace.
///
/// Una mascota sin construcciones pendientes deja su hueco vacío para que las
/// demás columnas no se muevan. Si ninguna tiene una pendiente, la fila de
/// construcciones desaparece y solo quedan las mascotas.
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
  static const double rowGap = 6;
  static const double verticalPadding = 8;

  /// Alto que necesita la franja, con o sin construcciones pendientes.
  static double heightFor({required bool hasConstructions}) =>
      emblemSize +
      (hasConstructions ? rowGap + emblemSize : 0) +
      verticalPadding * 2;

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
      height: heightFor(hasConstructions: pending.isNotEmpty),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final pet in floor.pets)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: emblemSpacing / 2,
                  ),
                  child: Column(
                    key: ValueKey('home-pet-column-${pet.id}'),
                    mainAxisSize: MainAxisSize.min,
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
                      if (pending.isNotEmpty) ...[
                        const SizedBox(height: rowGap),
                        SizedBox.square(
                          dimension: emblemSize,
                          child: pending[pet.id] == null
                              ? null
                              : HomeConstructionEmblem(
                                  simulation: simulation,
                                  workingCommunityPetIds:
                                      workingCommunityPetIds,
                                  object: pending[pet.id]!,
                                  size: emblemSize,
                                ),
                        ),
                      ],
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
