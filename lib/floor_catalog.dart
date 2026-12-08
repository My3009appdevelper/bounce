import 'dart:math' as math;

import 'pixel_art.dart';
import 'planting_bed.dart';

class FloorDefinition {
  FloorDefinition({
    required this.id,
    required this.englishName,
    required this.spanishName,
    required Iterable<PixelArt> products,
    this.columns = 3,
    this.backgroundAsset,
    this.backgroundCells = 0,
    this.economyStartTier,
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
  final String? backgroundAsset;
  final int backgroundCells;

  /// Defaults to the next tier after the preceding floor.
  final int? economyStartTier;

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
  }) {
    for (final floor in floors) {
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
    backgroundAsset: 'assets/images/fachada-madera-cesped-25-75.png',
    backgroundCells: 2400,
  ),
  FloorDefinition(
    id: 'vegetable-shop',
    englishName: 'Vegetable shop',
    spanishName: 'Verdulería',
    products: [
      PixelArt(
        'carrot',
        'Zanahoria',
        'Carrot',
        const [
          '......M.M.',
          '......MMM.',
          '.....MM...',
          '....NNN...',
          '...NNNN...',
          '..NNBN....',
          '.NNBN.....',
          '.NNN......',
          'NNN.......',
          'N.........',
        ],
        palette: const [Pigment.orange, Pigment.mint, Pigment.burgundy],
      ),
    ],
    backgroundAsset: 'assets/images/fachada-madera-cesped-25-75.png',
    backgroundCells: 3600,
  ),
]);
