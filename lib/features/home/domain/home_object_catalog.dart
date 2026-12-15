import '../../pets/catalog/pet_catalog.dart';

class HomeUnlockableObjectDefinition {
  const HomeUnlockableObjectDefinition({
    required this.assetId,
    required this.petId,
  });

  final String assetId;
  final String petId;
}

const homeUnlockableObjects = <HomeUnlockableObjectDefinition>[
  HomeUnlockableObjectDefinition(
    assetId: 'hamster_white_bed',
    petId: whiteHamsterId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'hamster_cappuccino_bed',
    petId: cappuccinoHamsterId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'rabbit_white_bed',
    petId: whiteRabbitId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'rabbit_gray_lop_bed',
    petId: grayLopRabbitId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'ferret_sable_bed',
    petId: sableFerretId,
  ),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_orange_tabby_bed',
    petId: orangeTabbyCatId,
  ),
  HomeUnlockableObjectDefinition(assetId: 'cat_black_bed', petId: blackCatId),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_siamese_bed',
    petId: siameseCatId,
  ),
  HomeUnlockableObjectDefinition(assetId: 'cat_bengal_bed', petId: bengalCatId),
  HomeUnlockableObjectDefinition(
    assetId: 'cat_oriental_shorthair_bed',
    petId: orientalShorthairCatId,
  ),
];
