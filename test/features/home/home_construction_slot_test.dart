import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/floors/game_floor_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_object_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/home/presentation/home_construction_row.dart';
import 'package:bounce_ball/features/home/presentation/home_pet_strip.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/shared/widgets/emblems/construction_emblem.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Imágenes reales, con dos construcciones para el hámster y una para el conejo.
const _hamsterFirst = HomeUnlockableObjectDefinition(
  assetId: 'hamster_white_bed',
  petId: whiteHamsterId,
  pixels: 10,
);
const _hamsterSecond = HomeUnlockableObjectDefinition(
  assetId: 'hamster_cappuccino_bed',
  petId: whiteHamsterId,
  pixels: 20,
);
const _rabbit = HomeUnlockableObjectDefinition(
  assetId: 'rabbit_white_bed',
  petId: whiteRabbitId,
  pixels: 10,
);

Progress _hamsterUnlocked() {
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(1, whiteHamster.basePixels),
    whiteHamster.basePixels,
  );
  return progress;
}

void main() {
  final floor = gameFloorById(defaultGameFloorId);

  group('qué construcción muestra cada mascota', () {
    test('una por mascota: la que tiene en marcha', () {
      final home = HomeSimulation(
        _hamsterUnlocked(),
        objects: [_hamsterFirst, _hamsterSecond, _rabbit],
      );
      addTearDown(home.dispose);

      expect(pendingHomeConstructions(home, floor), [_hamsterFirst, _rabbit]);
    });

    test('al terminar una, la siguiente ocupa el mismo lugar', () {
      final progress = _hamsterUnlocked();
      final home = HomeSimulation(
        progress,
        objects: [_hamsterFirst, _hamsterSecond, _rabbit],
      );
      addTearDown(home.dispose);

      home.advance(20); // 10 px: termina la primera

      expect(home.isHomeObjectUnlocked(_hamsterFirst.assetId), isTrue);
      expect(pendingHomeConstructions(home, floor), [_hamsterSecond, _rabbit]);
    });

    test('al terminar la última, el indicador de esa mascota sale', () {
      final home = HomeSimulation(
        _hamsterUnlocked(),
        objects: [_hamsterFirst, _hamsterSecond, _rabbit],
      );
      addTearDown(home.dispose);

      home.advance(60); // 30 px: terminan las dos

      expect(pendingHomeConstructions(home, floor), [_rabbit]);
    });

    test('el lugar no cambia aunque el catálogo intercale mascotas', () {
      final home = HomeSimulation(
        _hamsterUnlocked(),
        objects: [_hamsterFirst, _rabbit, _hamsterSecond],
      );
      addTearDown(home.dispose);
      expect(pendingHomeConstructions(home, floor), [_hamsterFirst, _rabbit]);

      home.advance(20);

      expect(pendingHomeConstructions(home, floor), [_hamsterSecond, _rabbit]);
    });

    test('solo aparecen las mascotas del piso', () {
      final home = HomeSimulation(
        _hamsterUnlocked(),
        objects: [_hamsterFirst, _rabbit],
      );
      addTearDown(home.dispose);

      expect(
        pendingHomeConstructions(home, gameFloorById('farm')),
        isEmpty,
      );
    });
  });

  testWidgets('el indicador de la mascota cambia de obra sin moverse', (
    tester,
  ) async {
    final home = HomeSimulation(
      _hamsterUnlocked(),
      objects: [_hamsterFirst, _hamsterSecond],
    );
    addTearDown(home.dispose);
    final working = ValueNotifier<Set<String>>(const {});
    addTearDown(working.dispose);

    await tester.runAsync(loadScenarioCatalog);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              height: HomePetStrip.heightFor(hasConstructions: true),
              child: HomePetStrip(
                simulation: home,
                workingCommunityPetIds: working,
                floor: floor,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final slot = find.byKey(
      const ValueKey('home-construction-$whiteHamsterId'),
    );
    expect(slot, findsOneWidget);
    expect(find.byType(ConstructionEmblem), findsOneWidget);
    final before = tester.getCenter(slot);
    expect(
      tester.widget<ConstructionEmblem>(slot).imagePath,
      scenarioAssetById(_hamsterFirst.assetId)!.path,
    );
    expect(tester.widget<ConstructionEmblem>(slot).totalPixels, 10);

    home.advance(20); // termina la primera
    await tester.pump();

    // Mismo indicador, mismo lugar, ahora con la segunda obra y su propio total.
    expect(slot, findsOneWidget);
    expect(find.byType(ConstructionEmblem), findsOneWidget);
    expect(tester.getCenter(slot), before);
    final emblem = tester.widget<ConstructionEmblem>(slot);
    expect(emblem.imagePath, scenarioAssetById(_hamsterSecond.assetId)!.path);
    expect(emblem.totalPixels, 20);
    expect(emblem.progress.value, 0);
    expect(find.text('0%'), findsOneWidget);

    home.advance(40); // termina la segunda
    await tester.pump();

    expect(find.byType(ConstructionEmblem), findsNothing);
  });
}
