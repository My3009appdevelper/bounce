import 'dart:math' as math;

import '../../../shared/artwork/pixel_art.dart';
import '../game/planting_bed.dart';

class FloorDefinition {
  FloorDefinition({
    required this.id,
    required this.englishName,
    required this.spanishName,
    required Iterable<PixelArt> products,
    this.columns = 3,
    this.backgroundCells = 0,
    this.economyStartTier,
    this.requiredHarvests = 0,
  }) : products = List.unmodifiable(products) {
    if (this.products.isEmpty || columns < 1 || (economyStartTier ?? 0) < 0) {
      throw ArgumentError('Invalid floor products, columns or economy tier');
    }
  }

  final String id;
  final String englishName;
  final String spanishName;
  final List<PixelArt> products;
  final int columns;

  final int backgroundCells;

  /// Defaults to the next tier after the preceding floor.
  final int? economyStartTier;

  /// Cosechas que hay que haber hecho para que el piso se abra.
  final int requiredHarvests;

  String name(bool spanish) => spanish ? spanishName : englishName;
  int get columnCount => math.min(columns, products.length);
  int get rowCount => (products.length + columnCount - 1) ~/ columnCount;
  late final List<BedPlot> plots = List.unmodifiable([
    for (var index = 0; index < products.length; index++)
      BedPlot(index ~/ columnCount, index % columnCount),
  ]);
}

class FloorCatalog {
  FloorCatalog(Iterable<FloorDefinition> floors)
    : floors = List.unmodifiable(floors) {
    if (this.floors.isEmpty ||
        this.floors.map((floor) => floor.id).toSet().length !=
            this.floors.length ||
        byId.length != products.length) {
      throw ArgumentError('The campaign requires unique floor and product IDs');
    }
  }

  final List<FloorDefinition> floors;
  late final List<PixelArt> products = List.unmodifiable([
    for (final floor in floors) ...floor.products,
  ]);
  late final Map<String, PixelArt> byId = Map.unmodifiable({
    for (final art in products) art.id: art,
  });
  late final Map<PixelArt, FloorDefinition> _floorByProduct = {
    for (final floor in floors)
      for (final art in floor.products) art: floor,
  };
  late final Map<PixelArt, int> _tierByProduct = _buildTiers();
  late final Map<PixelArt, BedPlot> _plotByProduct = {
    for (final floor in floors)
      for (final (index, art) in floor.products.indexed)
        art: floor.plots[index],
  };

  int tierOf(PixelArt art) => _tierByProduct[art]!;
  FloorDefinition floorOf(PixelArt art) => _floorByProduct[art]!;
  BedPlot plotOf(PixelArt art) => _plotByProduct[art]!;

  Map<PixelArt, int> _buildTiers() {
    final tiers = <PixelArt, int>{};
    var tier = 0;
    for (final floor in floors) {
      tier = floor.economyStartTier ?? tier;
      for (final art in floor.products) {
        tiers[art] = tier++;
      }
    }
    return tiers;
  }

  PixelArt? nextProduct(
    Set<String> completed, {
    bool Function(FloorDefinition)? backgroundReady,
    int harvests = 0,
  }) {
    for (final floor in floors) {
      if (floor.requiredHarvests > harvests) return null;
      for (final art in floor.products) {
        if (!completed.contains(art.id)) return art;
      }
      if (backgroundReady?.call(floor) == false) return null;
    }
    return null;
  }
}

final defaultFloorCatalog = FloorCatalog([
  FloorDefinition(
    id: 'fruit-shop',
    englishName: 'Fruit shop',
    spanishName: 'Frutería',
    products: campaignArtwork,
  ),
  // La Granja sigue la escalera de la Frutería: sus productos son el 16 al 30.
  FloorDefinition(
    id: 'farm',
    englishName: 'Greengrocer',
    spanishName: 'Verdulería',
    products: farmArtwork,
    requiredHarvests: 1,
  ),
  _stageFloor('barnyard', 'Farm', 'Granja', 2),
  _stageFloor('cereals', 'Grain fields', 'Cereales', 3),
  _stageFloor('flower-shop', 'Flower shop', 'Florería', 4),
  _stageFloor('apiary', 'Apiary', 'Apicultura', 5),
  _stageFloor('mushrooms', 'Mushroom farm', 'Hongos', 6),
  _stageFloor('nursery', 'Nursery', 'Vivero', 7),
  _stageFloor('greenhouse', 'Greenhouse', 'Invernadero', 8),
  _stageFloor('enchanted', 'Enchanted farm', 'Agricultura fantástica', 9),
]);

/// Un piso de la etapa: su lista en artwork/catalog.json se llama como él.
FloorDefinition _stageFloor(
  String id,
  String englishName,
  String spanishName,
  int harvests,
) => FloorDefinition(
  id: id,
  englishName: englishName,
  spanishName: spanishName,
  products: floorArtwork(id),
  requiredHarvests: harvests,
);
