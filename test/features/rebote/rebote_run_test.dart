@Skip('Defense está en pausa')
library;

import 'dart:math' as math;

import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/rebote/domain/rebote_run.dart';
import 'package:bounce_ball/features/rebote/domain/rebote_scenario.dart';
import 'package:bounce_ball/shared/artwork/pixel_art.dart';
import 'package:flutter_test/flutter_test.dart';

ReboteFruit _fruit(
  String id, [
  int level = 1,
  ReboteBlock block = ReboteBlock.fruitShop,
]) => ReboteFruit(PixelArt(id, id, id, const ['A']), level, block);

ReboteRun _twoFloors({ReboteUpgrades upgrades = const ReboteUpgrades()}) =>
    _run(
      fruits: [_fruit('a'), _fruit('b', 1, ReboteBlock.farm), _fruit('c')],
      upgrades: upgrades,
    );

ReboteBall _ballOf(ReboteRun run, ReboteBlock block) =>
    run.balls.firstWhere((ball) => ball.fruit.block == block);

/// Le da la carta a la corrida, como si hubiera salido.
void _take(ReboteRun run, ReboteCardKind kind, ReboteBlock block) {
  run
    ..phase = RebotePhase.choosing
    ..cards.clear()
    ..cards.add(ReboteCard(kind, block: block))
    ..choose(0);
}

ReboteRun _run({
  List<ReboteFruit>? fruits,
  ReboteUpgrades upgrades = const ReboteUpgrades(),
  ReboteCompanion? companion,
  int seed = 1,
}) => ReboteRun(
  fruits: fruits ?? [_fruit('a'), _fruit('b'), _fruit('c')],
  upgrades: upgrades,
  companion: companion,
  random: math.Random(seed),
);

/// Juega la oleada en curso hasta que se termine.
void _playWave(ReboteRun run) {
  for (var i = 0; i < 20000 && run.phase == RebotePhase.wave; i++) {
    run.update(1 / 30);
  }
}

/// Juega sola hasta perder, eligiendo siempre la primera carta.
void _playOut(ReboteRun run) {
  for (var wave = 0; wave < 200 && run.phase != RebotePhase.over; wave++) {
    if (run.phase == RebotePhase.choosing) run.choose(0);
    run.startWave();
    _playWave(run);
  }
}

void main() {
  test('empieza con tres bolas aunque solo tenga una fruta', () {
    final run = _run(fruits: [_fruit('a')]);
    expect(run.balls, hasLength(3));
    expect(run.balls.map((ball) => ball.fruit.art.id).toSet(), {'a'});
  });

  test('entran todas las bolas que llevo, primero las mejores', () {
    final run = _run(
      fruits: [_fruit('a'), _fruit('b', 9), _fruit('c', 3), _fruit('d', 5)],
    );
    expect(run.balls.map((ball) => ball.fruit.art.id), ['b', 'd', 'c', 'a']);
  });

  test('las bolas que no caben esperan a que crezca el terreno', () {
    final run = _run(
      // Con mucho nivel para llegar seguro a la quinta oleada.
      fruits: [for (var i = 0; i < ReboteRun.maxChosen; i++) _fruit('$i', 10)],
    );
    expect(run.zoneCount, 6);
    expect(run.balls, hasLength(18));
    expect(run.reserve, hasLength(12));

    for (var wave = 0; wave < ReboteRun.growAt.first; wave++) {
      if (run.phase == RebotePhase.choosing) run.choose(0);
      run.startWave();
      _playWave(run);
    }

    expect(run.level, 1);
    expect(run.zoneCount, 10);
    expect(run.grew, isTrue);
    expect(run.joined, greaterThan(0));
    expect(run.balls.length, greaterThan(18));
    for (var zone = 0; zone < run.zoneCount; zone++) {
      expect(run.ballsIn(zone).length, lessThan(ReboteRun.ballsPerZone + 1));
    }
  });

  test('el camino de cada etapa llega a mi casa y es más largo', () {
    final scenario = ReboteScenario.classic();
    var previous = 0;
    for (var stage = 1; stage <= ReboteScenario.stages; stage++) {
      final steps = scenario.pathAt(stage);
      for (var i = 1; i < steps.length; i++) {
        final a = steps[i - 1], b = steps[i];
        // Siempre a la casilla de junto.
        expect((a.col - b.col).abs() + (a.row - b.row).abs(), 1);
      }
      // Entra siempre por el mismo lado, y la casa acaba arriba.
      expect(scenario.route(stage).first, (120.0, -120.0));
      expect(scenario.entranceExit(stage), (1, 0));
      expect(
        steps.last.row,
        lessThanOrEqualTo(ReboteScenario.minRow(stage) + 1),
      );
      expect(steps.length, greaterThan(previous));
      previous = steps.length;
    }
    expect(scenario.zonesAt(1), hasLength(6));
    expect(scenario.zonesAt(ReboteScenario.stages), hasLength(26));
  });

  test('las oleadas diseñadas son iguales en cada partida', () {
    for (var wave = 1; wave <= ReboteWave.designed; wave++) {
      final a = ReboteWave.at(wave, math.Random(1));
      final b = ReboteWave.at(wave, math.Random(2));
      expect(a.groups, b.groups);
      expect(
        a.groups.fold(0, (total, group) => total + group.$2),
        ReboteWave.countOf(wave),
        reason: 'oleada $wave',
      );
    }
  });

  test('cada cinco oleadas hay tema o jefe', () {
    expect(
      [for (var wave = 5; wave <= 50; wave += 5) ReboteWave.themeOf(wave)],
      [
        ReboteTheme.stampede,
        ReboteTheme.boss,
        ReboteTheme.hop,
        ReboteTheme.boss,
        ReboteTheme.wall,
        ReboteTheme.boss,
        ReboteTheme.iceproof,
        ReboteTheme.boss,
        ReboteTheme.stampede,
        ReboteTheme.boss,
      ],
    );
    expect(ReboteWave.themeOf(4), isNull);
    expect(ReboteWave.bossOf(10), ReboteSpecies.cat);
    expect(ReboteWave.at(25, math.Random(1)).groups, [(ReboteSpecies.cat, 22)]);
    expect(ReboteWave.at(5, math.Random(1)).gap, lessThan(.75));
  });

  test('el terreno crece arriba y a la izquierda sin mover lo anterior', () {
    final scenario = ReboteScenario.classic();
    for (var stage = 2; stage <= ReboteScenario.stages; stage++) {
      final before = scenario.pathAt(stage - 1);
      final after = scenario.pathAt(stage);
      // El camino de antes queda igual, y el nuevo sigue desde la casa.
      expect(after.take(before.length), before);
      for (final step in after.skip(before.length)) {
        expect(
          step.col <= ReboteScenario.minCol(stage - 1) ||
              step.row <= ReboteScenario.minRow(stage - 1),
          isTrue,
        );
      }
      final (width, height) = ReboteScenario.sizeOf(stage);
      // Siempre vertical.
      expect(height, greaterThan(width));
      expect(width, greaterThanOrEqualTo(ReboteScenario.sizeOf(stage - 1).$1));
    }
  });

  test('las bolas atraviesan y pegan una vez por pasada', () {
    final run = _run()..startWave();
    run.update(1 / 30);
    // La mascota va a media zona, en la segunda vuelta del camino.
    final enemy = run.enemies.single..travelled = 540;
    // Las demás se quedan lejos.
    for (final other in run.balls.skip(1)) {
      other
        ..zone = 5
        ..x = -60
        ..y = -360;
    }
    final ball = run.balls.first
      ..zone = 2
      ..x = -218
      ..y = -240
      ..dx = 1
      ..dy = 0;
    final before = enemy.health;
    for (var i = 0; i < 13; i++) {
      run.update(1 / 30);
    }

    expect(ball.x, greaterThan(-157));
    expect(ball.dx, 1);
    expect(before - enemy.health, closeTo(run.damageOf(ball), .001));
  });

  test('en un marco redondo las bolas no se salen del círculo', () {
    final classic = ReboteScenario.classic();
    final run = ReboteRun(
      fruits: [_fruit('a')],
      scenario: classic.copyWith(
        zones: const [ReboteZone('circular_256', 0, -180)],
      ),
      random: math.Random(1),
    )..startWave();
    final reach = 62 - ReboteScenario.border - run.radiusOf(run.balls.first);
    for (var i = 0; i < 200; i++) {
      run.update(1 / 30);
      for (final ball in run.balls) {
        final dx = ball.x, dy = ball.y + 180;
        expect(math.sqrt(dx * dx + dy * dy), lessThan(reach + .5));
      }
    }
  });

  test('el escenario se guarda y se lee igual', () {
    final scenario = ReboteScenario.classic();
    final again = ReboteScenario.fromJson(scenario.toJson());
    expect(again.toJson(), scenario.toJson());
  });

  test('las piezas de camino se eligen según sus vecinas', () {
    final scenario = ReboteScenario(
      ground: 'g',
      house: 'h',
      path: const [
        RebotePathCell(0, 0),
        RebotePathCell(1, 0),
        RebotePathCell(1, 1),
      ],
    );
    // Derecha; izquierda y abajo; arriba.
    expect(scenario.tiles(1), {(0, 0): 2, (1, 0): 12, (1, 1): 1});
  });

  test('dibujo el camino y al regresar se borra', () {
    var scenario = ReboteScenario(
      ground: 'g',
      house: 'h',
      path: const [RebotePathCell(0, -2)],
    ).extendPath(1, 0, 0, fromEntrance: false);
    expect(scenario.path.map((step) => step.row), [-2, -1, 0]);

    scenario = scenario.extendPath(1, 0, -1, fromEntrance: false);
    expect(scenario.path.map((step) => step.row), [-2, -1]);

    // En la etapa 2 se alarga desde la entrada, sin borrar lo anterior.
    scenario = scenario.extendPath(2, 0, -4, fromEntrance: true);
    expect(scenario.path.map((step) => step.row), [-4, -3, -2, -1]);
    expect(scenario.canDrawPath(1), isFalse);
    expect(scenario.clearPath(2).path.map((step) => step.row), [-2, -1]);
  });

  test('el nivel de las parcelas fortalece la bola, con tope', () {
    final run = _run(fruits: [_fruit('a', 4), _fruit('b', 41), _fruit('c')]);
    final levels = {
      for (final ball in run.balls) ball.fruit.art.id: ball.level,
    };
    expect(levels, {'b': 1 + ReboteFruit.maxBonus, 'a': 4, 'c': 1});
  });

  test('las mejoras dan más bolas y más vidas', () {
    final run = _run(upgrades: const ReboteUpgrades(life: 2, ball: 2));
    expect(run.balls, hasLength(5));
    expect(run.lives, 5);
  });

  test('una zona se llena y las bolas no se mueven a media oleada', () {
    final run = _run(fruits: [for (var i = 0; i < 5; i++) _fruit('$i')]);
    final ids = [for (final ball in run.balls) ball.id];
    for (final id in ids.take(ReboteRun.ballsPerZone)) {
      expect(run.move(id, 5), isTrue);
    }
    expect(run.move(ids.last, 5), isFalse);
    // Las zonas de las vueltas de afuera todavía no existen.
    expect(run.move(ids.last, run.zoneCount), isFalse);
    run.startWave();
    expect(run.move(ids.last, 4), isFalse);
  });

  test('las bolas van de la mejor a la peor, aunque saque alguna', () {
    final run = _run(fruits: [_fruit('a'), _fruit('b', 5), _fruit('c', 3)]);
    final order = [for (final ball in run.roster) ball.fruit.art.id];
    expect(order, ['b', 'c', 'a']);
    expect(run.bench(run.roster.first.id), isTrue);
    expect([for (final ball in run.roster) ball.fruit.art.id], order);
    expect(run.balls, hasLength(2));
  });

  test('sin bolas en el terreno la oleada termina sin fallar', () {
    final run = _run(upgrades: const ReboteUpgrades(life: 3));
    for (final ball in [...run.balls]) {
      run.bench(ball.id);
    }
    run.startWave();
    _playWave(run);
    expect(run.phase, RebotePhase.choosing);
  });

  test('la mejora de marco da un lugar más en todos', () {
    final run = _run(
      fruits: [for (var i = 0; i < ReboteRun.maxChosen; i++) _fruit('$i')],
      upgrades: const ReboteUpgrades(frame: 1),
    );
    expect(run.capacityOf(0), 4);
    expect(run.balls, hasLength(24));
  });

  test('en la partida compro lugar en un marco con lo ganado', () {
    final run = _run(fruits: [for (var i = 0; i < 20; i++) _fruit('$i', 10)]);
    // Sin diamantes todavía no alcanza.
    expect(run.widen(2), isFalse);
    while (run.reward < run.frameCost) {
      if (run.phase == RebotePhase.choosing) run.choose(0);
      run.startWave();
      _playWave(run);
    }
    run.choose(0);
    final before = run.reward, cost = run.frameCost;
    expect(run.widen(2), isTrue);
    expect(run.capacityOf(2), 4);
    expect(run.capacityOf(1), 3);
    expect(run.reward, before - cost);
    expect(run.frameCost, greaterThan(cost));
    expect(run.move(run.reserve.first.id, 2), isTrue);
    expect(run.ballsIn(2), hasLength(4));
  });

  test('al superar una oleada salen tres cartas y elijo una', () {
    final run = _run()..startWave();
    _playWave(run);
    expect(run.phase, RebotePhase.choosing);
    expect(run.cleared, 1);
    expect(run.cards, hasLength(3));
    run.choose(0);
    expect(run.phase, RebotePhase.preparing);
  });

  test('se pierde al quedarse sin vidas y deja diamantes', () {
    final run = _run();
    _playOut(run);
    expect(run.phase, RebotePhase.over);
    expect(run.lives, 0);
    expect(run.cleared, greaterThan(3));
    expect(run.reward, greaterThan(0));
  });

  test('rendirse cuenta solo las oleadas superadas', () {
    final run = _run()..startWave();
    _playWave(run);
    run.choose(0);
    run.startWave();
    run.giveUp();
    expect(run.phase, RebotePhase.over);
    expect(run.cleared, 1);
  });

  test('el hurón deja más diamantes, y más con más nivel', () {
    int reward(ReboteCompanion? companion) {
      final run = _run(companion: companion)..startWave();
      _playWave(run);
      run.giveUp();
      return run.reward;
    }

    final none = reward(null);
    final young = reward(const ReboteCompanion(sableFerret, 1));
    final old = reward(const ReboteCompanion(sableFerret, 40));
    expect(young, greaterThan(none));
    expect(old, greaterThan(young));
  });

  test('las mejoras permanentes llevan más lejos', () {
    int reach(ReboteUpgrades upgrades) {
      var total = 0;
      for (var seed = 0; seed < 8; seed++) {
        final run = _run(upgrades: upgrades, seed: seed);
        _playOut(run);
        total += run.cleared;
      }
      return total;
    }

    expect(
      reach(const ReboteUpgrades(strength: 8, life: 2, ball: 2)),
      greaterThan(reach(const ReboteUpgrades()) + 40),
    );
  });

  test('una carta de piso aplica a todas las bolas de ese piso y ya', () {
    final run = _twoFloors();
    final fruit = _ballOf(run, ReboteBlock.fruitShop);
    final farm = _ballOf(run, ReboteBlock.farm);
    final damage = run.damageOf(fruit), radius = run.radiusOf(fruit);
    final other = run.damageOf(farm), otherRadius = run.radiusOf(farm);

    _take(run, ReboteCardKind.twin, ReboteBlock.fruitShop);
    _take(run, ReboteCardKind.big, ReboteBlock.fruitShop);

    for (final ball in run.balls) {
      if (ball.fruit.block != ReboteBlock.fruitShop) continue;
      expect(run.damageOf(ball), closeTo(damage * 1.6, .001));
      expect(run.radiusOf(ball), closeTo(radius * 1.15, .001));
    }
    expect(run.damageOf(farm), other);
    expect(run.radiusOf(farm), otherRadius);
  });

  test('el turbo dobla la velocidad solo tres oleadas', () {
    final run = _run(upgrades: const ReboteUpgrades(life: 3));
    final ball = run.balls.first;
    final speed = run.speedOf(ball);
    _take(run, ReboteCardKind.turbo, ReboteBlock.fruitShop);
    for (var wave = 0; wave < 3; wave++) {
      expect(run.speedOf(ball), speed * 2);
      run.startWave();
      _playWave(run);
      run.cards
        ..clear()
        ..add(const ReboteCard(ReboteCardKind.fury));
      run.choose(0);
    }
    expect(run.speedOf(ball), speed);
  });

  test('una carta al nivel 5 viene puesta desde el principio', () {
    final run = _twoFloors(
      upgrades: const ReboteUpgrades(
        cards: {
          (ReboteBlock.farm, ReboteSlot.element): 5,
          (ReboteBlock.farm, ReboteSlot.twin): 4,
        },
      ),
    );
    expect(run.stacksOf(ReboteBlock.farm, ReboteSlot.element), 1);
    expect(run.stacksOf(ReboteBlock.farm, ReboteSlot.twin), 0);
    expect(run.stacksOf(ReboteBlock.fruitShop, ReboteSlot.element), 0);
  });

  test('el marco helado frena y el venenoso daña a las que pasan', () {
    (double, double) walk(ReboteCardKind? kind, ReboteBlock block) {
      final run = _twoFloors();
      if (kind != null) _take(run, kind, block);
      run.startWave();
      run.update(1 / 30);
      final enemy = run.enemies.single..travelled = 540;
      for (final ball in run.balls) {
        // En la esquina del marco por donde pasa, sin alcanzarla.
        ball
          ..zone = 2
          ..x = -220
          ..y = -270
          ..dx = 0
          ..dy = 0;
      }
      final health = enemy.health, before = enemy.travelled;
      for (var i = 0; i < 10; i++) {
        run.update(1 / 30);
      }
      return (enemy.travelled - before, health - enemy.health);
    }

    final (normal, none) = walk(null, ReboteBlock.fruitShop);
    final (slowed, _) = walk(ReboteCardKind.frost, ReboteBlock.fruitShop);
    final (_, poisoned) = walk(ReboteCardKind.poison, ReboteBlock.farm);
    expect(slowed, lessThan(normal * .8));
    expect(poisoned, greaterThan(none));
  });

  test('entre más rara la carta, menos sale', () {
    final seen = <ReboteCardKind, int>{};
    for (var seed = 0; seed < 600; seed++) {
      final run = _run(seed: seed)..startWave();
      _playWave(run);
      for (final card in run.cards) {
        seen[card.kind] = (seen[card.kind] ?? 0) + 1;
      }
    }
    int count(ReboteCardKind kind) => seen[kind] ?? 0;
    expect(count(ReboteCardKind.turbo), greaterThan(count(ReboteCardKind.big)));
    expect(count(ReboteCardKind.big), greaterThan(count(ReboteCardKind.ice)));
    expect(count(ReboteCardKind.ice), greaterThan(count(ReboteCardKind.twin)));
    expect(
      count(ReboteCardKind.twin),
      greaterThan(count(ReboteCardKind.frost)),
    );
    // Solo salen las del piso que traigo.
    expect(count(ReboteCardKind.fire), 0);
    expect(count(ReboteCardKind.poison), 0);
  });
}
