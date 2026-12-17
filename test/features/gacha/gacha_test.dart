import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';

void main() {
  test('sin boletos no sale nada', () {
    expect(Progress().openTicket(math.Random(1)), isNull);
  });

  test('el primer boleto da el hámster blanco, sin estrellas', () {
    final progress = Progress()..gachaTickets = 1;

    final pull = progress.openTicket(math.Random(1))!;

    expect(pull.pet, same(whiteHamster));
    expect(pull.isNew, isTrue);
    expect(progress.ownsPet(whiteHamster), isTrue);
    expect(progress.petStars(whiteHamster), 0);
    expect(progress.gachaTickets, 0);
  });

  test('una mascota ya conseguida empieza sin estrellas ni extra', () {
    final progress = Progress()
      ..creditHomeConstruction(
        whiteHamster.id,
        whiteHamster.basePixels,
        whiteHamster.basePixels,
      );

    expect(progress.petStars(whiteHamster), 0);
    expect(progress.petStarBonus(whiteHamster), 1);
    expect(progress.petStarBonus(cappuccinoHamster), 1);
  });

  test('cada estrella llega en los mismos pedazos y la mítica no sale con una', () {
    for (final pet in homePets) {
      final perStar = GachaBalance.shardsFor(pet);
      final extra = GachaBalance.unlockShards(pet);
      int starsWith(int shards) =>
          (Progress()..petShards[pet.id] = shards).petStars(pet);

      expect(starsWith(1), 0, reason: pet.id);
      expect(starsWith(perStar + extra), 1, reason: pet.id);
      expect(starsWith(GachaBalance.maxShards(pet)), 5, reason: pet.id);
    }
  });

  test('los pedazos sueltos de antes ya dan la mascota', () {
    final progress = Progress()..petShards[cappuccinoHamster.id] = 2;

    progress.unlockPetsWithShards();

    expect(progress.ownsPet(cappuccinoHamster), isTrue);
    expect(progress.petStars(cappuccinoHamster), 0);
    expect(progress.ownsPet(whiteHamster), isFalse);
  });

  test('cada boleto da un pedazo y al máximo ya no se gasta', () {
    // Con la VIP ya regalada, todas salen en la máquina.
    final progress = Progress()
      ..gachaTickets = 500
      ..unlockVipPet();
    final random = math.Random(7);

    while (progress.openTicket(random) != null) {}

    for (final pet in homePets) {
      expect(progress.petStars(pet), GachaBalance.maxStars, reason: pet.id);
      expect(progress.ownsPet(pet), isTrue, reason: pet.id);
    }
    expect(progress.gachaTickets, greaterThan(0));
  });

  test('pedazos y boletos usados se guardan', () {
    final progress = Progress()..gachaTickets = 3;
    final random = math.Random(3);
    progress.openTicket(random);
    progress.openTicket(random);

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );

    expect(restored.petShards, progress.petShards);
    expect(restored.gachaTickets, 1);
  });
}
