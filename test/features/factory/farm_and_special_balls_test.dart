import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:flutter_test/flutter_test.dart';

/// Frutería completa, con una bola especial por fruta, y lista para cosechar.
Progress _ready() {
  final progress = Progress();
  while (progress.currentArt != null) {
    _finishCurrent(progress);
  }
  final floor = progress.activeFloor;
  progress.missionClaims[floor.id] = missionsFor(floor.id).length;
  return progress;
}

void _finishCurrent(Progress progress) {
  final art = progress.currentArt!;
  while (!progress.isArtworkComplete(art)) {
    progress.creditAwayBounces(progress.currentStand, 100);
  }
}

void main() {
  test('la Granja sigue la escalera: es la fruta 16 en adelante', () {
    final progress = Progress()..harvests = 1;
    final farm = progress.catalog.floors[1];

    expect(progress.catalog.tierOf(farm.products.first), 15);
    expect(
      [for (final art in farm.products) art.canvasCells],
      [for (var i = 0; i < 15; i++) (36 + 12 * i) * (36 + 12 * i)],
    );

    while (progress.activeFloor != farm) {
      _finishCurrent(progress);
    }
    final jackfruit = progress.fruitStands[14];
    final wheat = progress.currentStand;
    expect(
      progress.price(Upgrade.ball, stand: wheat),
      greaterThan(progress.price(Upgrade.ball, stand: jackfruit)),
    );
    // Los vehículos del piso suben con la ganancia (1.15^15).
    expect(
      progress.queueUpgradePrice(farm) ~/
          progress.queueUpgradePrice(progress.catalog.floors.first),
      BigInt.from(8),
    );
  });

  test('las bolas especiales se quedan y suben al volver a completar', () {
    final progress = _ready();
    final blueberry = progress.artworks.first;
    final jackfruit = progress.catalog.floors.first.products.last;
    expect(progress.specialUnitsOf(blueberry), 1);

    expect(progress.startNewHarvest(progress.activeFloor), isTrue);

    expect(progress.specialUnitsOf(blueberry), 1);
    expect(progress.specialUnitsOf(jackfruit), 1);
    expect(
      HomeSimulation(progress).availableBalls().map((ball) => ball.art!.id),
      containsAll([blueberry.id, jackfruit.id]),
    );

    _finishCurrent(progress);

    expect(progress.specialUnitsOf(blueberry), 2);
    final ball = HomeSimulation(
      progress,
    ).availableBalls().firstWhere((ball) => ball.art == blueberry);
    expect(ball.level, 2);
  });

  test('las bolas guardadas sobreviven a guardar y cargar', () {
    final progress = _ready()..startNewHarvest(Progress().activeFloor);
    final blueberry = progress.artworks.first;

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );

    expect(restored.specialUnitsOf(blueberry), progress.specialUnitsOf(blueberry));
  });

  test('una partida cosechada antes recupera las bolas de la Frutería', () {
    final progress = Progress()..harvests = 2;
    final json = progress.toJson();

    final restored = Progress.fromJson(json, version: SaveStore.currentVersion);

    final floors = restored.catalog.floors;
    expect(restored.specialUnitsOf(floors[0].products.last), 2);
    expect(restored.specialUnitsOf(floors[1].products.last), 1);
  });
}
