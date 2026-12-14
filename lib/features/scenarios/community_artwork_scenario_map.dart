/// Local mapping from community artwork IDs to bundled scenario definitions.
///
/// The artwork IDs identify rows in Supabase's `community_artworks` catalog;
/// scenario IDs and their JSON assets remain local to the app.
abstract final class CommunityArtworkScenarioMap {
  static const fallbackScenarioId = 'sakura_garden';

  static const Map<String, String> scenarioIdsByArtworkId = {
    '387e9683-b452-410a-a5ed-cb658a67ceb7': 'apple_orchard',
    '5566f3af-a366-4993-8215-08ae6b80c782': 'birch_forest',
    'b8455937-31a8-4c39-a463-56265123c3fd': 'oak_forest',
    '00a04e58-d4e4-4b43-8072-f26ab17d6ae0': 'pine_forest',
    '83564c7a-e230-4e06-a274-6ca497527359': 'sakura_garden',
    '39522eee-a653-4574-838b-0dc440c840d8': 'willow_grove',
  };

  /// Bundled construction sprite used when a player places an unlocked
  /// community artwork in one of their home layouts.
  static const Map<String, String> constructionAssetIdsByArtworkId = {
    '387e9683-b452-410a-a5ed-cb658a67ceb7': 'apple_tree',
    '5566f3af-a366-4993-8215-08ae6b80c782': 'birch_tree',
    'b8455937-31a8-4c39-a463-56265123c3fd': 'oak_tree',
    '00a04e58-d4e4-4b43-8072-f26ab17d6ae0': 'pine_tree',
    '83564c7a-e230-4e06-a274-6ca497527359': 'sakura_classic',
    '39522eee-a653-4574-838b-0dc440c840d8': 'weeping_willow',
  };

  static String scenarioIdForArtwork(String artworkId) =>
      scenarioIdsByArtworkId[artworkId] ?? fallbackScenarioId;
}
