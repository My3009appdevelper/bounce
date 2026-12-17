import '../factory/catalog/floor_catalog.dart';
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
    this.facadeAsset = defaultFacadeAsset,
    required this.fenceAsset,
    required this.groundAsset,
    this.bedAsset = defaultBedAsset,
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

  /// El bancal de las parcelas del piso.
  final String bedAsset;

  String name(bool spanish) => spanish ? spanishName : englishName;
  String title(bool spanish) =>
      '${spanish ? 'Piso' : 'Floor'} $number: ${name(spanish)}';

  List<PetDefinition> get pets => [
    for (final id in petIds)
      if (petForId(id) != null) petForId(id)!,
  ];
}

const defaultFacadeAsset =
    'assets/images/edificio/fachadas/fachada_fruteria.webp';

/// Proporción de las fachadas: ancho entre alto.
const facadeAspectRatio = 1080 / 270;
const floorFenceAsset = 'assets/images/edificio/marcos/marco_fruteria.webp';
const vipFloorFacadeAsset = 'assets/images/edificio/fachadas/fachada_vip.webp';
const vipFloorFenceAsset = 'assets/images/edificio/marcos/marco_vip.webp';
const vipFloorGroundAsset = 'assets/images/edificio/suelos/suelo_vip.webp';
const vipFloorBedAsset = 'assets/images/edificio/parcelas/bancal_vip.webp';
const floorGroundAsset = 'assets/images/edificio/suelos/cesped-fruteria.webp';

const defaultBedAsset =
    'assets/images/edificio/parcelas/bancal_fruteria.webp';

/// El nombre de las imágenes de cada piso y el producto de su portada.
const _floorLooks = <String, ({String theme, String preview})>{
  'fruit-shop': (theme: 'fruteria', preview: 'portadas/canasta_frutas'),
  'farm': (theme: 'verduleria', preview: 'portadas/canasta_verduras'),
  'barnyard': (
    theme: 'granja',
    preview: 'productos/03_granja/canasta_de_huevos',
  ),
  'cereals': (theme: 'cereales', preview: 'productos/04_cereales/trigo'),
  'flower-shop': (theme: 'floreria', preview: 'productos/05_floreria/girasol'),
  'apiary': (theme: 'apicultura', preview: 'productos/06_apicultura/colmena'),
  'mushrooms': (theme: 'hongos', preview: 'productos/07_hongos/amanita'),
  'nursery': (theme: 'vivero', preview: 'productos/08_vivero/bonsai'),
  'greenhouse': (theme: 'invernadero', preview: 'productos/09_invernadero/cacao'),
  'enchanted': (
    theme: 'fantasia',
    preview: 'productos/10_fantasia/manzana_dorada',
  ),
};

/// El VIP y, encima, un piso por cada uno del edificio. Las mascotas de la
/// etapa viven todas en la Frutería.
final gameFloorDefinitions = <GameFloorDefinition>[
  const GameFloorDefinition(
    id: 'vip',
    number: 0,
    englishName: 'VIP',
    spanishName: 'VIP',
    previewAsset: 'assets/images/edificio/portadas/canasta_tesoros.webp',
    specialBallArtIds: [],
    petIds: [],
    facadeAsset: vipFloorFacadeAsset,
    fenceAsset: vipFloorFenceAsset,
    groundAsset: vipFloorGroundAsset,
    bedAsset: vipFloorBedAsset,
  ),
  for (final (index, floor) in defaultFloorCatalog.floors.indexed)
    GameFloorDefinition(
      id: floor.id,
      number: index + 1,
      englishName: floor.englishName,
      spanishName: floor.spanishName,
      previewAsset:
          'assets/images/edificio/${_floorLooks[floor.id]!.preview}.webp',
      specialBallArtIds: [for (final art in floor.products) art.id],
      petIds: floor.id == defaultGameFloorId
          ? [for (final pet in homePets) pet.id]
          : const [],
      facadeAsset:
          'assets/images/edificio/fachadas/'
          'fachada_${_floorLooks[floor.id]!.theme}.webp',
      fenceAsset:
          'assets/images/edificio/marcos/'
          'marco_${_floorLooks[floor.id]!.theme}.webp',
      groundAsset:
          'assets/images/edificio/suelos/'
          'suelo_${_floorLooks[floor.id]!.theme}.webp',
      bedAsset:
          'assets/images/edificio/parcelas/'
          'bancal_${_floorLooks[floor.id]!.theme}.webp',
    ),
];

const defaultGameFloorId = 'fruit-shop';

GameFloorDefinition gameFloorById(String id) =>
    gameFloorDefinitions.firstWhere((floor) => floor.id == id);
