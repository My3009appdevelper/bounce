import 'pet_balance.dart';

enum PetAction { idle, walk, sit, eat, happy, lieDown, sleep, surprise }

class PetClip {
  const PetClip(this.file, this.frames, this.seconds);
  final String file;
  final int frames;
  final double seconds;
}

class PetDefinition {
  const PetDefinition({
    required this.id,
    required this.folder,
    required this.constructionFile,
    required this.constructionWidth,
    required this.constructionHeight,
    required this.frameIndex,
    required this.frameSize,
    required this.displaySize,
    required this.speed,
    required this.clips,
  });
  final String id, folder, constructionFile;
  final int constructionWidth, constructionHeight, frameIndex;
  int get basePixels => constructionWidth * constructionHeight;
  String get constructionAsset => '$folder/$constructionFile';
  int levelAt(int pixels) => PetBalance.levelAt(pixels, basePixels);
  int revealedCells(int pixels) {
    final level = levelAt(pixels);
    return (PetBalance.fractionAt(pixels, basePixels, level) * basePixels)
        .floor();
  }

  final int frameSize;
  final double displaySize, speed;
  final Map<PetAction, PetClip> clips;
}

const whiteHamster = PetDefinition(
  id: 'hamster_white',
  folder: 'assets/images/pets/hamster/white',
  constructionFile: 'hamster_blanco_128.png',
  constructionWidth: 128,
  constructionHeight: 128,
  frameIndex: 0,
  frameSize: 128,
  displaySize: 24,
  speed: 24,
  clips: {
    PetAction.idle: PetClip('idle.png', 4, .25),
    PetAction.walk: PetClip('walk.png', 8, .1),
    PetAction.sit: PetClip('sit.png', 4, .15),
    PetAction.eat: PetClip('eat.png', 4, .2),
    PetAction.happy: PetClip('happy.png', 6, .15),
    PetAction.lieDown: PetClip('lie_down.png', 4, .15),
    PetAction.sleep: PetClip('sleep.png', 4, .5),
    PetAction.surprise: PetClip('surprise.png', 4, .15),
  },
);

const homePets = [whiteHamster];

PetDefinition? petForFrame(int index) {
  for (final pet in homePets) {
    if (pet.frameIndex == index) return pet;
  }
  return null;
}
