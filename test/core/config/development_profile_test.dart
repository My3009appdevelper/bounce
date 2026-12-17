import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';

void main() {
  test('laboratory profile restores a rich valid progression', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();

    // La Granja pide cosechar: el laboratorio solo completa la Frutería.
    expect(
      progress.completedArt,
      progress.catalog.floors.first.products.length,
    );
    expect(progress.currentArt, isNull);
    expect(progress.coins, BigInt.from(1000000000000));
    expect(progress.ballCount, greaterThan(50000));
    expect(progress.specialBalls(progress.activeFloor), isNotEmpty);

    for (final pet in homePets) {
      expect(progress.homeConstruction(pet.id), pet.basePixels * 10);
    }
  });

  test('unlocked laboratory opens every floor, pet and orb', () {
    final made = DevelopmentProfile.createUnlockedLaboratoryProgress();
    // Tal como queda al volver a abrir el juego.
    final progress = Progress.fromJson(
      made.toJson(),
      version: SaveStore.currentVersion,
    );

    expect(progress.arenaLevel, progress.catalog.floors.length);
    expect(homePets.where((pet) => !progress.ownsPet(pet)), isEmpty);
    for (final floor in progress.catalog.floors) {
      expect(progress.floorOrbs[floor.id], OrbBalance.copiesPerTier.first);
    }
    expect(progress.gachaTickets, 9999);
  });
}
