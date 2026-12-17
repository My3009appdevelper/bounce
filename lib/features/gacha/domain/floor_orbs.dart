/// Los orbes: la bola especial de cada piso. Salen con el boleto, junto con
/// las piezas de la mascota, y suben de nivel al repetirse.
enum OrbTier {
  crystal('Crystal', 'Cristal', 'armadura_cristal'),
  golden('Golden', 'Dorado', 'armadura_dorado'),
  rainbow('Rainbow', 'Arcoíris', 'armadura_arcoiris'),
  cosmic('Cosmic', 'Cósmico', 'armadura_cosmico');

  const OrbTier(this.nameEn, this.nameEs, this.armorFile);
  final String nameEn;
  final String nameEs;
  final String armorFile;

  /// La armadura que rodea al orbe: así se ve su nivel.
  String get armorAsset =>
      'assets/images/bolas/orbes/armaduras/$armorFile.webp';

  String name(bool spanish) => spanish ? nameEs : nameEn;
}

class OrbBalance {
  const OrbBalance._();

  /// Veces que hay que sacarlo para cada nivel. Provisional: se afina con los
  /// números del final.
  static const copiesPerTier = [1, 3, 6, 10];

  static int get maxCopies => copiesPerTier.last;

  /// Cuánto de más produce su piso, en promedio, según el nivel del orbe.
  static int extraPercent(OrbTier tier) => const [10, 15, 20, 25][tier.index];

  /// Cada cuántos segundos de juego vuelve a llover. Llueve la parte de ese
  /// tiempo que marca [extraPercent].
  static const rainCycle = 120;

  static OrbTier tierFor(int copies) =>
      OrbTier.values[copiesPerTier.lastIndexWhere((needed) => copies >= needed)];
}

/// Lo que hace el orbe en su piso. Cada uno se comporta distinto, pero todos
/// producen lo mismo de más en promedio, para que ningún piso salga ganando.
enum OrbEffect {
  /// Llueve cada tanto y las cosechas de ese rato salen dobles.
  rain,

  /// Cada cosecha riega a las parcelas vecinas, y puede ir en cadena.
  irrigation,

  /// El siguiente dibujo de la parcela nace ya empezado.
  sprout,

  /// Muy rara vez, todas las parcelas del piso cosechan a la vez.
  miracle,
}

/// Algo que pasó por un orbe y que el edificio dibuja.
class OrbEvent {
  const OrbEvent(this.effect, this.floorId, this.from, [this.to = const []]);

  final OrbEffect effect;
  final String floorId;

  /// El dibujo de la parcela donde empezó.
  final String from;

  /// Los de las parcelas a las que llegó.
  final List<String> to;
}

class FloorOrbDefinition {
  const FloorOrbDefinition(
    this.floorId,
    this.floorEs,
    this.floorEn,
    this.file,
    this.effectKind,
  );

  final String floorId;
  final String floorEs;
  final String floorEn;
  final String file;
  final OrbEffect effectKind;

  String get asset => 'assets/images/bolas/orbes/etapa_1/$file.webp';

  String name(bool spanish) =>
      spanish ? 'Orbe de $floorEs' : '$floorEn orb';

  /// Lo que hace, en pocas palabras y sin números.
  String effect(bool spanish) => switch (effectKind) {
    OrbEffect.rain =>
      spanish
          ? 'Lluvia: de vez en cuando todo sale doble'
          : 'Rain: now and then everything comes out double',
    OrbEffect.irrigation =>
      spanish
          ? 'Riego: cada cosecha riega a sus vecinas'
          : 'Watering: each harvest waters its neighbors',
    OrbEffect.sprout =>
      spanish
          ? 'Brote: el siguiente dibujo nace empezado'
          : 'Sprout: the next picture starts already begun',
    OrbEffect.miracle =>
      spanish
          ? 'Milagro: rara vez cosecha todo el piso'
          : 'Miracle: rarely the whole floor harvests',
  };
}

/// Los de la etapa 1, en el orden de sus pisos. Los pisos que todavía no están
/// en el juego ya tienen el suyo, con el id que llevarán.
const floorOrbDefinitions = [
  FloorOrbDefinition(
    'fruit-shop',
    'Frutería',
    'Fruit shop',
    'orbe_fruteria',
    OrbEffect.rain,
  ),
  FloorOrbDefinition(
    'farm',
    'Verdulería',
    'Greengrocer',
    'orbe_verduleria',
    OrbEffect.irrigation,
  ),
  FloorOrbDefinition(
    'barnyard',
    'Granja',
    'Farm',
    'orbe_granja',
    OrbEffect.sprout,
  ),
  FloorOrbDefinition(
    'cereals',
    'Cereales',
    'Grain fields',
    'orbe_granero',
    OrbEffect.rain,
  ),
  FloorOrbDefinition(
    'flower-shop',
    'Florería',
    'Flower shop',
    'orbe_floreria',
    OrbEffect.irrigation,
  ),
  FloorOrbDefinition(
    'apiary',
    'Apicultura',
    'Apiary',
    'orbe_apicultura',
    OrbEffect.miracle,
  ),
  FloorOrbDefinition(
    'mushrooms',
    'Hongos',
    'Mushroom farm',
    'orbe_hongos',
    OrbEffect.sprout,
  ),
  FloorOrbDefinition(
    'nursery',
    'Vivero',
    'Nursery',
    'orbe_vivero',
    OrbEffect.rain,
  ),
  FloorOrbDefinition(
    'greenhouse',
    'Invernadero',
    'Greenhouse',
    'orbe_cacao',
    OrbEffect.irrigation,
  ),
  FloorOrbDefinition(
    'enchanted',
    'Agricultura fantástica',
    'Enchanted farm',
    'orbe_agricultura_magica',
    OrbEffect.miracle,
  ),
];

FloorOrbDefinition? floorOrbById(String floorId) {
  for (final orb in floorOrbDefinitions) {
    if (orb.floorId == floorId) return orb;
  }
  return null;
}
