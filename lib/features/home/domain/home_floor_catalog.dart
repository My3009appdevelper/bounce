import '../../pets/catalog/pet_catalog.dart';

/// Home-only presentation and progression membership for a selectable floor.
/// Keep this separate from the factory economy catalog: empty Home floors must
/// not change campaign order, prices, or unlock progression.
class HomeFloorDefinition {
  const HomeFloorDefinition({
    required this.id,
    required this.number,
    required this.englishName,
    required this.spanishName,
    required this.previewAsset,
    required this.specialBallArtIds,
    required this.petIds,
    required this.fenceAsset,
    required this.groundAsset,
  });

  final String id;
  final int number;
  final String englishName;
  final String spanishName;

  /// Local basket artwork shown in the floor selector emblem.
  final String previewAsset;

  /// Artwork IDs from the factory catalog that belong to this Home floor.
  final List<String> specialBallArtIds;

  /// Pet IDs from [homePets] that receive this floor's bounce progress.
  final List<String> petIds;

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

const homeFenceAsset = 'assets/images/marcos/marco_jardin1.webp';
const homeVipFenceAsset = 'assets/images/marcos/marco_vip_cuarzo.webp';
const homeVegetableFenceAsset = 'assets/images/marcos/marco_granja.webp';
const homeGroundAsset = 'assets/images/backgrounds/cesped-fruteria.webp';

/// Edit these lists to assign special-ball artwork and pets to each Home
/// floor. Empty lists leave a floor ready to configure without adding fake
/// campaign resources.
const homeFloorDefinitions = <HomeFloorDefinition>[
  HomeFloorDefinition(
    id: 'vip',
    number: 0,
    englishName: 'VIP',
    spanishName: 'VIP',
    previewAsset: 'assets/images/floors/canasta_tesoros.webp',
    specialBallArtIds: [],
    petIds: [],
    fenceAsset: homeVipFenceAsset,
    groundAsset: homeGroundAsset,
  ),
  HomeFloorDefinition(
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
    fenceAsset: homeFenceAsset,
    groundAsset: homeGroundAsset,
  ),
  HomeFloorDefinition(
    id: 'vegetable-shop',
    number: 2,
    englishName: 'Vegetable shop',
    spanishName: 'Verdulería',
    previewAsset: 'assets/images/floors/canasta_verduras.webp',
    specialBallArtIds: [],
    petIds: [],
    fenceAsset: homeVegetableFenceAsset,
    groundAsset: homeGroundAsset,
  ),
];

const defaultHomeFloorId = 'fruit-shop';

HomeFloorDefinition homeFloorById(String id) =>
    homeFloorDefinitions.firstWhere((floor) => floor.id == id);
