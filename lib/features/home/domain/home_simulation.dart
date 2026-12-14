import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../factory/domain/progress.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../factory/domain/special_ball_balance.dart';

class HomeSpecialBall {
  const HomeSpecialBall({
    required this.art,
    required this.level,
    this.ballIds = const [],
  });

  final PixelArt art;
  final int level;
  final List<String> ballIds;

  // Cantidad de bolas originales que representa.
  int get equivalentBalls => SpecialBallBalance.requiredBalls(level);

  // Tamaño visual.
  double get sizeMultiplier => SpecialBallBalance.sizeAt(level);

  // Velocidad de movimiento.
  double get speed => SpecialBallBalance.speedAt(level);

  // Capacidad de construcción por impacto.
  int get value => SpecialBallBalance.valueAt(level);
}

class HomeSimulation {
  HomeSimulation(this.progress) {
    for (final pet in homePets) {
      final pixels = progress.homeConstruction(pet.id);
      _construction[pet.id] = ValueNotifier<int>(pixels);
      if (pet.levelAt(pixels) >= 1) _unlocked.add(pet.id);
    }
  }
  final Progress progress;
  final roster = ValueNotifier<int>(0);
  final repaint = ValueNotifier<int>(0);
  final _construction = <String, ValueNotifier<int>>{};
  final _unlocked = <String>{};
  final unlockedPets = ValueNotifier<int>(0);
  ValueNotifier<int> constructionFor(PetDefinition pet) =>
      _construction[pet.id]!;
  bool isUnlocked(PetDefinition pet) => _unlocked.contains(pet.id);
  bool isAvailable(PetDefinition pet) {
    final requiredId = pet.requiredPetId;
    if (requiredId == null) return true;
    final requiredPet = petForId(requiredId);
    if (requiredPet == null) return false;
    return requiredPet.levelAt(progress.homeConstruction(requiredPet.id)) >=
        pet.requiredPetLevel;
  }

  Size area = Size.zero;
  double seconds = 0;
  List<HomeSpecialBall> balls = [];
  List<(String, int, int)> keys = [];
  List<({Offset start, Offset velocity})> paths = [];

  static double corralHeight(Size size) =>
      math.min(size.height * .45, size.width * 941 / 1671 + 8);

  static Size corralFrame(Size size) {
    final width = math.max(
      0.0,
      math.min(size.width - 8, (corralHeight(size) - 8) * 1671 / 941),
    );
    return Size(width, width * 941 / 1671);
  }

  static Size corralArea(Size size) {
    final frame = corralFrame(size);
    return Size(frame.width * (1 - 420 / 1671), frame.height * (1 - 420 / 941));
  }

  static double diameterFor(int level, Size area) => math.min(
    16.5 / .85 * SpecialBallBalance.sizeAt(level),
    math.min(area.width, area.height),
  );

  void advance(double dt) {
    if (dt <= 0 || !dt.isFinite) {
      return;
    }

    final next = _collectBalls();
    final counts = <(String, int), int>{};
    final nextKeys = [
      for (final ball in next)
        (
          ball.art.id,
          ball.level,
          counts.update(
            (ball.art.id, ball.level),
            (count) => count + 1,
            ifAbsent: () => 0,
          ),
        ),
    ];
    final changed =
        nextKeys.length != keys.length ||
        nextKeys.indexed.any((entry) => entry.$2 != keys[entry.$1]);
    if (changed) {
      balls = next;
      keys = nextKeys;
      paths = keys.map(pathFor).toList(growable: false);
      roster.value++;
    }
    final value = area.isEmpty ? 0 : impactValue(area, seconds, seconds + dt);
    seconds += dt;
    if (value > 0) {
      // Snapshot eligibility before applying this frame's impacts. Pets that
      // become available from this credit start progressing on the next tick.
      final progressingPets = [
        for (final pet in homePets)
          if (isAvailable(pet)) pet,
      ];
      for (final pet in progressingPets) {
        progress.creditHomeConstruction(pet.id, value, pet.basePixels);
        final pixels = progress.homeConstruction(pet.id);
        constructionFor(pet).value = pixels;
        if (pixels >= pet.basePixels && _unlocked.add(pet.id)) {
          unlockedPets.value++;
        }
      }
    }
    repaint.value++;
  }

  void dispose() {
    repaint.dispose();
    for (final notifier in _construction.values) {
      notifier.dispose();
    }
    unlockedPets.dispose();
    roster.dispose();
  }

  List<HomeSpecialBall> availableBalls() => _collectBalls();

  List<HomeSpecialBall> _collectBalls() {
    // Contabilizar las unidades especiales por fruta. Cada unidad conserva un
    // identificador estable para que varias salas no puedan reservar la misma
    // bola local al mismo tiempo.
    final counts = <PixelArt, int>{};

    void addBall(PixelArt art) {
      counts.update(art, (count) => count + 1, ifAbsent: () => 1);
    }

    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      // Recompensas por completar frutas.
      for (final art in floor.products.where(progress.isArtworkComplete)) {
        addBall(art);
      }

      // Recompensas especiales de producción.
      for (final ball in progress.specialBalls(floor)) {
        addBall(ball.art);
      }
    }

    final result = <HomeSpecialBall>[];

    // Fusionar según los hitos de cada fruta.
    for (final entry in counts.entries) {
      final unitIds = [
        for (var index = 0; index < entry.value; index++)
          '${entry.key.id}:unit:$index',
      ];

      final levels = SpecialBallBalance.merge(unitIds.length);
      var cursor = 0;

      for (final level in levels) {
        final required = SpecialBallBalance.requiredBalls(level);
        result.add(
          HomeSpecialBall(
            art: entry.key,
            level: level,
            ballIds: unitIds.sublist(cursor, cursor + required),
          ),
        );
        cursor += required;
      }
    }

    return result;
  }

  static ({Offset start, Offset velocity}) pathFor((String, int, int) key) {
    final random = math.Random(Object.hash(key.$1, key.$2, key.$3, 67));

    final level = key.$2;

    final speed = SpecialBallBalance.speedAt(level);

    return (
      start: Offset(random.nextDouble(), random.nextDouble()),
      velocity: Offset.fromDirection(random.nextDouble() * 2 * math.pi, speed),
    );
  }

  // Count every wall crossing of the same reflected trajectory used to paint.
  int impactValue(Size area, double from, double to) {
    if (to <= from) return 0;
    var total = 0;
    for (var i = 0; i < keys.length; i++) {
      final diameter = diameterFor(keys[i].$2, area);
      final path = paths[i];
      int crossings(double length, double start, double velocity) {
        if (length <= 0 || velocity == 0) return 0;
        final a = start + velocity * from / length;
        final b = start + velocity * to / length;
        return velocity > 0 ? b.floor() - a.floor() : a.ceil() - b.ceil();
      }

      final hits =
          crossings(area.width - diameter, path.start.dx, path.velocity.dx) +
          crossings(area.height - diameter, path.start.dy, path.velocity.dy);
      total += hits * SpecialBallBalance.valueAt(keys[i].$2);
    }
    return total;
  }

  static double reflect(double position, double length) {
    if (length <= 0) return 0;
    final folded = position % (2 * length);
    return folded <= length ? folded : 2 * length - folded;
  }
}
