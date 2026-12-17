import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/materials/domain/home_material.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:bounce_ball/features/missions/presentation/new_harvest.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:bounce_ball/shared/artwork/pixel_art.dart';
import 'package:flutter_test/flutter_test.dart';

/// Una fábrica avanzada con todas las misiones reclamadas.
Progress _finished() {
  final progress = DevelopmentProfile.createLaboratoryProgress()
    ..coins = BigInt.from(10).pow(30);
  final floor = progress.activeFloor;
  progress.missionClaims[floor.id] = missionsFor(floor.id).length;
  progress.upgradeTruckArrival(floor);
  progress.addMaterial(HomeMaterial.diamante, 7);
  return progress;
}

Map<String, dynamic> _emptyHome() => {
  'selected_id': HomeLayoutRepository.layoutId(0),
  'layouts': [
    for (var index = 0; index < HomeLayoutRepository.layoutCount; index++)
      ScenarioDefinition(
        id: HomeLayoutRepository.layoutId(index),
        name: 'Home ${index + 1}',
        backgroundColor: '#87A85C',
        groundAsset: 'assets/images/grass.webp',
        seed: index + 1,
        objects: const [],
        worldSize: homeLayoutWorldSize,
      ).toJson(),
  ],
};

void main() {
  test('solo se puede con todas las misiones reclamadas', () {
    final progress = Progress();
    final floor = progress.activeFloor;
    expect(progress.canStartNewHarvest(floor), isFalse);
    expect(progress.startNewHarvest(floor), isFalse);
    expect(progress.harvests, 0);
  });

  test('reinicia la fábrica y deja mascotas, materiales y boletos', () {
    final progress = _finished();
    final floor = progress.activeFloor;
    final tickets = progress.availableTickets;
    final hamster = progress.homeConstruction(whiteHamster.id);
    final earned = progress.earned;

    expect(progress.startNewHarvest(floor), isTrue);

    final fresh = Progress();
    expect(progress.coins, BigInt.zero);
    expect(progress.completedArt, 0);
    expect(progress.ballCount, fresh.ballCount);
    expect(progress.fruitStands, hasLength(1));
    expect(progress.currentArt, fresh.currentArt);
    expect(progress.truckArrivalUnlocked(floor), isFalse);
    expect(progress.missionsClaimed(floor), 0);
    expect(progress.homeConstruction(whiteHamster.id), hamster);
    expect(progress.diamonds, 7);
    expect(progress.availableTickets, tickets);
    expect(progress.earned, earned);
    expect(progress.harvests, 1);
  });

  test('el bono se escribe sin decimales de más', () {
    expect([3.0, 4.5, 9.0].map(harvestBonusText), ['x3', 'x4.5', 'x9']);
  });

  test('el bono entra en el oro y en los píxeles', () {
    final progress = Progress();
    final base = progress.rewardAt(progress.currentStand);

    progress.harvests = 1;
    expect(progress.rewardAt(progress.currentStand), base * BigInt.from(3));
    final stand = progress.currentStand;
    for (var i = 0; i < 4; i++) {
      progress.creditBounce(stand.art.mainPigment, stand: stand);
    }
    expect(progress.paintedCells(stand.art), 12);

    // La segunda abre otro piso más: x9.
    progress.harvests = 2;
    expect(progress.rewardAt(stand), base * BigInt.from(9));
  });

  test('la Granja se abre al completar las frutas tras cosechar', () {
    final floors = defaultFloorCatalog.floors;
    final fruits = {for (final art in floors.first.products) art.id};

    expect(defaultFloorCatalog.nextProduct(fruits), isNull);
    expect(
      defaultFloorCatalog.nextProduct(fruits, harvests: 1),
      farmArtwork.first,
    );
  });

  test('el piso nuevo empieza sin bono', () {
    final progress = Progress()..harvests = 1;

    expect(progress.harvestMultiplier(defaultFloorCatalog.floors.first), 3);
    expect(progress.harvestMultiplier(defaultFloorCatalog.floors.last), 1);
  });

  test('cosechar triplica el oro de los pisos que quedan abajo', () {
    final before = Progress();
    final after = Progress()..harvests = 1;

    expect(
      after.rewardAt(after.currentStand),
      before.rewardAt(before.currentStand) * BigInt.from(3),
    );
  });

  test('sin piso nuevo, cada cosecha suma medio a lo que ya se tiene', () {
    final floors = defaultFloorCatalog.floors;
    final progress = Progress()..harvests = floors.length;

    // Los 10 pisos ya están: 3 por cada uno de los 9 de encima, y medio más.
    expect(progress.harvestMultiplier(floors.first), 19683 * 1.5);
    expect(progress.harvestMultiplier(floors.last), 1.5);
  });

  test('tras la primera cosecha, la siguiente se hace desde la Granja', () {
    final progress = _finished();
    final fruits = progress.activeFloor;
    progress.startNewHarvest(fruits);
    progress.missionClaims[fruits.id] = replayMissions.length;

    expect(progress.canStartNewHarvest(fruits), isFalse);
    expect(progress.topFloor.id, 'farm');
  });

  test('un piso ya recorrido solo da oro y no tiene candados', () {
    final progress = _finished();
    final fruits = progress.activeFloor;
    progress.startNewHarvest(fruits);

    expect(progress.missionsAt(fruits), replayMissions);
    expect(
      replayMissions.every((m) => m.scaledGold && !m.ticket && m.diamonds == 0),
      isTrue,
    );
    expect(progress.missionLocking(fruits, MarketOrderKind.truck), isNull);
  });

  test('el piso nuevo trae sus premios', () {
    final progress = Progress()..harvests = 1;
    final farm = progress.catalog.floors[1];
    final missions = progress.missionsAt(farm);

    expect(missions, farmMissions);
    expect(missions.where((m) => m.ticket), hasLength(5));
    // Tras la primera cosecha los autos ya no piden misión.
    expect(progress.missionLocking(farm, MarketOrderKind.truck), isNull);
    expect(
      Progress().missionsAt(progress.catalog.floors.first),
      fruitShopMissions,
    );
  });

  test('solo los productos de pisos nuevos dan boletos', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    expect(progress.fruitTickets, 5);

    progress.harvests = 1;

    expect(progress.completedFruits, 0);
    expect(progress.fruitTickets, 0);
  });

  test('la cosecha sobrevive a guardar y cargar', () {
    final progress = _finished()..floorOrbs['fruit-shop'] = 2;
    progress.startNewHarvest(progress.activeFloor);

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );

    expect(restored.harvests, 1);

    final cloud = PlayerSaveSnapshot.fromJson(
      PlayerSaveSnapshot.capture(
        progress: progress,
        homeState: _emptyHome(),
      ).toJson(),
    ).restoreProgress();
    expect(cloud.harvests, 1);
    expect(cloud.floorOrbs, {'fruit-shop': 2});
  });
}
