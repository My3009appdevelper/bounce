import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalog/pet_catalog.dart';

const maxVisiblePetActors = 100;

int petRoamingActorSeed(String id, int index) {
  var hash = 0;
  for (final codeUnit in id.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x7fffffff;
  }
  return (hash + index * 0x45d9f3b) & 0x7fffffff;
}

/// Shared roaming behavior used by Home and scenario scenes.
class PetRoamingActor {
  PetRoamingActor(this.pet, {required math.Random random}) : _random = random;

  final PetDefinition pet;
  final math.Random _random;
  double x = 0;
  double y = 0;
  double directionX = 1;
  double directionY = 0;
  bool right = true;
  bool initialized = false;
  PetAction action = PetAction.idle;
  double elapsed = 0;
  double duration = 2;
  bool _entering = false;
  bool _resumeEntering = false;
  double _entryDelay = 0;

  Offset get position => Offset(x, y);

  /// Si los pies están dentro de alguno de [obstacles].
  bool standsOn(Size bounds, List<Rect> obstacles) =>
      _blocked(x, y, renderSize(bounds), obstacles);

  /// Si apareció o quedó encima de un mueble, la pasa a un lugar libre.
  /// Devuelve si la movió.
  bool moveOff(Size bounds, List<Rect> obstacles) {
    if (!standsOn(bounds, obstacles)) return false;
    final size = renderSize(bounds);
    for (var attempt = 0; attempt < 256; attempt++) {
      final nextX = _randomBetween(0, bounds.width - size);
      final nextY = _randomBetween(0, bounds.height - size);
      if (_blocked(nextX, nextY, size, obstacles)) continue;
      x = nextX;
      y = nextY;
      return true;
    }
    return false;
  }

  double renderSize(Size bounds) => math
      .min(pet.displaySize, math.min(bounds.width, bounds.height))
      .toDouble();

  double feetY(Size bounds) => y + renderSize(bounds);

  Rect boundsIn(Size bounds) {
    final size = renderSize(bounds);
    return Rect.fromLTWH(x, y, size, size);
  }

  void initialize(Size bounds) {
    final size = renderSize(bounds);
    x = _random.nextDouble() * math.max(0.0, bounds.width - size);
    y = _random.nextDouble() * math.max(0.0, bounds.height - size);
    initialized = true;
    _next();
  }

  Rect initializeInWorld(
    Size bounds, {
    List<Rect> obstacles = const [],
    List<Rect> occupied = const [],
    Rect? walkableBounds,
  }) {
    final size = renderSize(bounds);
    final allowed = _worldArea(bounds, walkableBounds);
    final area = Rect.fromLTRB(
      allowed.left,
      allowed.top,
      math.max(allowed.left, allowed.right - size),
      math.max(allowed.top, allowed.bottom - size),
    );
    final position = _findSafePosition(
      area,
      size,
      obstacles: obstacles,
      occupied: occupied,
    );
    x = position.dx;
    y = position.dy;
    initialized = true;
    _next();
    return boundsIn(bounds);
  }

  Rect initializeEntering(
    Size bounds, {
    List<Rect> obstacles = const [],
    List<Rect> occupied = const [],
    double maxStartDelay = 0,
    Rect? walkableBounds,
  }) {
    final size = renderSize(bounds);
    final region = _worldArea(bounds, walkableBounds);
    final inset = walkableBounds == null
        ? 0.0
        : math.min(size, math.min(region.width, region.height) / 4);
    final targetArea = Rect.fromLTRB(
      region.left + inset,
      region.top + inset,
      math.max(region.left + inset, region.right - size - inset),
      math.max(region.top + inset, region.bottom - size - inset),
    );
    final target = _findSafePosition(
      targetArea,
      size,
      obstacles: obstacles,
      occupied: occupied,
    );

    const edges = [0, 1, 2, 3];
    switch (edges[_random.nextInt(edges.length)]) {
      case 0:
        x = walkableBounds == null ? -size : region.left;
        y = _randomBetween(region.top, region.bottom - size);
      case 1:
        x = walkableBounds == null ? bounds.width : region.right - size;
        y = _randomBetween(region.top, region.bottom - size);
      case 2:
        x = _randomBetween(region.left, region.right - size);
        y = walkableBounds == null ? -size : region.top;
      default:
        x = _randomBetween(region.left, region.right - size);
        y = walkableBounds == null ? bounds.height : region.bottom - size;
    }
    final direction = target - Offset(x, y);
    final distance = direction.distance;
    directionX = direction.dx / distance;
    directionY = direction.dy / distance;
    right = directionX > .05;
    initialized = true;
    _entering = true;
    _entryDelay = _random.nextDouble() * math.max(0.0, maxStartDelay);
    _start(PetAction.walk, double.infinity);
    return Rect.fromLTWH(target.dx, target.dy, size, size);
  }

  Offset _findSafePosition(
    Rect area,
    double size, {
    required List<Rect> obstacles,
    required List<Rect> occupied,
  }) {
    Offset? clearOfObstacles;
    Offset? fallback;
    for (var attempt = 0; attempt < 256; attempt++) {
      final candidate = Offset(
        _randomBetween(area.left, area.right),
        _randomBetween(area.top, area.bottom),
      );
      final bounds = Rect.fromLTWH(candidate.dx, candidate.dy, size, size);
      fallback ??= candidate;
      if (obstacles.any((obstacle) => bounds.overlaps(obstacle.inflate(1)))) {
        continue;
      }
      clearOfObstacles ??= candidate;
      if (occupied.any((other) => bounds.inflate(8).overlaps(other))) continue;
      return candidate;
    }
    return clearOfObstacles ?? fallback ?? Offset(area.left, area.top);
  }

  double _randomBetween(double minimum, double maximum) =>
      minimum + _random.nextDouble() * math.max(0.0, maximum - minimum);

  void resize(Size previous, Size next) {
    final previousSize = renderSize(previous);
    final nextSize = renderSize(next);
    final oldLimitX = math.max(0.0, previous.width - previousSize);
    final oldLimitY = math.max(0.0, previous.height - previousSize);
    final newLimitX = math.max(0.0, next.width - nextSize);
    final newLimitY = math.max(0.0, next.height - nextSize);
    x = oldLimitX == 0 ? 0 : x / oldLimitX * newLimitX;
    y = oldLimitY == 0 ? 0 : y / oldLimitY * newLimitY;
  }

  void update(
    double dt,
    Size bounds, {
    List<Rect> obstacles = const [],
    Rect? walkableBounds,
  }) {
    if (_entryDelay > 0) {
      _entryDelay = math.max(0.0, _entryDelay - dt);
      if (_entryDelay > 0) return;
    }
    elapsed += dt;
    if (action == PetAction.walk) {
      final size = renderSize(bounds);
      final allowed = _worldArea(bounds, walkableBounds);
      final minimumX = allowed.left;
      final minimumY = allowed.top;
      final limitX = math.max(minimumX, allowed.right - size);
      final limitY = math.max(minimumY, allowed.bottom - size);
      final distance = pet.speed * dt;
      var nextX = x + directionX * distance;
      var nextY = y + directionY * distance;

      if (!_entering || walkableBounds != null) {
        if (nextX >= limitX) {
          nextX = limitX;
          directionX = -directionX.abs();
        } else if (nextX <= minimumX) {
          nextX = minimumX;
          directionX = directionX.abs();
        }
        if (nextY >= limitY) {
          nextY = limitY;
          directionY = -directionY.abs();
        } else if (nextY <= minimumY) {
          nextY = minimumY;
          directionY = directionY.abs();
        }
      }

      if (obstacles.isNotEmpty && _blocked(nextX, nextY, size, obstacles)) {
        if (_entering) {
          _redirectIntoScene(bounds, distance, size, obstacles);
        } else {
          final horizontalBlocked = _blocked(nextX, y, size, obstacles);
          final verticalBlocked = _blocked(x, nextY, size, obstacles);
          if (horizontalBlocked || (!horizontalBlocked && !verticalBlocked)) {
            directionX = -directionX;
          }
          if (verticalBlocked || (!horizontalBlocked && !verticalBlocked)) {
            directionY = -directionY;
          }
        }
      } else {
        x = nextX;
        y = nextY;
        if (_entering && x >= 0 && x <= limitX && y >= 0 && y <= limitY) {
          _entering = false;
          _next();
        }
      }
      if (directionX.abs() > .05) right = directionX > 0;
    }
    if (elapsed >= duration) {
      if (_resumeEntering) {
        _resumeEntering = false;
        _start(PetAction.walk, double.infinity);
      } else if (!_entering) {
        _next();
      }
    }
  }

  void tap() {
    _resumeEntering = _entering;
    _start(
      action == PetAction.sleep ? PetAction.surprise : PetAction.happy,
      1.2,
    );
  }

  bool _blocked(double x, double y, double size, List<Rect> obstacles) {
    final radius = size * .18;
    final feet = Offset(x + size / 2, y + size - radius);
    return obstacles.any((obstacle) => obstacle.inflate(radius).contains(feet));
  }

  void _redirectIntoScene(
    Size bounds,
    double distance,
    double size,
    List<Rect> obstacles,
  ) {
    final inward = Offset(bounds.width / 2 - x, bounds.height / 2 - y);
    for (var attempt = 0; attempt < 12; attempt++) {
      _chooseDirection();
      if (directionX * inward.dx + directionY * inward.dy < 0) {
        directionX = -directionX;
        directionY = -directionY;
      }
      if (!_blocked(
        x + directionX * distance,
        y + directionY * distance,
        size,
        obstacles,
      )) {
        return;
      }
    }
    final length = inward.distance;
    if (length > 0) {
      directionX = inward.dx / length;
      directionY = inward.dy / length;
      right = directionX > .05;
    }
  }

  void _chooseDirection() {
    final angle = _random.nextDouble() * 2 * math.pi;
    directionX = math.cos(angle);
    directionY = math.sin(angle);
    if (directionX.abs() > .05) right = directionX > 0;
  }

  void _next() {
    if (action == PetAction.lieDown) {
      _start(PetAction.sleep, 5 + _random.nextDouble() * 8);
      return;
    }
    final roll = _random.nextInt(100);
    // Quien solo camina o se para (los visitantes) pasea casi todo el tiempo.
    if (!pet.clips.containsKey(PetAction.sit)) {
      if (action == PetAction.walk && roll < 25) {
        _start(PetAction.idle, 1.2);
      } else {
        _chooseDirection();
        _start(PetAction.walk, 2 + _random.nextDouble() * 3);
      }
      return;
    }
    if (roll < 45) {
      _chooseDirection();
      _start(PetAction.walk, 2 + _random.nextDouble() * 3);
    } else if (roll < 65) {
      _start(PetAction.idle, 2);
    } else if (roll < 80) {
      _start(PetAction.sit, 2);
    } else if (roll < 92) {
      _start(PetAction.eat, 2);
    } else {
      _start(PetAction.lieDown, .6);
    }
  }

  void _start(PetAction next, double nextDuration) {
    // Quien no tiene ese movimiento (los visitantes) se queda de pie.
    action = pet.clips.containsKey(next) ? next : PetAction.idle;
    elapsed = 0;
    duration = nextDuration;
  }

  Rect _worldArea(Size bounds, Rect? allowed) {
    final world = Offset.zero & bounds;
    if (allowed == null) return world;
    final intersection = allowed.intersect(world);
    if (intersection.isEmpty) {
      return Rect.fromLTWH(world.center.dx, world.center.dy, 0, 0);
    }
    return intersection;
  }
}
