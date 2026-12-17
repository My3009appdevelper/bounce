import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/community/community_artwork_catalog.dart';
import 'package:bounce_ball/features/community/models/community_artwork.dart';
import 'package:bounce_ball/features/scenarios/community_artwork_scenario_map.dart';

void main() {
  test('catalog ids are unique and every image is bundled locally', () {
    final ids = CommunityArtworkCatalog.all.map((artwork) => artwork.id);
    expect(ids.toSet().length, ids.length);
    for (final artwork in CommunityArtworkCatalog.all) {
      expect(artwork.imagePath, startsWith('assets/'));
      expect(File(artwork.imagePath).existsSync(), isTrue, reason: artwork.id);
    }
  });

  test(
    'every community artwork maps to a scenario and a home construction',
    () {
      for (final artwork in CommunityArtworkCatalog.all) {
        expect(
          CommunityArtworkScenarioMap.scenarioIdsByArtworkId,
          containsPair(artwork.id, artwork.scenarioId),
        );
        expect(
          CommunityArtworkScenarioMap.constructionAssetIdsByArtworkId,
          containsPair(artwork.id, artwork.constructionAssetId),
        );
      }
    },
  );

  test('server row keeps only the id and required pixels', () {
    final artwork = CommunityArtwork.fromJson({
      'id': 'apple_tree',
      'required_pixels': 262144,
    });
    expect(artwork.name, 'Apple Tree');
    expect(artwork.description, 'Manzano');
    expect(artwork.imagePath, 'assets/images/comunidad/apple-tree-512.png');
    expect(artwork.width, 512);
    expect(artwork.requiredPixels, 262144);
  });

  test('unknown ids fall back to the server payload', () {
    final artwork = CommunityArtwork.fromJson({
      'id': 'future_tree',
      'name': 'Future Tree',
      'image_path': 'assets/images/hogar/arboles/future.png',
      'width': 256,
      'height': 256,
      'required_pixels': 65536,
    });
    expect(artwork.name, 'Future Tree');
    expect(artwork.width, 256);
    expect(artwork.requiredPixels, 65536);
  });
}
