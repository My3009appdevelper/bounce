import '../../pets/catalog/pet_catalog.dart';

/// Construcción local que una mascota levanta para desbloquear un objeto de
/// Home. Son los objetos de su material y las camas; cada mascota puede tener varias.
///
/// Reglas:
/// - Cada objeto pertenece a una sola mascota ([petId]) y solo ella lo
///   construye.
/// - Una mascota levanta un objeto a la vez, en el orden de este catálogo: sus
///   px/s no se multiplican por tener más objetos.
/// - [pixels], [gridWidth] y [gridHeight] son opcionales; por defecto el objeto
///   tiene el tamaño de la mascota dueña.
class HomeUnlockableObjectDefinition {
  const HomeUnlockableObjectDefinition({
    required this.assetId,
    required this.petId,
    this.pixels,
    this.gridWidth,
    this.gridHeight,
  });

  final String assetId;
  final String petId;
  final int? pixels;
  final int? gridWidth;
  final int? gridHeight;

  PetDefinition? get pet => petForId(petId);

  /// Píxeles que hay que acumular para terminar el objeto.
  int get requiredPixels => pixels ?? pet?.basePixels ?? 0;

  int get constructionWidth => gridWidth ?? pet?.constructionWidth ?? 0;
  int get constructionHeight => gridHeight ?? pet?.constructionHeight ?? 0;
}

/// Cada mascota levanta primero el objeto de su material y después su cama,
/// en ese orden (una construcción a la vez). Para los objetos de materiales,
/// [HomeUnlockableObjectDefinition.assetId] es el id del catálogo de escenarios
/// (`assets/images/materials/sources`).
const homeUnlockableObjects = <HomeUnlockableObjectDefinition>[
  // Hámster blanco · ramas
  HomeUnlockableObjectDefinition(
    assetId: 'ramas_tronco_hueco',
    petId: whiteHamsterId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'hamster_white_bed',
    petId: whiteHamsterId,
  ),
  // Hámster capuchino · hojas
  HomeUnlockableObjectDefinition(
    assetId: 'hojas_arbusto_otono',
    petId: cappuccinoHamsterId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'hamster_cappuccino_bed',
    petId: cappuccinoHamsterId,
  ),
  // Conejo blanco · madera
  HomeUnlockableObjectDefinition(
    assetId: 'madera_tocones',
    petId: whiteRabbitId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'rabbit_white_bed',
    petId: whiteRabbitId,
  ),
  // Conejo belier gris · piedra
  HomeUnlockableObjectDefinition(
    assetId: 'piedra_madriguera',
    petId: grayLopRabbitId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'rabbit_gray_lop_bed',
    petId: grayLopRabbitId,
  ),
  // Hurón sable · madera
  HomeUnlockableObjectDefinition(
    assetId: 'madera_almacen',
    petId: sableFerretId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'ferret_sable_bed',
    petId: sableFerretId,
  ),
  // Gato naranja atigrado · piedra
  HomeUnlockableObjectDefinition(
    assetId: 'piedra_rocas_musgo',
    petId: orangeTabbyCatId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_orange_tabby_bed',
    petId: orangeTabbyCatId,
  ),
  // Gato negro · ramas
  HomeUnlockableObjectDefinition(assetId: 'ramas_arbol', petId: blackCatId),
  HomeUnlockableObjectDefinition(assetId: 'cat_black_bed', petId: blackCatId),
  // Gato siamés · ramas
  HomeUnlockableObjectDefinition(assetId: 'ramas_caja', petId: siameseCatId),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_siamese_bed',
    petId: siameseCatId,
  ),
  // Gato bengalí · hojas
  HomeUnlockableObjectDefinition(assetId: 'hojas_refugio', petId: bengalCatId),
  HomeUnlockableObjectDefinition(assetId: 'cat_bengal_bed', petId: bengalCatId),
  // Gato oriental de pelo corto · mineral
  HomeUnlockableObjectDefinition(
    assetId: 'mineral_mina',
    petId: orientalShorthairCatId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_oriental_shorthair_bed',
    petId: orientalShorthairCatId,
  ),
];
