import '../community/community_artwork_catalog.dart';

/// Vista de escenarios y construcciones del hogar para las obras comunitarias.
///
/// Todo sale de [CommunityArtworkCatalog]: los ids son locales y estables, y
/// los escenarios y construcciones son archivos incluidos en la app.
abstract final class CommunityArtworkScenarioMap {
  static const fallbackScenarioId = 'sakura_garden';

  static Map<String, String> get scenarioIdsByArtworkId => {
    for (final artwork in CommunityArtworkCatalog.all)
      artwork.id: artwork.scenarioId,
  };

  /// Construcción local que se coloca en el hogar cuando el jugador desbloquea
  /// la obra comunitaria.
  static Map<String, String> get constructionAssetIdsByArtworkId => {
    for (final artwork in CommunityArtworkCatalog.all)
      artwork.id: artwork.constructionAssetId,
  };

  static String scenarioIdForArtwork(String artworkId) =>
      CommunityArtworkCatalog.byId(artworkId)?.scenarioId ??
      fallbackScenarioId;
}
