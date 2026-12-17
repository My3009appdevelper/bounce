/// Catálogo local de construcciones comunitarias.
///
/// Nombres, descripciones, imágenes, tamaños, escenarios y construcciones del
/// hogar viven en el cliente. Supabase solo conoce el id estable de cada obra
/// y `required_pixels`, el número que decide cuándo se completa.
class LocalCommunityArtwork {
  const LocalCommunityArtwork({
    required this.id,
    required this.name,
    required this.description,
    required this.imagePath,
    required this.size,
    required this.requiredPixels,
    required this.scenarioId,
    required this.constructionAssetId,
  });

  /// Id estable que se guarda en Supabase y en el progreso local.
  final String id;
  final String name;
  final String description;

  /// Ruta bajo `assets/`, sin Supabase Storage.
  final String imagePath;

  /// Ancho y alto de la imagen, que siempre es cuadrada.
  final int size;

  /// Píxeles que deben acumularse para completar la obra en Comunidad.
  final int requiredPixels;

  /// Escenario local que se abre al entrar a la sala.
  final String scenarioId;

  /// Construcción local que se coloca en el hogar cuando la obra está desbloqueada.
  final String constructionAssetId;
}

abstract final class CommunityArtworkCatalog {
  static const all = <LocalCommunityArtwork>[
    LocalCommunityArtwork(
      id: 'apple_tree',
      name: 'Apple Tree',
      description: 'Manzano',
      imagePath: 'assets/images/comunidad/apple-tree-512.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'apple_orchard',
      constructionAssetId: 'apple_tree',
    ),
    LocalCommunityArtwork(
      id: 'birch_tree',
      name: 'Birch Tree',
      description: 'Abedul',
      imagePath: 'assets/images/comunidad/birch-tree-512.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'birch_forest',
      constructionAssetId: 'birch_tree',
    ),
    LocalCommunityArtwork(
      id: 'oak_tree',
      name: 'Oak Tree',
      description: 'Roble',
      imagePath: 'assets/images/comunidad/oak-tree-512.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'oak_forest',
      constructionAssetId: 'oak_tree',
    ),
    LocalCommunityArtwork(
      id: 'pine_tree',
      name: 'Pine Tree',
      description: 'Pino',
      imagePath: 'assets/images/comunidad/pine-tree-512.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'pine_forest',
      constructionAssetId: 'pine_tree',
    ),
    LocalCommunityArtwork(
      id: 'sakura',
      name: 'Sakura',
      description: 'Primera construcción comunitaria',
      imagePath: 'assets/images/comunidad/sakura-512.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'sakura_garden',
      constructionAssetId: 'sakura_classic',
    ),
    LocalCommunityArtwork(
      id: 'weeping_willow',
      name: 'Weeping Willow',
      description: 'Sauce llorón',
      imagePath: 'assets/images/comunidad/weeping-willow.png',
      size: 512,
      requiredPixels: 262144,
      scenarioId: 'willow_grove',
      constructionAssetId: 'weeping_willow',
    ),
  ];

  static final Map<String, LocalCommunityArtwork> _byId = {
    for (final artwork in all) artwork.id: artwork,
  };

  static LocalCommunityArtwork? byId(String id) => _byId[id];
}
