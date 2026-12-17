import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_object_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// Construcciones de prueba: el hámster tiene dos y el conejo una.
const _hamsterFirst = HomeUnlockableObjectDefinition(
  assetId: 'test_hamster_first',
  petId: whiteHamsterId,
  pixels: 10,
);
const _hamsterSecond = HomeUnlockableObjectDefinition(
  assetId: 'test_hamster_second',
  petId: whiteHamsterId,
  pixels: 20,
);
const _rabbitOnly = HomeUnlockableObjectDefinition(
  assetId: 'test_rabbit_only',
  petId: whiteRabbitId,
  pixels: 10,
);

Progress _progressWithHamsterAt1() {
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(1, whiteHamster.basePixels),
    whiteHamster.basePixels,
  );
  return progress;
}

HomeSimulation _simulation(
  Progress progress,
  List<HomeUnlockableObjectDefinition> objects,
) => HomeSimulation(progress, objects: objects);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el catálogo real es coherente', () async {
    await loadScenarioCatalog();
    final ids = <String>{};

    for (final object in homeUnlockableObjects) {
      expect(ids.add(object.assetId), isTrue, reason: 'repetido');
      expect(object.pet, isNotNull, reason: '${object.assetId} sin mascota');
      expect(object.requiredPixels, greaterThan(0), reason: object.assetId);
      expect(object.constructionWidth, greaterThan(0), reason: object.assetId);
      expect(object.constructionHeight, greaterThan(0), reason: object.assetId);
      final asset = scenarioAssetById(object.assetId);
      expect(asset?.path, isNotNull, reason: '${object.assetId} sin imagen');
    }
  });

  test('por defecto una construcción mide lo mismo que su mascota', () {
    for (final object in homeUnlockableObjects) {
      final pet = object.pet!;
      expect(object.requiredPixels, pet.basePixels);
      expect(object.constructionWidth, pet.constructionWidth);
      expect(object.constructionHeight, pet.constructionHeight);
    }
  });

  test('cada construcción puede tener su propio tamaño', () {
    expect(_hamsterFirst.requiredPixels, 10);
    expect(_hamsterSecond.requiredPixels, 20);
  });

  group('una mascota construye solo lo suyo, de a una', () {
    test('sus px/s no se multiplican por tener varias construcciones', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond]);
      addTearDown(home.dispose);

      // 0.5 px/s durante 40 s = 20 px en total, repartidos en orden.
      for (var i = 0; i < 400; i++) {
        home.advance(.1);
      }

      final first = progress.homeObjectConstruction(_hamsterFirst.assetId);
      final second = progress.homeObjectConstruction(_hamsterSecond.assetId);
      expect(first, 10);
      expect(second, inInclusiveRange(9, 10));
      expect(first + second, lessThanOrEqualTo(20));
    });

    test('empieza por la primera y la segunda espera', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond]);
      addTearDown(home.dispose);

      for (var i = 0; i < 100; i++) {
        home.advance(.1); // 10 s → 5 px
      }

      expect(progress.homeObjectConstruction(_hamsterFirst.assetId), 5);
      expect(progress.homeObjectConstruction(_hamsterSecond.assetId), 0);
      expect(home.currentConstructionOf(whiteHamster), _hamsterFirst);
    });

    test('lo que sobra al terminar una pasa a la siguiente', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond])
        ..constructionMultiplier = 1;
      addTearDown(home.dispose);

      home.advance(30); // 15 px de una sola vez

      expect(progress.homeObjectConstruction(_hamsterFirst.assetId), 10);
      expect(progress.homeObjectConstruction(_hamsterSecond.assetId), 5);
      expect(home.isHomeObjectUnlocked(_hamsterFirst.assetId), isTrue);
      expect(home.isHomeObjectUnlocked(_hamsterSecond.assetId), isFalse);
      expect(home.currentConstructionOf(whiteHamster), _hamsterSecond);
    });

    test('cada construcción se desbloquea una sola vez', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond]);
      addTearDown(home.dispose);
      var unlocks = 0;
      home.unlockedHomeObjects.addListener(() => unlocks++);

      home.advance(100); // sobra: 50 px para 30 px de obras

      expect(unlocks, 2);
      expect(home.isHomeObjectUnlocked(_hamsterFirst.assetId), isTrue);
      expect(home.isHomeObjectUnlocked(_hamsterSecond.assetId), isTrue);
      expect(home.currentConstructionOf(whiteHamster), isNull);
      expect(home.hasConstructionUnderway, isFalse);
    });

    test('el boost multiplica la producción de la mascota, no cada obra', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond])
        ..constructionMultiplier = 2;
      addTearDown(home.dispose);

      home.advance(15); // 0.5 × 2 × 15 = 15 px

      final total =
          progress.homeObjectConstruction(_hamsterFirst.assetId) +
          progress.homeObjectConstruction(_hamsterSecond.assetId);
      expect(total, 15);
    });

    test('otra mascota no construye las obras ajenas', () {
      // El conejo no está desbloqueado: su obra no avanza por más que el
      // hámster trabaje.
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _rabbitOnly]);
      addTearDown(home.dispose);

      home.advance(100);

      expect(progress.homeObjectConstruction(_hamsterFirst.assetId), 10);
      expect(progress.homeObjectConstruction(_rabbitOnly.assetId), 0);
    });

    test('cada mascota construye la suya al mismo tiempo', () {
      final progress = _progressWithHamsterAt1();
      progress.creditHomeConstruction(
        whiteRabbitId,
        PetBalance.cumulativePixels(1, whiteRabbit.basePixels),
        whiteRabbit.basePixels,
      );
      final home = _simulation(progress, [_hamsterFirst, _rabbitOnly]);
      addTearDown(home.dispose);

      home.advance(10); // 5 px cada una

      expect(progress.homeObjectConstruction(_hamsterFirst.assetId), 5);
      expect(progress.homeObjectConstruction(_rabbitOnly.assetId), 5);
    });

    test('una mascota en Comunidad pausa todas sus construcciones', () {
      final progress = _progressWithHamsterAt1();
      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond])
        ..setWorkingCommunityPetIds({whiteHamsterId});
      addTearDown(home.dispose);

      home.advance(100);

      expect(progress.homeObjectConstruction(_hamsterFirst.assetId), 0);
      expect(progress.homeObjectConstruction(_hamsterSecond.assetId), 0);
      expect(home.hasConstructionUnderway, isFalse);
    });

    test('al cargar, las obras terminadas siguen desbloqueadas', () {
      final progress = _progressWithHamsterAt1();
      progress.creditHomeObjectConstruction(
        _hamsterFirst.assetId,
        10,
        _hamsterFirst.requiredPixels,
      );

      final home = _simulation(progress, [_hamsterFirst, _hamsterSecond]);
      addTearDown(home.dispose);

      expect(home.isHomeObjectUnlocked(_hamsterFirst.assetId), isTrue);
      expect(home.isHomeObjectUnlocked(_hamsterSecond.assetId), isFalse);
      // Retoma por la que falta.
      expect(home.currentConstructionOf(whiteHamster), _hamsterSecond);
    });
  });
}
