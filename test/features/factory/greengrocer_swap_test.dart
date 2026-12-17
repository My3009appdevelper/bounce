import 'dart:convert';

import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/floors/game_floor_catalog.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter_test/flutter_test.dart';

/// Deja la partida como se guardaba cuando la Verdulería tenía trigo y maíz.
Map<String, dynamic> _old(Object saved) =>
    jsonDecode(
          jsonEncode(
            saved,
          ).replaceAll('"garlic"', '"wheat"').replaceAll('"beet"', '"corn"'),
        )
        as Map<String, dynamic>;

Map<String, dynamic> _emptyHome() => {
  'selected_id': HomeLayoutRepository.layoutId(0),
  'layouts': [
    for (var index = 0; index < HomeLayoutRepository.layoutCount; index++)
      ScenarioDefinition(
        id: HomeLayoutRepository.layoutId(index),
        name: 'Home ${index + 1}',
        backgroundColor: '#87A85C',
        groundAsset: floorGroundAsset,
        seed: index + 1,
        objects: const [],
        worldSize: homeLayoutWorldSize,
      ).toJson(),
  ],
};

void main() {
  test('la Verdulería lleva ajo y betabel en lugar de trigo y maíz', () {
    final products = Progress().catalog.floors[1].products;

    expect(products.first.id, 'garlic');
    expect(products[13].id, 'beet');
    expect(products, hasLength(15));
  });

  test('una partida con trigo y maíz sigue con ajo y betabel', () {
    final progress = Progress()..harvests = 1;
    final garlic = progress.catalog.floors[1].products.first;
    while (!progress.isArtworkComplete(garlic)) {
      progress.creditAwayBounces(progress.currentStand, 100);
    }
    progress.specialUnits['beet'] = 2;

    final local = Progress.fromJson(
      _old(progress.toJson()),
      version: SaveStore.currentVersion,
    );
    final cloud = PlayerSaveSnapshot.fromJson(
      _old(
        PlayerSaveSnapshot.capture(
          progress: progress,
          homeState: _emptyHome(),
        ).toJson(),
      ),
    ).restoreProgress();

    for (final restored in [local, cloud]) {
      expect(restored.isArtworkComplete(garlic), isTrue);
      expect(restored.specialUnits['beet'], 2);
      expect(
        restored.fruitStands.map((stand) => stand.art.id),
        contains('garlic'),
      );
    }
  });

  test('la Frutería y la Verdulería usan su suelo nuevo', () {
    expect(
      gameFloorById('fruit-shop').groundAsset,
      endsWith('suelo_fruteria.webp'),
    );
    expect(gameFloorById('farm').groundAsset, endsWith('suelo_verduleria.webp'));
  });
}
