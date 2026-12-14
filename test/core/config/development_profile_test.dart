import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';

void main() {
  test('laboratory profile restores a rich valid progression', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();

    expect(progress.completedArt, progress.artworks.length);
    expect(progress.currentArt, isNull);
    expect(progress.coins, BigInt.from(1000000000000));
    expect(progress.ballCount, greaterThan(50000));
    expect(progress.specialBalls(progress.activeFloor), isNotEmpty);

    for (final pet in homePets) {
      expect(progress.homeConstruction(pet.id), pet.basePixels * 10);
    }
  });
}
