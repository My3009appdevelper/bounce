import 'dart:collection';
import 'dart:math' as math;

import '../../settings/domain/game_balance.dart';
import '../catalog/floor_catalog.dart';
import 'planting_bed.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../domain/progress.dart';

typedef ArenaPoint = math.Point<double>;
typedef BounceListener =
    void Function(StandArena arena, int wall, MovingBall ball);

double _dot(ArenaPoint a, ArenaPoint b) => a.x * b.x + a.y * b.y;

class ArenaWall {
  ArenaWall(this.start, this.end) {
    final edge = end - start;
    outward = ArenaPoint(edge.y, -edge.x) * (1 / edge.magnitude);
  }

  final ArenaPoint start;
  final ArenaPoint end;
  late final ArenaPoint outward;
}

class MovingBall {
  MovingBall(this.velocity, this.colored, this.weight);

  ArenaPoint position = const ArenaPoint(0, 0);
  ArenaPoint velocity;
  final ColoredBall colored;
  int weight;
  double get radius => ArenaSimulation.radius * (weight > 1 ? 2 : 1);
}

class StandArena {
  StandArena(this.stand, this.plot, double speed, this._launchAngle) {
    const points = PlantingBed.physicsVertices;
    walls = List.generate(
      points.length,
      (index) => ArenaWall(points[index], points[(index + 1) % points.length]),
    );
    syncFleet(speed);
  }

  final FruitStand stand;
  final BedPlot plot;
  final double _launchAngle;
  late final List<ArenaWall> walls;
  final balls = <MovingBall>[];
  int _launches = 0;

  /// Rebotes por segundo de todas sus bolas. Rebotar no lo cambia, así que solo
  /// se vuelve a sacar cuando cambia la flota.
  double? _rate;

  /// Fracción de rebote que falta por acreditar mientras no se ve.
  double _pending = 0;

  void syncFleet(double speed) {
    _rate = null;
    final previous = <Pigment, Queue<MovingBall>>{};
    for (final ball in balls) {
      previous.putIfAbsent(ball.colored.pigment, Queue.new).add(ball);
    }
    balls.clear();

    for (final entry in stand.physicalFleet) {
      final candidates = previous[entry.ball.pigment];
      final ball = candidates != null && candidates.isNotEmpty
          ? candidates.removeFirst()
          : _launch(entry.ball, entry.weight);
      ball.weight = entry.weight;
      final targetSpeed = speed;
      ball.velocity = ball.velocity * (targetSpeed / ball.velocity.magnitude);
      balls.add(ball);
    }
  }

  MovingBall _launch(ColoredBall colored, int weight) {
    final angle = _launchAngle + _launches++ * 2.39996;
    return MovingBall(
      ArenaPoint(math.cos(angle), math.sin(angle)),
      colored,
      weight,
    );
  }
}

/// Shared by the game renderer and repeatable balance simulations.
class ArenaSimulation {
  ArenaSimulation(this.progress, {double launchAngle = .42})
    : _launchAngle = launchAngle {
    syncArena();
  }

  static const radius = 0.036;
  static const maxStep = 0.05;
  final Progress progress;
  final double _launchAngle;
  final _arenas = <StandArena>[];
  late final List<StandArena> arenas = UnmodifiableListView(_arenas);
  final _byStand = <FruitStand, StandArena>{};
  final _floorBoards = <FloorDefinition, FloorBuildArena>{};
  FloorBuildArena floorBoard(FloorDefinition floor) =>
      _floorBoards.putIfAbsent(floor, () => FloorBuildArena(floor));

  List<ArenaWall> get walls => _byStand[progress.currentStand]!.walls;
  List<MovingBall> get balls => _byStand[progress.currentStand]!.balls;

  /// Rebotes por segundo de un puesto, contando el peso de cada bola y sin
  /// boosts. Sirve para calcular lo ganado sin estar.
  double bouncesPerSecond(FruitStand stand) {
    final arena = _byStand[stand];
    return arena == null ? 0 : _rateOf(arena);
  }

  double _rateOf(StandArena arena) {
    if (arena._rate case final rate?) return rate;
    const corners = PlantingBed.physicsVertices;
    var total = 0.0;
    for (final ball in arena.balls) {
      final width = corners[1].x - corners[0].x - 2 * ball.radius;
      final height = corners[2].y - corners[1].y - 2 * ball.radius;
      total +=
          (ball.velocity.x.abs() / width + ball.velocity.y.abs() / height) *
          ball.weight;
    }
    return arena._rate = total;
  }

  double harvestsPerMinute(FruitStand stand) {
    final arena = _byStand[stand];
    if (arena == null || !progress.isArtworkComplete(stand.art)) return 0;

    // In a rectangular bed, each velocity axis crosses its own playable span.
    const corners = PlantingBed.physicsVertices;
    var pixelsPerSecond = 0.0;
    for (final ball in arena.balls) {
      final width = corners[1].x - corners[0].x - 2 * ball.radius;
      final height = corners[2].y - corners[1].y - 2 * ball.radius;
      final bounces =
          ball.velocity.x.abs() / width + ball.velocity.y.abs() / height;
      pixelsPerSecond += bounces * ball.weight * stand.pigmentMultiplier;
    }
    return pixelsPerSecond *
        progress.harvestMultiplier(progress.catalog.floorOf(stand.art)) *
        progress.productiveSpeedMultiplier *
        60 /
        stand.art.canvasCells;
  }

  void syncArena() {
    if (_arenas.length == progress.fruitStands.length) return;
    for (final stand in progress.fruitStands) {
      _byStand.putIfAbsent(
        stand,
        () => StandArena(
          stand,
          progress.catalog.plotOf(stand.art),
          progress.speedAt(stand),
          _launchAngle,
        ),
      );
    }
    _arenas
      ..clear()
      ..addAll(progress.fruitStands.map((stand) => _byStand[stand]!));
  }

  void applyBalance(GameBalance balance) {
    progress.applyBalance(balance);
    _updateVelocities();
  }

  void _updateVelocities() {
    for (final arena in arenas) {
      _updateArenaVelocity(arena);
    }
  }

  void _updateArenaVelocity(StandArena arena) =>
      arena.syncFleet(progress.speedAt(arena.stand));

  bool buy(Upgrade upgrade, {FruitStand? stand}) {
    final target = stand ?? progress.currentStand;
    if (!progress.buy(upgrade, stand: target)) return false;
    if (upgrade == Upgrade.ball) {
      _updateArenaVelocity(_byStand[target]!);
    }
    return true;
  }

  bool buyBallPaying(FruitStand stand, BigInt cost) {
    if (!progress.buyBallPaying(stand, cost)) return false;
    _updateArenaVelocity(_byStand[stand]!);
    return true;
  }

  /// Avanza [seconds]. Con [visibleFloor], solo las bolas de ese piso se mueven;
  /// los demás ganan lo mismo por su ritmo de rebotes, sin calcular choques.
  ({bool completed, bool backgroundChanged, BigInt floorGold}) step(
    double seconds, {
    BounceListener? onBounce,
    FloorDefinition? visibleFloor,
  }) {
    var completed = false;
    for (final arena in arenas) {
      if (visibleFloor != null &&
          progress.catalog.floorOf(arena.stand.art) != visibleFloor) {
        if (_credit(arena, seconds * progress.productiveSpeedMultiplier)) {
          completed = true;
        }
        continue;
      }
      for (final ball in arena.balls) {
        if (_move(
          arena,
          ball,
          seconds * progress.productiveSpeedMultiplier,
          onBounce,
        )) {
          completed = true;
          break;
        }
      }
    }
    var backgroundChanged = false;
    final beforeFloorGold = progress.coins;
    for (final floor
        in progress.catalog.floors.take(progress.arenaLevel).toList()) {
      if (floorBoard(floor).advance(progress, seconds)) {
        backgroundChanged = true;
      }
    }
    syncArena();
    return (
      completed: completed,
      backgroundChanged: backgroundChanged,
      floorGold: progress.coins - beforeFloorGold,
    );
  }

  bool _credit(StandArena arena, double seconds) {
    arena._pending += _rateOf(arena) * seconds;
    final bounces = arena._pending.floor();
    if (bounces <= 0) return false;
    arena._pending -= bounces;
    return progress.creditBounce(
      arena.balls.first.colored.pigment,
      stand: arena.stand,
      weight: bounces,
    );
  }

  // Sweep the ball center against the polygon inset by its radius.
  bool _move(
    StandArena arena,
    MovingBall ball,
    double remaining,
    BounceListener? onBounce,
  ) {
    final walls = arena.walls;
    for (var collision = 0; collision < 12 && remaining > 0; collision++) {
      int? hit;
      var travel = remaining;
      for (var index = 0; index < walls.length; index++) {
        final wall = walls[index];
        final approach = _dot(ball.velocity, wall.outward);
        if (approach <= 0) continue;
        final clearance =
            (wall.start.x - ball.position.x) * wall.outward.x +
            (wall.start.y - ball.position.y) * wall.outward.y -
            ball.radius;
        final time = math.max(0.0, clearance / approach);
        if (time <= travel) {
          hit = index;
          travel = time;
        }
      }
      ball.position += ball.velocity * travel;
      if (hit == null) break;

      remaining -= travel;
      final normal = walls[hit].outward;
      ball.position -= normal * 1e-9;
      ball.velocity -= normal * (2 * _dot(ball.velocity, normal));
      final completed = progress.creditBounce(
        ball.colored.pigment,
        stand: arena.stand,
        weight: ball.weight,
      );
      onBounce?.call(arena, hit, ball);
      if (completed) return true;
    }
    return false;
  }
}

class FloorBuildArena {
  FloorBuildArena(this.floor);

  static const halfWidth = .5;
  static const halfHeight = .75;

  final FloorDefinition floor;
  final balls = <MovingBall>[];

  bool advance(Progress progress, double seconds) {
    final specials = progress.specialBalls(floor).toList();
    if (balls.length != specials.length) {
      balls.clear();
      void add(ColoredBall color, int weight) {
        final angle = .42 + balls.length * 2.39996;
        balls.add(
          MovingBall(
            ArenaPoint(math.cos(angle) * .48, math.sin(angle) * .48),
            color,
            weight,
          ),
        );
      }

      for (final special in specials) {
        add(ColoredBall(special.pigment), special.weight);
      }
    }
    var changed = false;
    for (final ball in balls) {
      var x = ball.position.x + ball.velocity.x * seconds;
      var y = ball.position.y + ball.velocity.y * seconds;
      var vx = ball.velocity.x;
      var vy = ball.velocity.y;
      final width = halfWidth - ball.radius;
      final height = halfHeight - ball.radius;
      final hitX = x.abs() >= width;
      final hitY = y.abs() >= height;
      if (hitX) {
        x = x.sign * (2 * width - x.abs());
        vx = -vx;
      }
      if (hitY) {
        y = y.sign * (2 * height - y.abs());
        vy = -vy;
      }
      ball.position = ArenaPoint(x, y);
      ball.velocity = ArenaPoint(vx, vy);
      final hits = (hitX ? 1 : 0) + (hitY ? 1 : 0);
      for (var bounce = 0; bounce < hits; bounce++) {
        if (progress.creditBackgroundBounce(floor, weight: ball.weight)) {
          changed = true;
        }
      }
    }
    return changed;
  }
}
