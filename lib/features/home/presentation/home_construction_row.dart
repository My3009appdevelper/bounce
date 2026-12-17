import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/emblems/construction_emblem.dart';
import '../../../shared/widgets/progress/pixel_progress.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../scenarios/scenario_catalog.dart';
import '../../floors/game_floor_catalog.dart';
import '../domain/home_object_catalog.dart';
import '../domain/home_simulation.dart';

/// Construcciones locales del piso que están por construirse: una por mascota,
/// la que esa mascota tiene en marcha.
///
/// Se muestran en la pestaña de Mascotas. Cuando una mascota termina una
/// construcción se celebra, queda disponible en el builder de Home y, si le
/// queda otra, aparece en el mismo lugar de la fila; si no le queda ninguna, su
/// indicador sale. El orden es el de la primera construcción de cada mascota en
/// el catálogo, así que un indicador no se mueve al cambiar de obra.
List<HomeUnlockableObjectDefinition> pendingHomeConstructions(
  HomeSimulation simulation,
  GameFloorDefinition floor,
) {
  final result = <HomeUnlockableObjectDefinition>[];
  final seenPets = <String>{};
  for (final object in simulation.objects) {
    if (!floor.petIds.contains(object.petId) || !seenPets.add(object.petId)) {
      continue;
    }
    for (final candidate in simulation.objects) {
      if (candidate.petId == object.petId &&
          !simulation.isHomeObjectUnlocked(candidate.assetId)) {
        result.add(candidate);
        break;
      }
    }
  }
  return result;
}

/// Emblema circular de madera de una construcción de Home pendiente, igual al
/// de las frutas y las mascotas.
///
/// Tiene uno de tres estados: bloqueado (candado, la mascota aún no se
/// desbloquea), construyendo (sin icono) o mascota ocupada (maletín, la mascota
/// está en una obra comunitaria).
class HomeConstructionEmblem extends StatelessWidget {
  const HomeConstructionEmblem({
    required this.simulation,
    required this.workingCommunityPetIds,
    required this.object,
    required this.size,
    this.compact = false,
    super.key,
  });

  /// Como distintivo, sin porcentaje.
  final bool compact;

  final HomeSimulation simulation;
  final ValueListenable<Set<String>> workingCommunityPetIds;
  final HomeUnlockableObjectDefinition object;
  final double size;

  @override
  Widget build(BuildContext context) {
    final pet = petForId(object.petId);
    final asset = scenarioAssetById(object.assetId);
    final path = asset?.path;
    if (pet == null || path == null) return const SizedBox.shrink();

    final petUnlocked = simulation.isUnlocked(pet);
    return ConstructionEmblem(
      // Un indicador por mascota: al terminar una obra, la siguiente ocupa el
      // mismo lugar.
      key: ValueKey('home-construction-${object.petId}'),
      imagePath: path,
      gridWidth: object.constructionWidth,
      gridHeight: object.constructionHeight,
      totalPixels: object.requiredPixels,
      // El progreso es siempre el de la propia construcción: sin mascota desbloqueada es 0.
      progress: simulation.homeObjectConstructionFor(object.assetId),
      size: size,
      compact: compact,
      state: !petUnlocked
          ? ConstructionEmblemState.locked
          : workingCommunityPetIds.value.contains(pet.id)
          ? ConstructionEmblemState.petAway
          : ConstructionEmblemState.building,
      onTap: () => unawaited(
        showHomeConstructionProgress(
          context,
          simulation,
          workingCommunityPetIds,
          object,
        ),
      ),
    );
  }
}

/// Muestra cuánto falta para que la mascota termine la cama de Home.
Future<void> showHomeConstructionProgress(
  BuildContext context,
  HomeSimulation simulation,
  ValueListenable<Set<String>> workingCommunityPetIds,
  HomeUnlockableObjectDefinition object,
) async {
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  final pet = petForId(object.petId);
  final asset = scenarioAssetById(object.assetId);
  if (pet == null || asset == null || asset.path == null) return;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => ValueListenableBuilder<int>(
      valueListenable: simulation.unlockedPets,
      builder: (context, _, _) => ValueListenableBuilder<int>(
        valueListenable: simulation.homeObjectConstructionFor(object.assetId),
        builder: (context, pixels, _) => ValueListenableBuilder<Set<String>>(
          valueListenable: workingCommunityPetIds,
          builder: (context, workingPetIds, _) {
            final petUnlocked = simulation.isUnlocked(pet);
            final visiblePixels = pixels.clamp(0, object.requiredPixels);
            final current = simulation.currentConstructionOf(pet);
            final status = !petUnlocked
                ? (spanish
                      ? 'Consigue a ${pet.nameEs} con boletos para que empiece a construir.'
                      : 'Get ${pet.nameEn} with tickets so it starts building.')
                : workingPetIds.contains(pet.id)
                ? (spanish
                      ? 'Esta mascota está en una construcción comunitaria. Su construcción no avanza hasta que regrese.'
                      : 'This pet is at a community construction. Its construction does not progress until it returns.')
                : current != null && current.assetId != object.assetId
                ? (spanish
                      ? '${pet.nameEs} la hará después de terminar ${scenarioAssetById(current.assetId)?.name(true) ?? 'su obra actual'}.'
                      : '${pet.nameEn} will build it after finishing ${scenarioAssetById(current.assetId)?.name(false) ?? 'its current work'}.')
                : (spanish
                      ? '${pet.nameEs} está construyendo esto.'
                      : '${pet.nameEn} is building this.');

            return BounceAlertDialog(
              maxWidth: 380,
              title: Text(asset.name(spanish), textAlign: TextAlign.center),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 128,
                      height: 128,
                      child: Image.asset(
                        asset.path!,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(status, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    PixelProgress(
                      key: const ValueKey('home-construction-progress'),
                      done: visiblePixels,
                      required: object.requiredPixels,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
