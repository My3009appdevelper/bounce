import 'dart:math' as math;

import '../../../shared/artwork/pixel_art.dart';
import '../../factory/domain/special_ball_balance.dart';
import '../../pets/catalog/pet_catalog.dart';
import 'rebote_blocks.dart';
import 'rebote_scenario.dart';
import 'rebote_waves.dart';

export 'rebote_blocks.dart';
export 'rebote_waves.dart';

/// Reglas de Rebote: una defensa tipo rogue. Las mascotas recorren el camino
/// hacia el edificio y mis bolas especiales rebotan en sus zonas para
/// frenarlas. Sin Flutter ni Flame.

/// Una fruta de la que tengo bola especial, con su nivel en las parcelas.
class ReboteFruit {
  const ReboteFruit(this.art, this.level, [this.block = ReboteBlock.fruitShop]);

  final PixelArt art;
  final int level;

  /// El piso de donde viene: decide qué cartas le aplican.
  final ReboteBlock block;

  /// Niveles extra con los que entra a la corrida: entra con su nivel de las
  /// parcelas. El tope (nivel 10) evita que la corrida sea un paseo.
  int get bonus => math.min(maxBonus, math.max(0, level - 1));
  static const maxBonus = 9;
}

/// La mascota que me acompaña: su especie da la ventaja y su nivel la agranda.
class ReboteCompanion {
  const ReboteCompanion(this.pet, this.level);

  final PetDefinition pet;
  final int level;

  ReboteSpecies get species => ReboteSpecies.of(pet);

  /// De 0 (nivel 1) hacia 1; la mitad en el nivel 11.
  double get mastery {
    final extra = math.max(0, level - 1);
    return extra / (extra + 10);
  }

  /// Fuerza de su ventaja: velocidad extra (hámster), probabilidad de una
  /// cuarta carta (conejo), diamantes extra (hurón) o de golpe doble (gato).
  double get power => switch (species) {
    ReboteSpecies.hamster => .1 + .2 * mastery,
    ReboteSpecies.rabbit => .5 + .5 * mastery,
    ReboteSpecies.ferret => .2 + .4 * mastery,
    ReboteSpecies.cat => .12 + .18 * mastery,
  };
}

/// Mejoras permanentes compradas con diamantes.
class ReboteUpgrades {
  const ReboteUpgrades({
    this.strength = 0,
    this.life = 0,
    this.ball = 0,
    this.frame = 0,
    this.cards = const {},
  });

  /// +10% de daño cada una.
  final int strength;
  final int life;
  final int ball;

  /// Un lugar más en todos los marcos por cada una.
  final int frame;

  /// Nivel de las cartas de piso que ya mejoré.
  final Map<(ReboteBlock, ReboteSlot), int> cards;

  int cardLevel(ReboteBlock block, ReboteSlot slot) =>
      cards[(block, slot)] ?? 1;
}

class ReboteBall {
  ReboteBall(this.id, this.fruit, this.level);

  final int id;
  final ReboteFruit fruit;
  int level;
  int zone = -1;
  double x = 0, y = 0, dx = 1, dy = 0;

  /// Mascotas que está atravesando: a cada una le pega al entrar, una vez.
  final inside = <int>{};
}

class ReboteEnemy {
  ReboteEnemy({
    required this.id,
    required this.pet,
    required this.boss,
    required this.health,
    required this.speed,
    required this.radius,
  }) : maxHealth = health;

  final int id;
  final PetDefinition pet;
  final bool boss;
  double health;
  final double maxHealth, speed, radius;
  double travelled = 0, slow = 0, burn = 0, burnDamage = 0, hurt = 0;

  /// Lo que le hacen los marcos helados y venenosos, y por cuánto tiempo.
  double frost = 0, frostSlow = 0, poison = 0, poisonDamage = 0;

  /// Congelada en seco; solo le pasa una vez.
  double frozen = 0;
  bool froze = false;

  /// Los conejos dan un salto cada tanto.
  double hop = 2.5;
  double x = 0, y = 0;
  bool facingLeft = false;
  bool arrived = false;

  ReboteSpecies get species => ReboteSpecies.of(pet);
}

/// Número que flota donde una bola pegó.
class ReboteHit {
  ReboteHit(this.x, this.y, this.damage, this.color);
  final double x, y;
  final int damage;
  final int color;
  double left = lasts;
  static const lasts = .5;
}

enum RebotePhase { preparing, wave, choosing, over }

class ReboteCard {
  const ReboteCard(
    this.kind, {
    this.fruit,
    this.ball,
    this.level = 0,
    this.block,
  });

  final ReboteCardKind kind;
  final ReboteFruit? fruit;

  /// Bola que mejora.
  final int? ball;

  /// Nivel de la bola nueva, o el que tiene hoy la que va a subir.
  final int level;

  /// Piso al que le aplica; null en las cartas generales.
  final ReboteBlock? block;
}

class ReboteRun {
  ReboteRun({
    required List<ReboteFruit> fruits,
    this.upgrades = const ReboteUpgrades(),
    this.companion,
    ReboteScenario? scenario,
    math.Random? random,
  }) : assert(fruits.isNotEmpty),
       scenario = scenario ?? ReboteScenario.classic(),
       fruits = [...fruits]..sort((a, b) => b.level.compareTo(a.level)),
       _random = random ?? math.Random() {
    lives = 3 + upgrades.life;
    // Entran todas las bolas que elegí (mínimo tres) más las de la mejora.
    final count = math.max(startingBalls, this.fruits.length) + upgrades.ball;
    for (var i = 0; i < count; i++) {
      final fruit = this.fruits[i % this.fruits.length];
      _addBall(fruit, 1 + fruit.bonus);
    }
    // Las cartas mejoradas lo suficiente vienen puestas desde el principio.
    for (final block in blocks) {
      for (final slot in ReboteSlot.values) {
        if (cardLevel(block, slot) >= ReboteCardStats.favoredAt) {
          _take(block, slot);
        }
      }
    }
  }

  static const startingBalls = 3, ballsPerZone = 3, maxPerZone = 6;

  /// El terreno crece al superar estas oleadas, mientras el escenario tenga
  /// más etapas.
  static const growAt = [15, 30, 50, 75, 100];

  /// Lo que corren de más las mascotas por cada etapa: con el camino más largo
  /// tardarían demasiado en llegar.
  static const speedPerStage = .5;

  /// Cuántas bolas especiales puedo llevar; las que no caben esperan a que
  /// crezca el terreno.
  static const maxChosen = 30;
  static const maxLives = 5, bossEvery = ReboteWave.bossEvery;

  /// El mapa: camino, marcos y adornos.
  final ReboteScenario scenario;

  final math.Random _random;

  /// Las bolas que llevo, de la de más nivel a la de menos.
  final List<ReboteFruit> fruits;
  final ReboteUpgrades upgrades;
  final ReboteCompanion? companion;

  final balls = <ReboteBall>[];

  /// Bolas que todavía no caben: entran cuando crece el terreno.
  final reserve = <ReboteBall>[];
  final enemies = <ReboteEnemy>[];
  final hits = <ReboteHit>[];
  final cards = <ReboteCard>[];
  final _waiting = <(PetDefinition, bool)>[];

  RebotePhase phase = RebotePhase.preparing;
  int lives = 0;
  int wave = 0;
  int cleared = 0;
  int defeated = 0;
  int bosses = 0;

  /// Cuántas veces ha crecido el terreno.
  int level = 0;

  /// Si creció al superar la última oleada, y cuántas bolas entraron.
  bool grew = false;
  int joined = 0;
  double time = 0;
  double _nextSpawn = 0, _gap = .75;
  double _fury = 1;

  /// El nivel de las cartas de piso que ya tomé en esta corrida, las veces que
  /// me salieron ya al máximo y las oleadas que le quedan al turbo.
  final _levels = <(ReboteBlock, ReboteSlot), int>{};
  final _over = <(ReboteBlock, ReboteSlot), int>{};
  final _turbo = <ReboteBlock, int>{};
  int _nextId = 1;

  double _companionPower(ReboteSpecies species) {
    final current = companion;
    return current != null && current.species == species ? current.power : 0;
  }

  /// Los pisos de los que traigo bolas.
  late final List<ReboteBlock> blocks = [
    for (final block in ReboteBlock.values)
      if (fruits.any((fruit) => fruit.block == block)) block,
  ];

  int cardLevel(ReboteBlock block, ReboteSlot slot) =>
      upgrades.cardLevel(block, slot);

  /// El nivel con el que va esa carta; si no la he tomado, el permanente.
  int levelOf(ReboteBlock block, ReboteSlot slot) =>
      _levels[(block, slot)] ?? cardLevel(block, slot);

  /// 0 si no la tengo, 1 si la tengo, y uno más por cada vez que salió ya al
  /// máximo.
  int stacksOf(ReboteBlock block, ReboteSlot slot) =>
      _levels.containsKey((block, slot)) ? 1 + (_over[(block, slot)] ?? 0) : 0;

  /// Cómo quedaría la carta si la tomo ahora.
  (int, int) nextOf(ReboteBlock block, ReboteSlot slot) {
    final stacks = stacksOf(block, slot), level = levelOf(block, slot);
    if (stacks == 0) return (level, 1);
    if (level < ReboteCardStats.maxLevel) {
      return (
        math.min(
          ReboteCardStats.maxLevel,
          level + ReboteCardStats.levelsPerCard,
        ),
        stacks,
      );
    }
    return (level, stacks + 1);
  }

  /// Oleadas de turbo que le quedan a ese piso.
  int turboLeft(ReboteBlock block) => _turbo[block] ?? 0;

  void _take(ReboteBlock block, ReboteSlot slot) {
    final (level, stacks) = nextOf(block, slot);
    _levels[(block, slot)] = level;
    _over[(block, slot)] = stacks - 1;
    if (slot == ReboteSlot.turbo) {
      _turbo[block] = turboLeft(block) + ReboteCardStats.turboWaves(level);
    }
  }

  /// La mitad de lo que mide esa bola en Pets. Es el aro que se ve (ocupa el
  /// 83% de su imagen) y con eso mismo rebota y pega.
  double radiusOf(ReboteBall ball) {
    final block = ball.fruit.block;
    final growth =
        stacksOf(block, ReboteSlot.big) *
        ReboteCardStats.bigGrowth(levelOf(block, ReboteSlot.big));
    return SpecialBallBalance.diameterAt(ball.level) /
        2 /
        2 *
        .83 *
        (1 + growth);
  }

  double damageOf(ReboteBall ball) {
    final block = ball.fruit.block;
    final twins = stacksOf(block, ReboteSlot.twin);
    final bigger =
        stacksOf(block, ReboteSlot.big) > 0 &&
        ReboteCardStats.evolved(levelOf(block, ReboteSlot.big));
    return 7 *
        (1 + .55 * (ball.level - 1)) *
        (1 + .1 * upgrades.strength) *
        _fury *
        (1 +
            twins *
                ReboteCardStats.twinDamage(levelOf(block, ReboteSlot.twin))) *
        (bigger ? ReboteCardStats.bigDamage : 1);
  }

  /// Píxeles por segundo de esa bola.
  double speedOf(ReboteBall ball) {
    final block = ball.fruit.block;
    final turbo = turboLeft(block) > 0
        ? ReboteCardStats.turboSpeed(
            levelOf(block, ReboteSlot.turbo),
            stacksOf(block, ReboteSlot.turbo),
          )
        : 1.0;
    return 150 * turbo * (1 + _companionPower(ReboteSpecies.hamster));
  }

  /// Lo que multiplica la furia, que vale para todas; 1 si no he elegido.
  double get fury => _fury;

  static double healthOf(int wave) => 12 * math.pow(1.21, wave - 1).toDouble();

  List<ReboteBall> ballsIn(int zone) => [
    for (final ball in balls)
      if (ball.zone == zone) ball,
  ];

  /// Lugares comprados en esta partida, por marco.
  final _extra = <int, int>{};

  /// Diamantes de esta partida que ya gasté en marcos.
  int spent = 0;

  /// Cuántas bolas caben en ese marco.
  int capacityOf(int zone) =>
      math.min(maxPerZone, ballsPerZone + upgrades.frame + (_extra[zone] ?? 0));

  /// El siguiente lugar que compre; cada uno cuesta más.
  int get frameCost {
    final bought = _extra.values.fold(0, (total, n) => total + n);
    return (20 * math.pow(1.5, bought)).round();
  }

  bool canWiden(int zone) =>
      phase == RebotePhase.preparing &&
      capacityOf(zone) < maxPerZone &&
      reward >= frameCost;

  /// Compra un lugar en ese marco con los diamantes que llevo ganados.
  bool widen(int zone) {
    if (!canWiden(zone)) return false;
    spent += frameCost;
    _extra[zone] = (_extra[zone] ?? 0) + 1;
    return true;
  }

  bool _fits(int zone) => ballsIn(zone).length < capacityOf(zone);

  /// Los marcos que ya aparecieron.
  List<ReboteZone> get zones => _zones[level] ??= scenario.zonesAt(level + 1);
  final _zones = <int, List<ReboteZone>>{};

  int get zoneCount => zones.length;

  List<(double, double)> get path =>
      _paths[level] ??= scenario.route(level + 1);
  final _paths = <int, List<(double, double)>>{};

  bool get _hasRoom =>
      Iterable<int>.generate(zoneCount, (zone) => zone).any(_fits);

  void _addBall(ReboteFruit fruit, int level) {
    final ball = ReboteBall(_nextId++, fruit, level);
    if (_hasRoom) {
      _enter(ball);
    } else {
      reserve.add(ball);
    }
  }

  /// Cae en la zona con menos bolas; después la puedo mover.
  void _enter(ReboteBall ball) {
    final open = Iterable<int>.generate(zoneCount, (zone) => zone).where(_fits);
    var zone = open.first;
    for (final other in open) {
      if (ballsIn(other).length < ballsIn(zone).length) zone = other;
    }
    balls.add(ball);
    _place(ball, zone);
  }

  void _grow() {
    final next = math.min(
      scenario.lastStage - 1,
      growAt.where((wave) => cleared >= wave).length,
    );
    grew = next > level;
    joined = 0;
    if (!grew) return;
    level = next;
    while (reserve.isNotEmpty && _hasRoom) {
      _enter(reserve.removeAt(0));
      joined++;
    }
  }

  void _place(ReboteBall ball, int zone) {
    final spot = zones[zone];
    final shape = spot.shape;
    final angle = _random.nextDouble() * math.pi * 2;
    // Lejos de la madera para no nacer encimada.
    double spread(double side) =>
        (_random.nextDouble() - .5) * math.max(0, side - 48);
    ball
      ..zone = zone
      ..x = spot.x + spread(shape.width) * (shape.round ? .7 : 1)
      ..y = spot.y + spread(shape.height) * (shape.round ? .7 : 1)
      ..dx = math.cos(angle)
      ..dy = math.sin(angle);
  }

  /// Todas mis bolas, de la mejor a la peor: las del terreno y las de afuera.
  List<ReboteBall> get roster => [...balls, ...reserve]
    ..sort((a, b) {
      final order = damageOf(b).compareTo(damageOf(a));
      return order == 0 ? a.id.compareTo(b.id) : order;
    });

  /// Pone una bola en una zona, venga de otra o de afuera. Solo entre oleadas.
  bool move(int id, int zone) {
    if (phase == RebotePhase.wave || phase == RebotePhase.over) return false;
    final ball = roster.firstWhere((ball) => ball.id == id);
    if (ball.zone == zone) return true;
    if (zone >= zoneCount || !_fits(zone)) return false;
    if (reserve.remove(ball)) balls.add(ball);
    _place(ball, zone);
    return true;
  }

  /// Si hay bolas afuera y lugar donde meterlas. Antes de la oleada.
  bool get canFill =>
      phase == RebotePhase.preparing && reserve.isNotEmpty && _hasRoom;

  /// Mete las de afuera, de la mejor a la peor, cada una en un marco al azar,
  /// hasta que ya no quepan.
  void fill() {
    if (!canFill) return;
    for (final ball in roster.where((ball) => ball.zone < 0).toList()) {
      final open = [
        for (var zone = 0; zone < zoneCount; zone++)
          if (_fits(zone)) zone,
      ];
      if (open.isEmpty) return;
      move(ball.id, open[_random.nextInt(open.length)]);
    }
  }

  /// Saca una bola del terreno para acomodarla después. Antes de la oleada.
  bool bench(int id) {
    if (phase != RebotePhase.preparing) return false;
    final index = balls.indexWhere((ball) => ball.id == id);
    if (index < 0) return false;
    reserve.add(
      balls.removeAt(index)
        ..zone = -1
        ..inside.clear(),
    );
    return true;
  }

  void startWave() {
    if (phase != RebotePhase.preparing) return;
    wave++;
    for (final ball in balls) {
      ball.inside.clear();
    }
    final plan = ReboteWave.at(wave, _random);
    PetDefinition of(ReboteSpecies kind) {
      final options = [
        for (final pet in homePets)
          if (ReboteSpecies.of(pet) == kind) pet,
      ];
      return options[_random.nextInt(options.length)];
    }

    _gap = plan.gap;
    _waiting
      ..clear()
      ..addAll([
        for (final (species, count) in plan.groups)
          for (var i = 0; i < count; i++) (of(species), false),
        if (plan.boss case final boss?) (of(boss), true),
      ]);
    _nextSpawn = 0;
    phase = RebotePhase.wave;
  }

  /// Punto del camino a esa distancia de la entrada; null si ya llegó.
  (double, double, bool)? pointAt(double travelled) {
    final path = this.path;
    var rest = travelled;
    for (var i = 1; i < path.length; i++) {
      final (ax, ay) = path[i - 1];
      final (bx, by) = path[i];
      final length = (bx - ax).abs() + (by - ay).abs();
      if (rest <= length) {
        final t = rest / length;
        return (ax + (bx - ax) * t, ay + (by - ay) * t, bx < ax);
      }
      rest -= length;
    }
    return null;
  }

  void _spawn(PetDefinition pet, bool boss) {
    final (health, speed) = switch (ReboteSpecies.of(pet)) {
      ReboteSpecies.hamster => (.7, 1.25),
      ReboteSpecies.rabbit => (.9, .95),
      ReboteSpecies.ferret => (1.1, 1.1),
      ReboteSpecies.cat => (1.9, .8),
    };
    final (x, y, _) = pointAt(0)!;
    enemies.add(
      ReboteEnemy(
          id: _nextId++,
          pet: pet,
          boss: boss,
          health: healthOf(wave) * health * (boss ? 7 : 1),
          speed: 34 * speed * (boss ? .55 : 1) * (1 + speedPerStage * level),
          radius: boss ? 25 : 13,
        )
        ..x = x
        ..y = y,
    );
  }

  void update(double dt) {
    if (phase != RebotePhase.wave) return;
    time += dt;
    for (final hit in hits) {
      hit.left -= dt;
    }
    hits.removeWhere((hit) => hit.left <= 0);

    if (_waiting.isNotEmpty) {
      _nextSpawn -= dt;
      if (_nextSpawn <= 0) {
        final (pet, boss) = _waiting.removeAt(0);
        _spawn(pet, boss);
        _nextSpawn = _gap;
      }
    }

    for (final enemy in enemies) {
      _walk(enemy, dt);
    }

    const steps = 3;
    for (var s = 0; s < steps; s++) {
      for (final ball in balls) {
        _bounce(ball, dt / steps);
      }
    }

    for (final enemy in enemies) {
      if (enemy.health <= 0 && !enemy.arrived) {
        defeated++;
        if (enemy.boss) bosses++;
      }
    }
    enemies.removeWhere((enemy) => enemy.health <= 0 || enemy.arrived);

    if (lives <= 0) {
      lives = 0;
      phase = RebotePhase.over;
    } else if (_waiting.isEmpty && enemies.isEmpty) {
      hits.clear();
      cleared = wave;
      // El turbo se gasta por oleada.
      _turbo.updateAll((block, left) => math.max(0, left - 1));
      _grow();
      cards
        ..clear()
        ..addAll(_deal());
      phase = RebotePhase.choosing;
    }
  }

  void _walk(ReboteEnemy enemy, double dt) {
    enemy
      ..slow = math.max(0, enemy.slow - dt)
      ..hurt = math.max(0, enemy.hurt - dt);
    if (enemy.burn > 0) {
      enemy
        ..burn -= dt
        ..health -= enemy.burnDamage * dt;
    }
    _auras(enemy);
    if (enemy.poison > 0) {
      enemy
        ..poison -= dt
        ..health -= enemy.poisonDamage * dt;
    } else {
      enemy.poisonDamage = 0;
    }
    var pace = enemy.slow > 0 ? .55 : 1.0;
    if (enemy.frost > 0) {
      enemy.frost -= dt;
      pace *= 1 - enemy.frostSlow;
    } else {
      enemy.frostSlow = 0;
    }
    var step = enemy.speed * pace * dt;
    if (enemy.frozen > 0) {
      enemy.frozen -= dt;
      step = 0;
    } else if (enemy.species == ReboteSpecies.rabbit &&
        (enemy.hop -= dt) <= 0) {
      enemy.hop = 3;
      step += 34;
    }
    enemy.travelled += step;
    final point = pointAt(enemy.travelled);
    if (point == null) {
      enemy.arrived = true;
      lives -= enemy.boss ? 2 : 1;
      return;
    }
    final (x, y, left) = point;
    enemy
      ..x = x
      ..y = y
      ..facingLeft = left;
  }

  /// El marco donde hay bolas de un piso con su carta legendaria frena o
  /// envenena a las que pasan por dentro.
  void _auras(ReboteEnemy enemy) {
    if (_levels.isEmpty) return;
    for (final ball in balls) {
      final block = ball.fruit.block;
      final stacks = stacksOf(block, ReboteSlot.aura);
      if (stacks == 0 || !zones[ball.zone].contains(enemy.x, enemy.y)) continue;
      final level = levelOf(block, ReboteSlot.aura);
      if (block.aura == ReboteCardKind.frost) {
        // Los hurones no se congelan.
        if (enemy.species == ReboteSpecies.ferret) continue;
        enemy
          ..frost = ReboteCardStats.frostLinger(level)
          ..frostSlow = math.max(
            enemy.frostSlow,
            ReboteCardStats.frostSlow(level, stacks),
          );
      } else {
        enemy
          ..poison = ReboteCardStats.poisonLinger(level)
          ..poisonDamage = math.max(
            enemy.poisonDamage,
            damageOf(ball) * ReboteCardStats.poisonShare(level, stacks),
          );
      }
    }
  }

  /// Deja la bola dentro de su marco, rebotando en la madera.
  void _keepInside(ReboteBall ball) {
    final spot = zones[ball.zone];
    final shape = spot.shape;
    final radius = radiusOf(ball);
    if (shape.round) {
      final reach = math.max(
        0.0,
        shape.width / 2 - ReboteScenario.border - radius,
      );
      final dx = ball.x - spot.x, dy = ball.y - spot.y;
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance <= reach || distance == 0) return;
      final nx = dx / distance, ny = dy / distance;
      final outward = ball.dx * nx + ball.dy * ny;
      ball
        ..x = spot.x + nx * reach
        ..y = spot.y + ny * reach;
      if (outward > 0) {
        ball
          ..dx -= 2 * outward * nx
          ..dy -= 2 * outward * ny;
      }
      return;
    }
    final halfWidth = math.max(
      0.0,
      shape.width / 2 - ReboteScenario.border - radius,
    );
    final halfHeight = math.max(
      0.0,
      shape.height / 2 - ReboteScenario.border - radius,
    );
    if (ball.x < spot.x - halfWidth) {
      ball
        ..x = spot.x - halfWidth
        ..dx = ball.dx.abs();
    }
    if (ball.x > spot.x + halfWidth) {
      ball
        ..x = spot.x + halfWidth
        ..dx = -ball.dx.abs();
    }
    if (ball.y < spot.y - halfHeight) {
      ball
        ..y = spot.y - halfHeight
        ..dy = ball.dy.abs();
    }
    if (ball.y > spot.y + halfHeight) {
      ball
        ..y = spot.y + halfHeight
        ..dy = -ball.dy.abs();
    }
  }

  void _bounce(ReboteBall ball, double step) {
    final radius = radiusOf(ball), speed = speedOf(ball);
    ball
      ..x += ball.dx * speed * step
      ..y += ball.dy * speed * step;
    _keepInside(ball);

    // Las atraviesa: no rebota en ellas.
    for (final enemy in enemies) {
      if (enemy.arrived || enemy.health <= 0) continue;
      final dx = ball.x - enemy.x, dy = ball.y - enemy.y;
      final reach = radius + enemy.radius;
      if (dx * dx + dy * dy >= reach * reach) {
        ball.inside.remove(enemy.id);
      } else if (ball.inside.add(enemy.id)) {
        _hit(ball, enemy);
      }
    }
  }

  void _hit(ReboteBall ball, ReboteEnemy enemy) {
    var damage = damageOf(ball);
    if (_random.nextDouble() < _companionPower(ReboteSpecies.cat)) {
      damage *= 2;
    }
    enemy
      ..health -= damage
      ..hurt = .12;
    hits.add(
      ReboteHit(
        enemy.x,
        enemy.y - enemy.radius,
        damage.round(),
        ball.fruit.art.mainPigment.argb,
      ),
    );
    if (hits.length > 30) hits.removeAt(0);
    final block = ball.fruit.block;
    final stacks = stacksOf(block, ReboteSlot.element);
    if (stacks == 0) return;
    final level = levelOf(block, ReboteSlot.element);
    if (block.element == ReboteCardKind.ice) {
      // Los hurones no se congelan.
      if (enemy.species == ReboteSpecies.ferret) return;
      enemy.slow = ReboteCardStats.iceSeconds(level, stacks);
      if (ReboteCardStats.evolved(level) && !enemy.froze) {
        enemy
          ..froze = true
          ..frozen = ReboteCardStats.freezeSeconds;
      }
    } else {
      enemy
        ..burn = ReboteCardStats.burnSeconds(level)
        ..burnDamage = math.max(
          enemy.burnDamage,
          damage * ReboteCardStats.burnShare(level, stacks),
        );
    }
  }

  List<ReboteCard> _deal() {
    T any<T>(List<T> options) => options[_random.nextInt(options.length)];
    // Cada carta entra con su peso: las generales suman 100 y las de piso
    // otros 100, repartidos entre los pisos que traigo.
    final deck = <(ReboteCard, double)>[
      // Se acumula: quien la junta llega mucho más lejos.
      (const ReboteCard(ReboteCardKind.fury), 30),
    ];
    if (_hasRoom) {
      final fruit = any(fruits);
      deck.add((
        ReboteCard(
          ReboteCardKind.newBall,
          fruit: fruit,
          level: 1 + fruit.bonus + wave ~/ 6,
        ),
        30,
      ));
    }
    // Puede no haber ninguna en el terreno si las saqué todas.
    if (balls.isNotEmpty) {
      final raised = any(balls);
      deck.add((
        ReboteCard(
          ReboteCardKind.levelUp,
          fruit: raised.fruit,
          ball: raised.id,
          level: raised.level,
        ),
        25,
      ));
    }
    if (lives < maxLives) {
      deck.add((const ReboteCard(ReboteCardKind.heart), 15));
    }
    for (final block in blocks) {
      for (final slot in ReboteSlot.values) {
        final favored = cardLevel(block, slot) >= ReboteCardStats.favoredAt;
        deck.add((
          ReboteCard(
            block.kindOf(slot),
            block: block,
            fruit: fruits.firstWhere((fruit) => fruit.block == block),
          ),
          slot.rarity.weight /
              blocks.length *
              (favored ? ReboteCardStats.favoredWeight : 1),
        ));
      }
    }

    final extra = _random.nextDouble() < _companionPower(ReboteSpecies.rabbit);
    final hand = <ReboteCard>[];
    while (deck.isNotEmpty && hand.length < (extra ? 4 : 3)) {
      var pick =
          _random.nextDouble() *
          deck.fold(0.0, (total, option) => total + option.$2);
      var index = 0;
      while (index < deck.length - 1 && (pick -= deck[index].$2) >= 0) {
        index++;
      }
      hand.add(deck.removeAt(index).$1);
    }
    return hand;
  }

  /// La carta que elige el automático: con un solo corazón se cura; si no, la
  /// que más fuerza da.
  int get autoCard {
    const order = [
      ReboteCardKind.frost,
      ReboteCardKind.poison,
      ReboteCardKind.twin,
      ReboteCardKind.newBall,
      ReboteCardKind.fury,
      ReboteCardKind.fire,
      ReboteCardKind.ice,
      ReboteCardKind.levelUp,
      ReboteCardKind.big,
      ReboteCardKind.turbo,
      ReboteCardKind.heart,
    ];
    int rank(ReboteCard card) => card.kind == ReboteCardKind.heart && lives <= 1
        ? -1
        : order.indexOf(card.kind);
    var best = 0;
    for (var i = 1; i < cards.length; i++) {
      if (rank(cards[i]) < rank(cards[best])) best = i;
    }
    return best;
  }

  void choose(int index) {
    if (phase != RebotePhase.choosing || index >= cards.length) return;
    final card = cards[index];
    ReboteBall ball() => balls.firstWhere((ball) => ball.id == card.ball);
    switch (card.kind) {
      case ReboteCardKind.newBall:
        _addBall(card.fruit!, card.level);
      case ReboteCardKind.levelUp:
        ball().level += 2;
      case ReboteCardKind.fury:
        _fury *= 1.25;
      case ReboteCardKind.heart:
        lives++;
      case ReboteCardKind.turbo ||
          ReboteCardKind.big ||
          ReboteCardKind.ice ||
          ReboteCardKind.fire ||
          ReboteCardKind.twin ||
          ReboteCardKind.frost ||
          ReboteCardKind.poison:
        _take(card.block!, ReboteBlock.slotOf(card.kind)!);
    }
    cards.clear();
    phase = RebotePhase.preparing;
  }

  void giveUp() {
    if (phase != RebotePhase.over) phase = RebotePhase.over;
  }

  /// Diamantes que deja la corrida, ya sin lo que gasté en ella.
  int get reward {
    final base = cleared * 6 + defeated ~/ 3 + bosses * 30;
    final earned = base * (1 + _companionPower(ReboteSpecies.ferret));
    return earned.round() - spent;
  }
}
