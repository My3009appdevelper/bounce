import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../scenarios/scenario_definition.dart';

/// Home land is progression shared by all three saved Home layouts.
abstract final class HomeTerritory {
  static const maxExpansionLevel = 6;

  /// New players begin with a plot half the width and height of one standard
  /// biome background tile. Its dimensions do not change with the environment.
  static const startingAreaSize = Size(406.5, 627);

  static const _previousMaxExpansionLevel = 4;
  static const _previousStartingAreaSize = Size(813, 1254);

  static Rect boundsForLevel(Size worldSize, int level) {
    final progress =
        level.clamp(0, maxExpansionLevel).toDouble() / maxExpansionLevel;
    final width =
        startingAreaSize.width +
        (worldSize.width - startingAreaSize.width) * progress;
    final height =
        startingAreaSize.height +
        (worldSize.height - startingAreaSize.height) * progress;
    return Rect.fromCenter(
      center: Offset(worldSize.width / 2, worldSize.height / 2),
      width: width,
      height: height,
    );
  }

  /// Maps a save from the previous four-step system to the smallest new level
  /// that retains the same unlocked rectangle.
  static int levelPreservingPreviousArea(Size worldSize, int previousLevel) {
    final oldProgress =
        previousLevel.clamp(0, _previousMaxExpansionLevel).toDouble() /
        _previousMaxExpansionLevel;
    final oldWidth =
        _previousStartingAreaSize.width +
        (worldSize.width - _previousStartingAreaSize.width) * oldProgress;
    final oldHeight =
        _previousStartingAreaSize.height +
        (worldSize.height - _previousStartingAreaSize.height) * oldProgress;

    int levelsFor(double oldSize, double newSize, double worldDimension) {
      if (oldSize <= newSize) return 0;
      if (worldDimension <= newSize) return maxExpansionLevel;
      return (((oldSize - newSize) / (worldDimension - newSize)) *
              maxExpansionLevel)
          .ceil();
    }

    return math
        .max(
          levelsFor(oldWidth, startingAreaSize.width, worldSize.width),
          levelsFor(oldHeight, startingAreaSize.height, worldSize.height),
        )
        .clamp(0, maxExpansionLevel)
        .toInt();
  }

  static bool containsObject(ScenarioObject object, Size worldSize, int level) {
    final allowed = boundsForLevel(worldSize, level);
    final anchor = Offset(
      object.x * worldSize.width,
      object.y * worldSize.height,
    );
    if (!allowed.contains(anchor)) return false;
    final collision = object.collisionRectIn(worldSize);
    return collision == null ||
        (collision.left >= allowed.left &&
            collision.top >= allowed.top &&
            collision.right <= allowed.right &&
            collision.bottom <= allowed.bottom);
  }

  /// Existing Home layouts keep all land they already use on first upgrade.
  static int levelRequiredBy(Iterable<ScenarioDefinition> layouts) {
    for (var level = 0; level <= maxExpansionLevel; level++) {
      if (layouts.every(
        (layout) => layout.objects.every(
          (object) => containsObject(object, layout.worldSize, level),
        ),
      )) {
        return level;
      }
    }
    return maxExpansionLevel;
  }
}

class HomeTerritoryViolation implements Exception {
  const HomeTerritoryViolation();
}
