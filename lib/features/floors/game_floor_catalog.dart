import '../pets/catalog/pet_catalog.dart';

/// A selectable floor, shared by the Building and Pets tabs. Home and
/// Community do not switch floors.
///
/// A floor owns its fruits, pets, and the local constructions (beds) that
/// follow from those pets. Its building matches the factory floor with the
/// same [id]; floors without one (VIP) are still empty. Keep this separate from
/// the factory economy catalog: empty floors must not change campaign order,
/// prices, or unlock progression.
class GameFloorDefinition {
  const GameFloorDefinition({
    required this.id,
    required this.number,
    required this.englishName,
    required this.spanishName,
    required this.previewAsset,
    required this.specialBallArtIds,
    required this.petIds,
    this.facadeAsset = woodFacadeAsset,
    required this.fenceAsset,
    required this.groundAsset,
  });

  final String id;
  final int number;
  final String englishName;
  final String spanishName;

  /// Local basket artwork shown in the floor selector emblem.
  final String previewAsset;

  /// Artwork IDs from the factory catalog that belong to this floor.
  final List<String> specialBallArtIds;

  /// Pet IDs from [homePets] that receive this floor's bounce progress.
  final List<String> petIds;

  /// La fachada de arriba del Edificio en este piso.
  final String facadeAsset;
  final String fenceAsset;
  final String groundAsset;

  String name(bool spanish) => spanish ? spanishName : englishName;
  String title(bool spanish) =>
      '${spanish ? 'Piso' : 'Floor'} $number: ${name(spanish)}';

  List<PetDefinition> get pets => [
    for (final id in petIds)
      if (petForId(id) != null) petForId(id)!,
  ];
}

/// Por ahora todos los pisos usan la fachada de madera.
const woodFacadeAsset = 'assets/images/facade/wood_facade_compact.webp';

/// Proporción de las fachadas: ancho entre alto.
const facadeAspectRatio = 1669 / 399;
const floorFenceAsset = 'assets/images/marcos/marco_jardin1.webp';
const vipFloorFenceAsset = 'assets/images/marcos/marco_vip_cuarzo.webp';
const farmFloorFenceAsset = 'assets/images/marcos/marco_granja.webp';
const floorGroundAsset = 'assets/images/backgrounds/cesped-fruteria.webp';

/// Edit these lists to assign special-ball artwork and pets to each floor.
/// Empty lists leave a floor ready to configure without adding fake campaign
/// resources.
const gameFloorDefinitions = <GameFloorDefinition>[
  GameFloorDefinition(
    id: 'vip',
    number: 0,
    englishName: 'VIP',
    spanishName: 'VIP',
    previewAsset: 'assets/images/floors/canasta_tesoros.webp',
    specialBallArtIds: [],
    petIds: [],
    facadeAsset: woodFacadeAsset,
    fenceAsset: vipFloorFenceAsset,
    groundAsset: floorGroundAsset,
  ),
  GameFloorDefinition(
    id: 'fruit-shop',
    number: 1,
    englishName: 'Fruit shop',
    spanishName: 'Frutería',
    previewAsset: 'assets/images/floors/canasta_frutas.webp',
    specialBallArtIds: [
      'blueberry',
      'cherry',
      'lemon',
      'green-apple',
      'pomegranate',
      'dragon-fruit',
      'mango',
      'melon',
      'grapes',
      'banana',
      'pomelo',
      'pineapple',
      'papaya',
      'watermelon',
      'jackfruit',
    ],
    petIds: [
      whiteHamsterId,
      cappuccinoHamsterId,
      whiteRabbitId,
      grayLopRabbitId,
      sableFerretId,
      orangeTabbyCatId,
      blackCatId,
      siameseCatId,
      bengalCatId,
      orientalShorthairCatId,
    ],
    facadeAsset: woodFacadeAsset,
    fenceAsset: floorFenceAsset,
    groundAsset: floorGroundAsset,
  ),
  GameFloorDefinition(
    id: 'farm',
    number: 2,
    englishName: 'Farm',
    spanishName: 'Granja',
    previewAsset: 'assets/images/floors/canasta_verduras.webp',
    specialBallArtIds: [
      'wheat',
      'radish',
      'carrot',
      'potato',
      'onion',
      'lettuce',
      'cucumber',
      'tomato',
      'peas',
      'red-pepper',
      'eggplant',
      'broccoli',
      'cauliflower',
      'corn',
      'pumpkin',
    ],
    petIds: [],
    facadeAsset: woodFacadeAsset,
    fenceAsset: farmFloorFenceAsset,
    groundAsset: floorGroundAsset,
  ),
];

const defaultGameFloorId = 'fruit-shop';

GameFloorDefinition gameFloorById(String id) =>
    gameFloorDefinitions.firstWhere((floor) => floor.id == id);
