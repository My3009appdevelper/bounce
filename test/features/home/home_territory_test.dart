import 'dart:math';

import 'package:bounce_ball/features/home/domain/home_territory.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/scene/pet_roaming_actor.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const worldSize = Size(2560, 2560);

  test('starter plot is smaller than a background tile and stays centered', () {
    final bounds = HomeTerritory.boundsForLevel(worldSize, 0);

    expect(bounds.width, 406.5);
    expect(bounds.height, 627);
    expect(bounds.center, const Offset(1280, 1280));
  });

  test('the last expansion unlocks the complete Home map', () {
    expect(
      HomeTerritory.boundsForLevel(worldSize, HomeTerritory.maxExpansionLevel),
      const Rect.fromLTWH(0, 0, 2560, 2560),
    );
  });

  test(
    'previous expansion levels keep their unlocked area after migration',
    () {
      expect(
        [
          for (var previousLevel = 0; previousLevel <= 4; previousLevel++)
            HomeTerritory.levelPreservingPreviousArea(worldSize, previousLevel),
        ],
        [2, 3, 4, 5, 6],
      );
    },
  );

  test('object placement is accepted only inside the unlocked rectangle', () {
    const inside = ScenarioObject(
      id: 'tree_inside',
      assetId: 'sakura_1',
      x: .5,
      y: .5,
    );
    const outside = ScenarioObject(
      id: 'tree_outside',
      assetId: 'sakura_1',
      x: .1,
      y: .5,
    );

    expect(HomeTerritory.containsObject(inside, worldSize, 0), isTrue);
    expect(HomeTerritory.containsObject(outside, worldSize, 0), isFalse);
  });

  test('pets enter from the unlocked edge and remain inside it', () {
    final allowed = HomeTerritory.boundsForLevel(worldSize, 0);
    final actor = PetRoamingActor(whiteHamster, random: Random(7));

    actor.initializeEntering(worldSize, walkableBounds: allowed);
    for (var step = 0; step < 100; step++) {
      actor.update(.05, worldSize, walkableBounds: allowed);
      final bounds = actor.boundsIn(worldSize);
      expect(bounds.left, greaterThanOrEqualTo(allowed.left));
      expect(bounds.top, greaterThanOrEqualTo(allowed.top));
      expect(bounds.right, lessThanOrEqualTo(allowed.right));
      expect(bounds.bottom, lessThanOrEqualTo(allowed.bottom));
    }
  });

  test(
    'existing Home layouts migrate to a level that preserves placements',
    () {
      final layouts = [
        for (var index = 0; index < 3; index++)
          ScenarioDefinition(
            id: 'home_layout_${index + 1}',
            name: 'Home ${index + 1}',
            backgroundColor: '#87A85C',
            groundAsset: 'assets/images/hogar/cespedes/cesped_sakura.webp',
            seed: index + 1,
            worldSize: worldSize,
            objects: index == 1
                ? const [
                    ScenarioObject(
                      id: 'tree_near_edge',
                      assetId: 'sakura_1',
                      x: .1,
                      y: .5,
                    ),
                  ]
                : const [],
          ),
      ];

      expect(HomeTerritory.levelRequiredBy(layouts), 5);
    },
  );
}
