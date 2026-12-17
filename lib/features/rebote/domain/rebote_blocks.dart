/// Las cartas de piso: cada piso de la casa es un bloque de bolas con cinco
/// cartas propias, una por rareza. Aquí están todas sus cifras.
library;

enum ReboteRarity {
  common(50),
  uncommon(28),
  rare(14),
  epic(6),
  legendary(2);

  const ReboteRarity(this.weight);

  /// Qué tan seguido sale frente a las demás cartas de piso.
  final int weight;
}

/// Las cinco casillas, iguales en todos los pisos.
enum ReboteSlot {
  turbo(ReboteRarity.common, cost: 15),
  big(ReboteRarity.uncommon, cost: 20),
  element(ReboteRarity.rare, cost: 30),
  twin(ReboteRarity.epic, cost: 45),
  aura(ReboteRarity.legendary, cost: 60);

  const ReboteSlot(this.rarity, {required this.cost});

  final ReboteRarity rarity;

  /// Diamantes del nivel 1 al 2; cada nivel cuesta más.
  final int cost;
}

enum ReboteCardKind {
  newBall,
  levelUp,
  fury,
  heart,
  turbo,
  big,
  ice,
  fire,
  twin,
  frost,
  poison,
}

/// Un piso de la casa: solo cambian su elemento y lo que hace en sus marcos.
/// Para un piso nuevo basta agregarlo aquí.
enum ReboteBlock {
  fruitShop('fruit-shop', ReboteCardKind.ice, ReboteCardKind.frost),
  farm('farm', ReboteCardKind.fire, ReboteCardKind.poison);

  const ReboteBlock(this.floorId, this.element, this.aura);

  final String floorId;
  final ReboteCardKind element;
  final ReboteCardKind aura;

  static ReboteBlock of(String floorId) => values.firstWhere(
    (block) => block.floorId == floorId,
    orElse: () => fruitShop,
  );

  ReboteCardKind kindOf(ReboteSlot slot) => switch (slot) {
    ReboteSlot.turbo => ReboteCardKind.turbo,
    ReboteSlot.big => ReboteCardKind.big,
    ReboteSlot.element => element,
    ReboteSlot.twin => ReboteCardKind.twin,
    ReboteSlot.aura => aura,
  };

  static ReboteSlot? slotOf(ReboteCardKind kind) => switch (kind) {
    ReboteCardKind.turbo => ReboteSlot.turbo,
    ReboteCardKind.big => ReboteSlot.big,
    ReboteCardKind.ice || ReboteCardKind.fire => ReboteSlot.element,
    ReboteCardKind.twin => ReboteSlot.twin,
    ReboteCardKind.frost || ReboteCardKind.poison => ReboteSlot.aura,
    ReboteCardKind.newBall ||
    ReboteCardKind.levelUp ||
    ReboteCardKind.fury ||
    ReboteCardKind.heart => null,
  };
}

/// Lo que hace cada carta según su nivel, del 1 al 10. En la corrida empieza en
/// su nivel permanente y sube cada vez que vuelve a salir; con el permanente al
/// 5 sale más seguido y se empieza con ella; al 10 evoluciona, y de ahí en
/// adelante cada carta la hace más fuerte ([stacks]).
abstract final class ReboteCardStats {
  static const maxLevel = 10;
  static const favoredAt = 5;
  static const favoredWeight = 1.5;

  /// Niveles que sube en la corrida cada vez que la vuelvo a tomar.
  static const levelsPerCard = 2;

  static bool evolved(int level) => level >= maxLevel;

  static double turboSpeed(int level, int stacks) =>
      2 + .03 * (level - 1) + .2 * (stacks - 1);
  static int turboWaves(int level) => evolved(level) ? 5 : 3;

  /// Cuánto crece la bola por cada carta.
  static double bigGrowth(int level) => .15 + .01 * (level - 1);

  /// Evolucionada, la bolota además pega más.
  static const bigDamage = 1.25;

  static double iceSeconds(int level, int stacks) =>
      1.6 + .1 * (level - 1) + .6 * (stacks - 1);

  /// Evolucionado, el hielo deja quieta a cada mascota la primera vez.
  static const freezeSeconds = 1.0;

  /// Parte del golpe que quema por segundo.
  static double burnShare(int level, int stacks) =>
      (.35 + .03 * (level - 1)) * (1 + .5 * (stacks - 1));
  static double burnSeconds(int level) => evolved(level) ? 4 : 2;

  /// Daño de más por cada gemela; evolucionada cuenta como dos.
  static double twinDamage(int level) =>
      evolved(level) ? 1.2 : .6 + .04 * (level - 1);

  /// Cuánto frena el marco helado.
  static double frostSlow(int level, int stacks) {
    // Con tope: al 100% las mascotas se quedarían clavadas o regresarían.
    final slow = .3 + .02 * (level - 1) + .15 * (stacks - 1);
    return slow > .8 ? .8 : slow;
  }

  /// Parte del golpe de la bola que envenena por segundo dentro del marco.
  static double poisonShare(int level, int stacks) =>
      (.5 + .05 * (level - 1)) * stacks;

  /// Segundos que dura el efecto del marco al salir de él.
  static double frostLinger(int level) => evolved(level) ? 2 : .1;
  static double poisonLinger(int level) => evolved(level) ? 3 : .1;
}
