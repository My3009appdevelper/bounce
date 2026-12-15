import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../factory/domain/progress.dart';
import 'home_floor_catalog.dart';
import 'home_object_catalog.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../factory/domain/special_ball_balance.dart';

class HomeSpecialBall {
  const HomeSpecialBall({
    required this.floorId,
    required this.art,
    required this.level,
    this.ballIds = const [],
  });

  final String floorId;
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

typedef HomeBallKey = ({String floorId, String artId, int level, int index});

class HomeSimulation {
  HomeSimulation(this.progress) {
    for (final pet in homePets) {
      final pixels = progress.homeConstruction(pet.id);
      _construction[pet.id] = ValueNotifier<int>(pixels);
      if (pet.levelAt(pixels) >= 1) _unlocked.add(pet.id);
    }
    for (final object in homeUnlockableObjects) {
      final pixels = progress.homeObjectConstruction(object.assetId);
      _homeObjectConstruction[object.assetId] = ValueNotifier<int>(pixels);
      final pet = petForId(object.petId);
      if (pet != null && isUnlocked(pet) && pixels >= pet.basePixels) {
        _unlockedHomeObjectAssetIds.add(object.assetId);
      }
    }
  }
  final Progress progress;
  final roster = ValueNotifier<int>(0);
  final repaint = ValueNotifier<int>(0);
  final _construction = <String, ValueNotifier<int>>{};
  final _unlocked = <String>{};
  final _homeObjectConstruction = <String, ValueNotifier<int>>{};
  final _unlockedHomeObjectAssetIds = <String>{};
  final _workingCommunityPetIds = <String>{};
  final unlockedPets = ValueNotifier<int>(0);
  final unlockedHomeObjects = ValueNotifier<int>(0);
  late final homeLandExpansionLevel = ValueNotifier<int>(
    progress.homeLandExpansionLevel,
  );
  ValueNotifier<int> constructionFor(PetDefinition pet) =>
      _construction[pet.id]!;
  ValueNotifier<int> homeObjectConstructionFor(String assetId) =>
      _homeObjectConstruction[assetId]!;
  bool isUnlocked(PetDefinition pet) => _unlocked.contains(pet.id);
  bool isHomeObjectUnlocked(String assetId) =>
      _unlockedHomeObjectAssetIds.contains(assetId);
  Set<String> get unlockedHomeObjectAssetIds =>
      Set.unmodifiable(_unlockedHomeObjectAssetIds);

  void initializeHomeLandProgress(int level) {
    progress.initializeHomeLandProgress(level);
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
  }

  void migrateHomeLandProgress({
    required int level,
    required int purchasedExpansionCount,
  }) {
    progress.migrateHomeLandProgress(
      level: level,
      purchasedExpansionCount: purchasedExpansionCount,
    );
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
  }

  bool buyHomeLandExpansion({required int maxLevel}) {
    if (!progress.buyHomeLandExpansion(maxLevel: maxLevel)) return false;
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
    repaint.value++;
    return true;
  }

  void setWorkingCommunityPetIds(Set<String> petIds) {
    if (_workingCommunityPetIds.length == petIds.length &&
        _workingCommunityPetIds.containsAll(petIds)) {
      return;
    }
    _workingCommunityPetIds
      ..clear()
      ..addAll(petIds);
  }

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
  List<HomeBallKey> keys = [];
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
    final nextKeys = [
      for (final (index, ball) in next.indexed)
        (
          floorId: ball.floorId,
          artId: ball.art.id,
          level: ball.level,
          index: index,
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
    final impactsByFloor = {
      for (final floor in homeFloorDefinitions)
        floor.id: area.isEmpty
            ? 0
            : impactValue(area, seconds, seconds + dt, floorId: floor.id),
    };
    final progressingPetsByFloor = {
      for (final floor in homeFloorDefinitions)
        floor.id: [
          for (final pet in floor.pets)
            if (isAvailable(pet)) pet,
        ],
    };
    final petsInHome = {
      for (final floor in homeFloorDefinitions)
        for (final pet in floor.pets)
          if (isUnlocked(pet) && !_workingCommunityPetIds.contains(pet.id))
            pet.id,
    };

    seconds += dt;
    for (final floor in homeFloorDefinitions) {
      final value = impactsByFloor[floor.id] ?? 0;
      if (value <= 0) continue;

      // Snapshot eligibility before applying this frame's impacts. Pets that
      // become available from this credit start progressing on the next tick.
      for (final pet in progressingPetsByFloor[floor.id]!) {
        progress.creditHomeConstruction(pet.id, value, pet.basePixels);
        final pixels = progress.homeConstruction(pet.id);
        constructionFor(pet).value = pixels;
        if (pixels >= pet.basePixels && _unlocked.add(pet.id)) {
          unlockedPets.value++;
        }
      }

      for (final object in homeUnlockableObjects) {
        if (!floor.petIds.contains(object.petId)) continue;
        if (!petsInHome.contains(object.petId)) continue;
        final pet = petForId(object.petId);
        if (pet == null ||
            progress.homeObjectConstruction(object.assetId) >= pet.basePixels) {
          continue;
        }
        progress.creditHomeObjectConstruction(
          object.assetId,
          value,
          pet.basePixels,
        );
        final pixels = progress.homeObjectConstruction(object.assetId);
        _homeObjectConstruction[object.assetId]!.value = pixels;
        if (pixels >= pet.basePixels &&
            _unlockedHomeObjectAssetIds.add(object.assetId)) {
          unlockedHomeObjects.value++;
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
    for (final notifier in _homeObjectConstruction.values) {
      notifier.dispose();
    }
    unlockedPets.dispose();
    unlockedHomeObjects.dispose();
    homeLandExpansionLevel.dispose();
    roster.dispose();
  }

  List<HomeSpecialBall> availableBalls() => _collectBalls();

  List<HomeSpecialBall> _collectBalls() {
    final result = <HomeSpecialBall>[];

    for (final homeFloor in homeFloorDefinitions) {
      final selectedArtIds = homeFloor.specialBallArtIds.toSet();
      if (selectedArtIds.isEmpty) continue;
      final counts = <PixelArt, int>{};

      void addBall(PixelArt art) {
        counts.update(art, (count) => count + 1, ifAbsent: () => 1);
      }

      for (final factoryFloor in progress.catalog.floors.take(
        progress.arenaLevel,
      )) {
        for (final art in factoryFloor.products) {
          if (selectedArtIds.contains(art.id) &&
              progress.isArtworkComplete(art)) {
            addBall(art);
          }
        }

        for (final ball in progress.specialBalls(factoryFloor)) {
          if (selectedArtIds.contains(ball.art.id)) addBall(ball.art);
        }
      }

      for (final entry in counts.entries) {
        final unitIds = [
          for (var index = 0; index < entry.value; index++)
            '${homeFloor.id}:${entry.key.id}:unit:$index',
        ];
        final levels = SpecialBallBalance.merge(unitIds.length);
        var cursor = 0;

        for (final level in levels) {
          final required = SpecialBallBalance.requiredBalls(level);
          result.add(
            HomeSpecialBall(
              floorId: homeFloor.id,
              art: entry.key,
              level: level,
              ballIds: unitIds.sublist(cursor, cursor + required),
            ),
          );
          cursor += required;
        }
      }
    }

    return result;
  }

  List<HomeSpecialBall> ballsForFloor(String floorId) => [
    for (final ball in balls)
      if (ball.floorId == floorId) ball,
  ];

  List<HomeBallKey> keysForFloor(String floorId) => [
    for (final key in keys)
      if (key.floorId == floorId) key,
  ];

  static ({Offset start, Offset velocity}) pathFor(HomeBallKey key) {
    final random = math.Random(
      Object.hash(key.artId, key.level, key.index, 67),
    );

    final level = key.level;

    final speed = SpecialBallBalance.speedAt(level);

    return (
      start: Offset(random.nextDouble(), random.nextDouble()),
      velocity: Offset.fromDirection(random.nextDouble() * 2 * math.pi, speed),
    );
  }

  // Count every wall crossing of the same reflected trajectory used to paint.
  int impactValue(Size area, double from, double to, {String? floorId}) {
    if (to <= from) return 0;
    var total = 0;
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      if (floorId != null && key.floorId != floorId) continue;
      final diameter = diameterFor(key.level, area);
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
      total += hits * SpecialBallBalance.valueAt(key.level);
    }
    return total;
  }

  static double reflect(double position, double length) {
    if (length <= 0) return 0;
    final folded = position % (2 * length);
    return folded <= length ? folded : 2 * length - folded;
  }
}
