import 'dart:math';

import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/materials/domain/home_material.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:flutter_test/flutter_test.dart';

Progress _progressWithHamsterAt(int level) {
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(level, whiteHamster.basePixels),
    whiteHamster.basePixels,
  );
  return progress;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada mascota tiene rareza y da diamantes', () {
    for (final pet in homePets) {
      expect(MaterialBalance.rarityOf(pet.id), isNotNull, reason: pet.id);
      expect(MaterialBalance.materialOf(pet.id), HomeMaterial.diamante);
    }
  });

  test('la tabla coincide con los rangos definidos', () {
    final first = MaterialBalance.secondsRange(PetRarity.common, 1);
    expect((first.min, first.max), (12, 15));
    final top = MaterialBalance.secondsRange(PetRarity.mythic, 50);
    expect((top.min, top.max), (55, 60));
    // El tope no cambia pasando el nivel 50.
    final beyond = MaterialBalance.secondsRange(PetRarity.mythic, 500);
    expect((beyond.min, beyond.max), (55, 60));

    final amount1 = MaterialBalance.amountRange(1);
    expect((amount1.min, amount1.max), (1, 2));
    final amount50 = MaterialBalance.amountRange(50);
    expect((amount50.min, amount50.max), (13, 15));
  });

  test('cada suelta cae dentro de sus rangos', () {
    final random = Random(7);
    for (final rarity in PetRarity.values) {
      for (final level in [1, 10, 25, 50, 80]) {
        final amount = MaterialBalance.amountRange(level);
        final seconds = MaterialBalance.secondsRange(rarity, level);
        for (var i = 0; i < 50; i++) {
          final drop = MaterialBalance.rollDrop(rarity, level, random);
          expect(drop.amount, inInclusiveRange(amount.min, amount.max));
          expect(
            drop.nextInSeconds,
            inInclusiveRange(seconds.min, seconds.max),
          );
        }
      }
    }
  });

  test(
    'la mascota muestra un globito y el diamante no cuenta hasta recogerlo',
    () {
      final progress = _progressWithHamsterAt(1);
      final simulation = HomeSimulation(progress, random: Random(1), goldChance: 0);
      addTearDown(simulation.dispose);
      expect(simulation.materialBubbles.value, isEmpty);

      for (var i = 0; i < 1200; i++) {
        simulation.advance(.1); // 120 s: de sobra para el primer globito
      }

      expect(simulation.materialBubbles.value, {
        whiteHamsterId: HomeMaterial.diamante,
      });
      // Sin recoger no entra al contador.
      expect(progress.diamonds, 0);

      final waiting = progress.pendingMaterial(whiteHamsterId)!;
      // 1 o 2 del nivel 1, con el 25% de su primera estrella.
      expect(waiting.amount, inInclusiveRange(1, 3));

      // Esperar más no acumula: sigue habiendo un solo globito, con lo mismo.
      for (var i = 0; i < 1200; i++) {
        simulation.advance(.1);
      }
      expect(progress.pendingMaterial(whiteHamsterId)!.amount, waiting.amount);
      expect(progress.diamonds, 0);

      // Al recogerlo entra al contador y el globito desaparece.
      expect(simulation.collectMaterial(whiteHamsterId), isTrue);
      expect(progress.diamonds, waiting.amount);
      expect(simulation.materialBubbles.value, isEmpty);
      expect(simulation.collectMaterial(whiteHamsterId), isFalse);

      // Y empieza a preparar el siguiente (nivel 1, común: 12-15 s).
      for (var i = 0; i < 100; i++) {
        simulation.advance(.1); // 10 s: todavía no
      }
      expect(simulation.materialBubbles.value, isEmpty);
      for (var i = 0; i < 100; i++) {
        simulation.advance(.1); // 20 s en total: ya
      }
      expect(simulation.materialBubbles.value.keys, [whiteHamsterId]);
    },
  );

  test('1 de cada 5 globitos trae oro, por el valor de una bola', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = HomeSimulation(progress, random: Random(5));
    addTearDown(simulation.dispose);
    var gold = 0, diamonds = 0;
    for (var i = 0; i < 2000; i++) {
      simulation.advance(20); // más que lo que tarda un común
      final pending = progress.pendingMaterial(whiteHamsterId)!;
      final coins = progress.coins;
      final value = progress.bubbleGold;
      expect(simulation.collectMaterial(whiteHamsterId), isTrue);
      if (pending.material == HomeMaterial.oro) {
        gold++;
        expect(progress.coins, coins + value);
      } else {
        diamonds += pending.amount;
        expect(progress.coins, coins);
      }
    }
    expect(gold, inInclusiveRange(320, 480));
    expect(progress.diamonds, diamonds);
  });

  test('una mascota que trabaja en Comunidad no muestra globito', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = HomeSimulation(progress, random: Random(1), goldChance: 0);
    addTearDown(simulation.dispose);
    simulation.setWorkingCommunityPetIds({whiteHamsterId});

    for (var i = 0; i < 1200; i++) {
      simulation.advance(.1);
    }

    expect(simulation.materialBubbles.value, isEmpty);
    expect(progress.pendingMaterial(whiteHamsterId), isNull);
  });

  test('el globito pendiente se conserva al guardar y restaurar', () {
    final progress = _progressWithHamsterAt(1)
      ..setPendingMaterial(
        whiteHamsterId,
        const PendingMaterial(HomeMaterial.diamante, 2),
      );

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
      catalog: progress.catalog,
    );
    final simulation = HomeSimulation(restored);
    addTearDown(simulation.dispose);

    expect(restored.pendingMaterial(whiteHamsterId)!.amount, 2);
    expect(simulation.materialBubbles.value, {
      whiteHamsterId: HomeMaterial.diamante,
    });
  });

  test('un objeto colocado suelta 100 diamantes al tocar su globito', () {
    const objectId = 'ramas_tronco_hueco';
    final progress = _progressWithHamsterAt(1)
      ..creditHomeObjectConstruction(
        objectId,
        whiteHamster.basePixels,
        whiteHamster.basePixels,
      );
    final simulation = HomeSimulation(progress, random: Random(1), goldChance: 0);
    addTearDown(simulation.dispose);
    expect(simulation.isHomeObjectUnlocked(objectId), isTrue);

    // Desbloqueado pero sin colocar: no produce.
    for (var i = 0; i < 1000; i++) {
      simulation.advance(.1); // 100 s
    }
    expect(simulation.materialBubbles.value.containsKey(objectId), isFalse);
    expect(progress.pendingMaterial(objectId), isNull);

    // Colocado: tras su tiempo (60-90 s) aparece el globito.
    simulation.setPlacedMaterialObjects({objectId});
    for (var i = 0; i < 1000; i++) {
      simulation.advance(.1);
    }
    expect(simulation.materialBubbles.value[objectId], HomeMaterial.diamante);
    expect(progress.pendingMaterial(objectId)!.amount, 100);

    final before = progress.diamonds;
    expect(simulation.collectMaterial(objectId), isTrue);
    expect(progress.diamonds, before + 100);
    expect(simulation.materialBubbles.value.containsKey(objectId), isFalse);

    // Si lo quitan de Home, deja de producir y su globito se oculta.
    for (var i = 0; i < 1000; i++) {
      simulation.advance(.1);
    }
    expect(simulation.materialBubbles.value.containsKey(objectId), isTrue);
    simulation.setPlacedMaterialObjects(const {});
    expect(simulation.materialBubbles.value.containsKey(objectId), isFalse);
    expect(simulation.collectMaterial(objectId), isFalse);
  });

  test('el tiempo que falta para el siguiente globito se conserva', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = HomeSimulation(progress, random: Random(3));
    addTearDown(simulation.dispose);

    simulation.advance(5); // 5 s de una cuenta de 12-15 s
    final remaining = progress.materialTimer(whiteHamsterId)!;
    expect(remaining, inInclusiveRange(7, 10));

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
      catalog: progress.catalog,
    );
    expect(restored.materialTimer(whiteHamsterId), closeTo(remaining, .06));
  });

  test('los materiales viejos pasan a ser diamantes, uno por uno', () {
    final progress = Progress()..addMaterial(HomeMaterial.diamante, 2);
    final data = progress.toJson()
      ..['materials'] = {'ramas': 250, 'mineral': 80, 'diamante': 2};

    final restored = Progress.fromJson(
      data,
      version: SaveStore.currentVersion,
      catalog: progress.catalog,
    );
    expect(restored.diamonds, 332);

    // Ya convertidos, guardar y volver a abrir no vuelve a sumar.
    final again = Progress.fromJson(
      restored.toJson(),
      version: SaveStore.currentVersion,
      catalog: progress.catalog,
    );
    expect(again.diamonds, 332);
  });
}
