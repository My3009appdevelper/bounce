import 'dart:ui';

import 'package:bounce_ball/features/boosts/domain/boost_balance.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/home/domain/home_object_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:flutter_test/flutter_test.dart';

String _bed(PetDefinition pet) => homeUnlockableObjects
    .firstWhere((object) => object.petId == pet.id)
    .assetId;

/// Progreso con el hámster en [level]; sin otras mascotas ni bolas aportando.
Progress _progressWithHamsterAt(int level) {
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(level, whiteHamster.basePixels),
    whiteHamster.basePixels,
  );
  return progress;
}

HomeSimulation _simulation(Progress progress) => HomeSimulation(progress);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la cama avanza con los px/s del nivel de su mascota, sin bolas', () {
    final progress = _progressWithHamsterAt(1);
    // Sin área no hay rebotes de bolas especiales: solo trabaja la mascota.
    final simulation = _simulation(progress);
    addTearDown(simulation.dispose);
    expect(simulation.isUnlocked(whiteHamster), isTrue);

    for (var i = 0; i < 1000; i++) {
      simulation.advance(.1); // 100 s
    }

    // Nivel 1: 0.50 px/s × 100 s.
    expect(progress.homeObjectConstruction(_bed(whiteHamster)), 50);
  });

  test('una mascota de más nivel construye más rápido', () {
    int bedAfter(int level) {
      final progress = _progressWithHamsterAt(level);
      final simulation = _simulation(progress);
      for (var i = 0; i < 1000; i++) {
        simulation.advance(.1);
      }
      simulation.dispose();
      return progress.homeObjectConstruction(_bed(whiteHamster));
    }

    final level1 = bedAfter(1);
    final level20 = bedAfter(20);

    expect(level20, greaterThan(level1));
    expect(level20, (PetBalance.rateForLevel(20) * 100).floor());
  });

  test('las bolas especiales no aportan a la cama', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = _simulation(progress)..area = const Size(400, 300);
    addTearDown(simulation.dispose);
    final levelBefore = progress.homeConstruction(whiteHamsterId);

    for (var i = 0; i < 1000; i++) {
      simulation.advance(.1);
    }

    // Las bolas sí subieron el nivel de la mascota (si hay bolas), pero la cama
    // lleva solo lo que la mascota produjo: 100 s a su tarifa actual, y como
    // máximo la del nivel que alcanzó.
    final rate = PetBalance.rateForLevel(
      whiteHamster.levelAt(progress.homeConstruction(whiteHamsterId)),
    );
    expect(
      progress.homeConstruction(whiteHamsterId),
      greaterThanOrEqualTo(levelBefore),
    );
    expect(
      progress.homeObjectConstruction(_bed(whiteHamster)),
      lessThanOrEqualTo((rate * 100).ceil()),
    );
  });

  test('una mascota bloqueada o en Comunidad no construye', () {
    final progress = _progressWithHamsterAt(1);
    // El conejo no tiene nivel 1 todavía.
    final simulation = _simulation(progress)
      ..setWorkingCommunityPetIds({whiteHamsterId});
    addTearDown(simulation.dispose);

    for (var i = 0; i < 600; i++) {
      simulation.advance(.1);
    }
    expect(progress.homeObjectConstruction(_bed(whiteHamster)), 0);
    expect(progress.homeObjectConstruction(_bed(whiteRabbit)), 0);

    // Al regresar, el hámster vuelve a construir.
    simulation.setWorkingCommunityPetIds(const {});
    for (var i = 0; i < 600; i++) {
      simulation.advance(.1);
    }
    expect(progress.homeObjectConstruction(_bed(whiteHamster)), 30);
    expect(progress.homeObjectConstruction(_bed(whiteRabbit)), 0);
  });

  test('la cama se completa y se desbloquea al llegar a su total', () {
    final progress = _progressWithHamsterAt(1);
    progress.creditHomeObjectConstruction(
      _bed(whiteHamster),
      whiteHamster.basePixels - 10,
      whiteHamster.basePixels,
    );
    final simulation = _simulation(progress);
    addTearDown(simulation.dispose);
    expect(simulation.isHomeObjectUnlocked(_bed(whiteHamster)), isFalse);

    for (var i = 0; i < 400; i++) {
      simulation.advance(.1);
    }

    expect(
      progress.homeObjectConstruction(_bed(whiteHamster)),
      whiteHamster.basePixels,
    );
    expect(simulation.isHomeObjectUnlocked(_bed(whiteHamster)), isTrue);
  });

  test('los píxeles no enteros se acumulan sin perderse', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = _simulation(progress);
    addTearDown(simulation.dispose);

    // 0.5 px/s en pasos de 1/60 s: ningún paso suma un píxel entero. El
    // error de punto flotante puede dejar el último píxel para el siguiente
    // paso, pero no se pierde nada.
    for (var i = 0; i < 6000; i++) {
      simulation.advance(1 / 60);
    }

    expect(
      progress.homeObjectConstruction(_bed(whiteHamster)),
      inInclusiveRange(49, 50),
    );
  });

  test('el tiempo de las bolas y el del trabajo son independientes', () {
    final progress = _progressWithHamsterAt(1);
    final simulation = _simulation(progress);
    addTearDown(simulation.dispose);

    // Bolas al doble de velocidad, pero la mascota trabaja en tiempo real.
    for (var i = 0; i < 1000; i++) {
      simulation.advance(.2, workSeconds: .1);
    }

    expect(progress.homeObjectConstruction(_bed(whiteHamster)), 50);
  });

  test('la superproducción no acelera las camas', () {
    int bedWith({required bool boosted}) {
      final progress = _progressWithHamsterAt(1);
      if (boosted) {
        progress.boostState = {
          'active': {'superProduction': BoostBalance.duration},
        };
      }
      final game = FactoryGame(progress, onEconomyChanged: () {});
      for (var i = 0; i < 400; i++) {
        game.update(.1); // 40 s de juego
      }
      return progress.homeObjectConstruction(_bed(whiteHamster));
    }

    expect(bedWith(boosted: true), bedWith(boosted: false));
    expect(bedWith(boosted: false), 20);
  });
}
