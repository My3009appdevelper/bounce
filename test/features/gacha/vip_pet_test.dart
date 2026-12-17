import 'dart:math' as math;

import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// Todas las demás ya con sus estrellas: solo podría salir Memori.
Progress _allOthersMaxed() {
  final progress = Progress()..gachaTickets = 5;
  for (final pet in homePets) {
    if (pet.vip) continue;
    progress.petShards[pet.id] = GachaBalance.maxShards(pet);
  }
  progress.unlockPetsWithShards();
  return progress;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Memori es la única mascota VIP', () {
    expect(homePets.where((pet) => pet.vip), [memori]);
  });

  test('sin tenerla, Memori no sale en los boletos', () {
    final progress = _allOthersMaxed();

    expect(progress.openTicket(math.Random(1)), isNull);
    expect(progress.gachaTickets, 5);
    expect(progress.ownsPet(memori), isFalse);
  });

  test('se regala una sola vez y entonces sus piezas salen en boletos', () {
    final progress = _allOthersMaxed();

    expect(progress.unlockVipPet(), isTrue);
    expect(progress.ownsPet(memori), isTrue);
    expect(progress.petStars(memori), 0);
    expect(progress.unlockVipPet(), isFalse);

    final pull = progress.openTicket(math.Random(1))!;
    expect(pull.pet, memori);
    expect(pull.isNew, isFalse);
    expect(progress.petStars(memori), 1);
  });

  test('al regalarla, Home se entera para celebrarla', () {
    final home = HomeSimulation(Progress());

    expect(home.grantVipPet(), isTrue);
    expect(home.isUnlocked(memori), isTrue);
    expect(home.unlockedPets.value, 1);
    expect(home.grantVipPet(), isFalse);
  });
}
