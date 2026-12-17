import 'package:bounce_ball/shared/widgets/game_icons.dart';
import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/floors/game_floor_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_object_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/home/presentation/factory_home.dart';
import 'package:bounce_ball/features/home/presentation/home_construction_row.dart';
import 'package:bounce_ball/features/home/presentation/home_pet_strip.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/shared/widgets/emblems/construction_emblem.dart';
import 'package:bounce_ball/shared/widgets/emblems/pet_emblem.dart';
import 'package:bounce_ball/shared/widgets/progress/factory_progress_bar.dart';
import 'package:bounce_ball/shared/widgets/progress/pixel_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// La fila muestra un emblema por mascota (la construcción que tiene en marcha),
/// no uno por objeto.
final _petsWithConstructions = homeUnlockableObjects
    .map((object) => object.petId)
    .toSet()
    .length;

String _bedFor(String petId) =>
    homeUnlockableObjects.firstWhere((object) => object.petId == petId).assetId;

GameFloorDefinition _floorWith(List<String> petIds) => GameFloorDefinition(
  id: 'test-floor',
  number: 9,
  englishName: 'Test',
  spanishName: 'Prueba',
  previewAsset: '',
  specialBallArtIds: const [],
  petIds: petIds,
  fenceAsset: floorFenceAsset,
  groundAsset: floorGroundAsset,
);

Future<void> _pumpRow(
  WidgetTester tester,
  HomeSimulation simulation,
  ValueNotifier<Set<String>> working,
) async {
  await tester.runAsync(loadScenarioCatalog);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 360,
            height: HomePetStrip.height,
            child: HomePetStrip(
              simulation: simulation,
              workingCommunityPetIds: working,
              floor: gameFloorById(defaultGameFloorId),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  test('la fila muestra solo las camas de las mascotas del piso', () {
    final simulation = HomeSimulation(Progress());
    addTearDown(simulation.dispose);

    final fruitShop = gameFloorById(defaultGameFloorId);
    final vegetableShop = gameFloorById('farm');

    expect(
      pendingHomeConstructions(simulation, fruitShop),
      hasLength(_petsWithConstructions),
    );
    expect(pendingHomeConstructions(simulation, vegetableShop), isEmpty);

    final single = pendingHomeConstructions(
      simulation,
      _floorWith([whiteRabbitId]),
    );
    expect(single.map((object) => object.petId), [whiteRabbitId]);
  });

  testWidgets('la fila dibuja un emblema circular por cama y se desliza', (
    tester,
  ) async {
    final simulation = HomeSimulation(Progress());
    final working = ValueNotifier<Set<String>>(const {});
    addTearDown(simulation.dispose);
    addTearDown(working.dispose);
    await tester.runAsync(loadScenarioCatalog);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              height: HomePetStrip.height,
              child: HomePetStrip(
                simulation: simulation,
                workingCommunityPetIds: working,
                floor: gameFloorById(defaultGameFloorId),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final emblems = find.byType(ConstructionEmblem);
    expect(emblems, findsNWidgets(_petsWithConstructions));
    // Es un distintivo chico, para no tapar a la mascota.
    expect(
      tester.getSize(emblems.first),
      const Size.square(HomePetStrip.badgeSize),
    );

    // Hay más emblemas que ancho: la fila se desliza.
    final scroll = find.byKey(const ValueKey('home-pet-emblems-scroll'));
    final firstBefore = tester.getTopLeft(emblems.first).dx;
    await tester.drag(scroll, const Offset(-200, 0));
    await tester.pump();
    expect(tester.getTopLeft(emblems.first).dx, lessThan(firstBefore));
  });

  testWidgets('bloqueado: candado y sin porcentaje en el distintivo', (
    tester,
  ) async {
    final progress = Progress();
    // La mascota va a medio camino, pero sin llegar al nivel 1.
    progress.creditHomeConstruction(
      whiteHamsterId,
      whiteHamster.basePixels ~/ 3,
      whiteHamster.basePixels,
    );
    final simulation = HomeSimulation(progress);
    final working = ValueNotifier<Set<String>>(const {});
    addTearDown(simulation.dispose);
    addTearDown(working.dispose);
    expect(simulation.isUnlocked(whiteHamster), isFalse);

    await _pumpRow(tester, simulation, working);

    expect(find.byType(ConstructionEmblem), findsNWidgets(10));
    // Los emblemas de las mascotas también tienen candado: solo cuentan los de
    // las construcciones.
    expect(
      find.descendant(
        of: find.byType(ConstructionEmblem),
        matching: find.byWidgetPredicate(
          (w) => w is GameIcon && w.asset == GameIcon.lock,
        ),
      ),
      findsNWidgets(10),
    );
    expect(find.byIcon(Icons.work_rounded), findsNothing);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets(
    'el diálogo de la construcción usa el mismo progreso que el de mascotas',
    (tester) async {
      final simulation = HomeSimulation(Progress());
      final working = ValueNotifier<Set<String>>(const {});
      addTearDown(simulation.dispose);
      addTearDown(working.dispose);

      await _pumpRow(tester, simulation, working);
      await tester.tap(find.byType(ConstructionEmblem).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final progress = find.byKey(const ValueKey('home-construction-progress'));
      expect(progress, findsOneWidget);
      expect(tester.widget<PixelProgress>(progress).required, isPositive);
      expect(
        tester.getSize(find.byType(FactoryProgressBar)).height,
        PixelProgress.barHeight,
      );
      expect(find.textContaining(' px'), findsOneWidget);
      // Solo la X de la esquina cierra el diálogo.
      expect(find.text('Close'), findsNothing);
      expect(find.byTooltip('Close'), findsOneWidget);
    },
  );

  testWidgets('trabajando: sin icono; mascota ocupada: maletín en el centro', (
    tester,
  ) async {
    final simulation = HomeSimulation(
      DevelopmentProfile.createLaboratoryProgress(),
    );
    final working = ValueNotifier<Set<String>>(const {});
    addTearDown(simulation.dispose);
    addTearDown(working.dispose);

    await _pumpRow(tester, simulation, working);
    expect(
      find.byWidgetPredicate((w) => w is GameIcon && w.asset == GameIcon.lock),
      findsNothing,
    );
    expect(find.byIcon(Icons.work_rounded), findsNothing);

    working.value = {whiteRabbitId};
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => w is GameIcon && w.asset == GameIcon.lock),
      findsNothing,
    );
    final briefcase = find.byIcon(Icons.work_rounded);
    expect(briefcase, findsOneWidget);

    // Mismo lugar que el candado: centrado en el emblema.
    final emblem = find.byKey(ValueKey('home-construction-$whiteRabbitId'));
    expect(
      tester.getCenter(briefcase).dx,
      closeTo(tester.getCenter(emblem).dx, .5),
    );
    expect(
      tester.getCenter(briefcase).dy,
      closeTo(tester.getCenter(emblem).dy, .5),
    );

    working.value = const {};
    await tester.pump();
    expect(find.byIcon(Icons.work_rounded), findsNothing);
  });

  for (final height in [800.0, 640.0]) {
    testWidgets(
      'Mascotas a $height de alto: corral, mascotas, máquina y abajo las bolas',
      (tester) async {
        tester.view
          ..physicalSize = Size(400, height)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final progress = DevelopmentProfile.createLaboratoryProgress();
        final simulation = HomeSimulation(progress)
          ..area = const Size(400, 500)
          ..advance(.1);
        final working = ValueNotifier<Set<String>>(const {});
        addTearDown(simulation.dispose);
        addTearDown(working.dispose);
        await tester.runAsync(loadScenarioCatalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FactoryHome(
                progress,
                active: false,
                floor: gameFloorById(defaultGameFloorId),
                simulation: simulation,
                workingCommunityPetIds: working,
                onGacha: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(() async {
          for (final element in find.byType(Image).evaluate()) {
            await precacheImage((element.widget as Image).image, element);
          }
        });
        await tester.pump();
        expect(tester.takeException(), isNull);

        final frame = tester.getRect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName.contains('/marcos/'),
          ),
        );
        final strip = tester.getRect(find.byType(HomePetStrip));
        final machine = tester.getRect(
          find.byKey(const ValueKey('gacha-machine')).first,
        );
        final balls = tester.getRect(
          find.byKey(const ValueKey('home-fruit-emblems-scroll')),
        );
        expect(strip.top, greaterThanOrEqualTo(frame.bottom - 24));
        expect(machine.top, greaterThanOrEqualTo(strip.bottom));
        expect(balls.top, greaterThanOrEqualTo(machine.bottom - 1));
        expect(balls.bottom, closeTo(height, 8));
        expect(balls.width, 400);

        // La construcción va en la esquina de arriba de su mascota.
        final floor = gameFloorById(defaultGameFloorId);
        for (final pet in floor.pets) {
          final column = find.byKey(ValueKey('home-pet-column-${pet.id}'));
          final petEmblem = find.descendant(
            of: column,
            matching: find.byType(PetEmblem),
          );
          final badge = find.descendant(
            of: column,
            matching: find.byType(ConstructionEmblem),
          );
          expect(petEmblem, findsOneWidget);
          if (badge.evaluate().isEmpty) continue;
          final petRect = tester.getRect(petEmblem);
          final badgeRect = tester.getRect(badge);
          expect(badgeRect.center.dx, greaterThan(petRect.center.dx));
          expect(badgeRect.center.dy, lessThan(petRect.center.dy));
          expect(badgeRect.width, lessThan(petRect.width / 2));
          expect(badgeRect.overlaps(petRect), isTrue);
        }
      },
    );
  }

  test('sin la mascota no avanzan ni ella ni su cama', () {
    final lab = DevelopmentProfile.createLaboratoryProgress();
    final json = Map<String, dynamic>.from(lab.toJson());
    json['homeConstruction'] = {
      for (final pet in homePets)
        pet.id: pet.id == cappuccinoHamsterId ? 0 : pet.basePixels * 10,
    };
    final progress = Progress.fromJson(json, version: SaveStore.currentVersion);
    final simulation = HomeSimulation(progress)..area = const Size(400, 300);
    addTearDown(simulation.dispose);
    final bed = _bedFor(cappuccinoHamsterId);

    expect(simulation.isUnlocked(cappuccinoHamster), isFalse);

    for (var step = 0; step < 100; step++) {
      simulation.advance(.1);
    }

    // Se consigue con boletos: mientras tanto no suma nada.
    expect(progress.homeConstruction(cappuccinoHamsterId), 0);
    expect(simulation.isUnlocked(cappuccinoHamster), isFalse);
    expect(progress.homeObjectConstruction(bed), 0);
  });

  test('una mascota en Comunidad no avanza ni ella ni su cama', () {
    final progress = DevelopmentProfile.createLaboratoryProgress()
      ..floorOrbs['fruit-shop'] = 1;
    final simulation = HomeSimulation(progress)
      ..area = const Size(400, 300)
      ..setWorkingCommunityPetIds({whiteRabbitId});
    addTearDown(simulation.dispose);

    final rabbitBed = homeUnlockableObjects.firstWhere(
      (object) => object.petId == whiteRabbitId,
    );
    final hamsterBed = homeUnlockableObjects.firstWhere(
      (object) => object.petId == whiteHamsterId,
    );
    final rabbitBefore = progress.homeConstruction(whiteRabbitId);
    final hamsterBefore = progress.homeConstruction(whiteHamsterId);

    for (var step = 0; step < 600; step++) {
      simulation.advance(.1);
    }

    // Control: una mascota que sigue en casa sí avanza.
    expect(
      progress.homeConstruction(whiteHamsterId),
      greaterThan(hamsterBefore),
    );
    expect(progress.homeObjectConstruction(hamsterBed.assetId), greaterThan(0));

    expect(progress.homeConstruction(whiteRabbitId), rabbitBefore);
    expect(progress.homeObjectConstruction(rabbitBed.assetId), 0);

    // Al regresar vuelve a construir.
    simulation.setWorkingCommunityPetIds(const {});
    for (var step = 0; step < 600; step++) {
      simulation.advance(.1);
    }
    expect(progress.homeConstruction(whiteRabbitId), greaterThan(rabbitBefore));
    expect(progress.homeObjectConstruction(rabbitBed.assetId), greaterThan(0));
  });
}
