import '../domain/pet_balance.dart';

enum PetAction { idle, walk, sit, eat, happy, lieDown, sleep, surprise }

class PetClip {
  const PetClip(this.file, this.frames, this.seconds, {this.firstFrame = 0});
  final String file;
  final int frames;
  final double seconds;

  /// Cuadro de la tira donde empieza este movimiento.
  final int firstFrame;
}

const defaultPetClips = <PetAction, PetClip>{
  PetAction.idle: PetClip('idle', 4, .25),
  PetAction.walk: PetClip('walk', 8, .1),
  PetAction.sit: PetClip('sit', 4, .15),
  PetAction.eat: PetClip('eat', 4, .2),
  PetAction.happy: PetClip('happy', 6, .15),
  PetAction.lieDown: PetClip('lie_down', 4, .15),
  PetAction.sleep: PetClip('sleep', 4, .5),
  PetAction.surprise: PetClip('surprise', 4, .15),
};

const whiteHamsterId = 'hamster_white';
const memoriId = 'dragon_memori';
const cappuccinoHamsterId = 'hamster_cappuccino';
const whiteRabbitId = 'rabbit_white';
const grayLopRabbitId = 'rabbit_gray_lop';
const sableFerretId = 'ferret_sable';
const orangeTabbyCatId = 'cat_orange_tabby';
const blackCatId = 'cat_black';
const siameseCatId = 'cat_siamese';
const bengalCatId = 'cat_bengal';
const orientalShorthairCatId = 'cat_oriental_shorthair';

class PetDefinition {
  const PetDefinition({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.folder,
    required this.constructionFile,
    required this.constructionWidth,
    required this.constructionHeight,
    required this.frameIndex,
    required this.frameSize,
    required this.displaySize,
    required this.speed,
    this.assetExtension = 'webp',
    this.assetExtensionOverrides = const {},
    this.clips = defaultPetClips,
    this.vip = false,
  });
  final String id, nameEs, nameEn, folder, constructionFile;
  final int constructionWidth, constructionHeight, frameIndex;
  int get basePixels => constructionWidth * constructionHeight;
  String get constructionAsset => '$folder/$constructionFile';
  String assetFor(PetAction action) {
    final extension = assetExtensionOverrides[action] ?? assetExtension;
    return '$folder/${clips[action]!.file}.$extension';
  }

  int levelAt(int pixels) => PetBalance.levelAt(pixels, basePixels);
  int revealedCells(int pixels) {
    final level = levelAt(pixels);
    return (PetBalance.fractionAt(pixels, basePixels, level) * basePixels)
        .floor();
  }

  final int frameSize;
  final double displaySize, speed;
  final String assetExtension;
  final Map<PetAction, String> assetExtensionOverrides;
  final Map<PetAction, PetClip> clips;

  /// Se regala al entrar con Google; hasta entonces no sale en los boletos.
  final bool vip;
}

const whiteHamster = PetDefinition(
  id: whiteHamsterId,
  nameEs: 'Hámster blanco',
  nameEn: 'White hamster',
  folder: 'assets/images/mascotas/hamster/white',
  constructionFile: 'hamster_blanco_128.png',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 0,
  frameSize: 128,
  displaySize: 24,
  speed: 24,
  assetExtension: 'png',
);

const cappuccinoHamster = PetDefinition(
  id: cappuccinoHamsterId,
  nameEs: 'Hámster capuchino',
  nameEn: 'Cappuccino hamster',
  folder: 'assets/images/mascotas/hamster/cappuccino',
  constructionFile: 'hamster_cappuccino_128.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 1,
  frameSize: 128,
  displaySize: 24,
  speed: 24,
  assetExtension: 'webp',
);

const whiteRabbit = PetDefinition(
  id: whiteRabbitId,
  nameEs: 'Conejo blanco',
  nameEn: 'White rabbit',
  folder: 'assets/images/mascotas/rabbit/white',
  constructionFile: 'rabbit_white.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 2,
  frameSize: 128,
  displaySize: 28,
  speed: 24,
  assetExtension: 'webp',
);

const grayLopRabbit = PetDefinition(
  id: grayLopRabbitId,
  nameEs: 'Conejo belier gris',
  nameEn: 'Gray lop rabbit',
  folder: 'assets/images/mascotas/rabbit/gray_lop',
  constructionFile: 'rabbit_gray.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 3,
  frameSize: 128,
  displaySize: 28,
  speed: 24,
  assetExtension: 'webp',
);

const sableFerret = PetDefinition(
  id: sableFerretId,
  nameEs: 'Hurón sable',
  nameEn: 'Sable ferret',
  folder: 'assets/images/mascotas/ferret/sable',
  constructionFile: 'ferret_sable.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 4,
  frameSize: 128,
  displaySize: 32,
  speed: 24,
  assetExtension: 'webp',
);

const orangeTabbyCat = PetDefinition(
  id: orangeTabbyCatId,
  nameEs: 'Gato naranja atigrado',
  nameEn: 'Orange tabby cat',
  folder: 'assets/images/mascotas/cat/orange_tabby',
  constructionFile: 'cat_orange_tabby.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 5,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  assetExtension: 'webp',
);

const blackCat = PetDefinition(
  id: blackCatId,
  nameEs: 'Gato negro',
  nameEn: 'Black cat',
  folder: 'assets/images/mascotas/cat/black',
  constructionFile: 'cat_black.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 6,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  assetExtension: 'webp',
);

const siameseCat = PetDefinition(
  id: siameseCatId,
  nameEs: 'Gato siamés',
  nameEn: 'Siamese cat',
  folder: 'assets/images/mascotas/cat/siamese',
  constructionFile: 'cat_siamese.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 7,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  assetExtension: 'webp',
);

const bengalCat = PetDefinition(
  id: bengalCatId,
  nameEs: 'Gato bengalí',
  nameEn: 'Bengal cat',
  folder: 'assets/images/mascotas/cat/bengal',
  constructionFile: 'cat_bengal.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 8,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  assetExtension: 'webp',
);

const orientalShorthairCat = PetDefinition(
  id: orientalShorthairCatId,
  nameEs: 'Gato oriental de pelo corto',
  nameEn: 'Oriental Shorthair',
  folder: 'assets/images/mascotas/cat/oriental_shorthair',
  constructionFile: 'cat_oriental_shorthair.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 9,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  assetExtension: 'webp',
);

const memori = PetDefinition(
  id: memoriId,
  nameEs: 'Memori',
  nameEn: 'Memori',
  folder: 'assets/images/mascotas/vip/memori',
  constructionFile: 'memori.webp',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 10,
  frameSize: 128,
  displaySize: 40,
  speed: 24,
  vip: true,
);

const homePets = [
  whiteHamster,
  cappuccinoHamster,
  whiteRabbit,
  grayLopRabbit,
  sableFerret,
  orangeTabbyCat,
  blackCat,
  siameseCat,
  bengalCat,
  orientalShorthairCat,
  memori,
];

PetDefinition? petForId(String id) {
  for (final pet in homePets) {
    if (pet.id == id) return pet;
  }
  return null;
}

PetDefinition? petForFrame(int index) {
  for (final pet in homePets) {
    if (pet.frameIndex == index) return pet;
  }
  return null;
}
