import 'dart:math' as math;

import '../../pets/catalog/pet_catalog.dart';

/// La moneda que sueltan las mascotas y algunos objetos de Home, la misma que
/// se gasta en la Tienda y en las mejoras de la defensa. Sustituye a los
/// antiguos materiales (ramas, hojas, piedra, madera y mineral).
enum HomeMaterial {
  diamante('diamante', 'Diamonds', 'Diamantes'),

  /// Solo sale en los globitos: al recogerlo entra al oro de la partida, no a
  /// un contador propio.
  oro('oro', 'Gold', 'Oro');

  const HomeMaterial(this.id, this.nameEn, this.nameEs);

  /// Nombre guardado en la partida (no cambiarlo).
  final String id;
  final String nameEn;
  final String nameEs;

  String get asset => this == oro
      ? 'assets/images/materiales/moneda_oro.webp'
      : 'assets/images/materiales/$id.webp';

  String name(bool spanish) => spanish ? nameEs : nameEn;

  static HomeMaterial? byId(String id) {
    for (final material in values) {
      if (material.id == id) return material;
    }
    return null;
  }

  /// Materiales de partidas anteriores: cada uno vale un diamante.
  static const oldIds = {'ramas', 'hojas', 'piedra', 'madera', 'mineral'};
}

enum PetRarity {
  common('Common', 'Común'),
  uncommon('Uncommon', 'Poco común'),
  rare('Rare', 'Raro'),
  epic('Epic', 'Épico'),
  mythic('Mythic', 'Mítico');

  const PetRarity(this.nameEn, this.nameEs);

  final String nameEn;
  final String nameEs;

  String name(bool spanish) => spanish ? nameEs : nameEn;
}

/// Rango de enteros [min, max], ambos incluidos.
class IntRange {
  const IntRange(this.min, this.max);
  final int min;
  final int max;
}

/// Rango de segundos [min, max].
class SecondsRange {
  const SecondsRange(this.min, this.max);
  final double min;
  final double max;
}

/// Material que una mascota tiene listo sobre la cabeza, esperando que el
/// jugador lo recoja. No se acumula: cada mascota guarda como máximo uno.
class PendingMaterial {
  const PendingMaterial(this.material, this.amount, {this.label});
  final HomeMaterial material;
  final int amount;

  /// Lo que se ve al recogerlo, si no es [amount] (el oro va abreviado).
  final String? label;
}

/// Una suelta de material: cuántos y cuánto se tarda la siguiente.
class MaterialDrop {
  const MaterialDrop({required this.amount, required this.nextInSeconds});
  final int amount;
  final double nextInSeconds;
}

/// Balance de los materiales. Es la única tabla que hay que tocar para cambiar
/// qué tan rápido sueltan las mascotas.
///
/// Cada rareza tiene un tiempo entre sueltas al nivel 1 y otro al nivel tope;
/// entre los dos se interpola de forma pareja. La cantidad por suelta es igual
/// para todas las rarezas.
class MaterialBalance {
  const MaterialBalance._();

  /// Parte de los globitos de las mascotas que traen oro en vez de diamantes.
  /// El oro vale lo que la bola más barata (`Progress.bubbleGold`).
  static const goldChance = .2;

  /// A partir de este nivel la mascota ya no mejora su suelta.
  static const maxLevel = 50;

  static const amountAtLevelOne = IntRange(1, 2);
  static const amountAtMaxLevel = IntRange(13, 15);

  static const _secondsAtLevelOne = {
    PetRarity.common: SecondsRange(12, 15),
    PetRarity.uncommon: SecondsRange(17, 20),
    PetRarity.rare: SecondsRange(22, 26),
    PetRarity.epic: SecondsRange(40, 46),
    PetRarity.mythic: SecondsRange(90, 100),
  };

  static const _secondsAtMaxLevel = {
    PetRarity.common: SecondsRange(4, 5),
    PetRarity.uncommon: SecondsRange(6, 7),
    PetRarity.rare: SecondsRange(9, 10),
    PetRarity.epic: SecondsRange(22, 25),
    PetRarity.mythic: SecondsRange(55, 60),
  };

  /// Rareza y material de cada mascota.
  static const _pets = <String, ({PetRarity rarity, HomeMaterial material})>{
    whiteHamsterId: (rarity: PetRarity.common, material: HomeMaterial.diamante),
    whiteRabbitId: (rarity: PetRarity.common, material: HomeMaterial.diamante),
    cappuccinoHamsterId: (
      rarity: PetRarity.uncommon,
      material: HomeMaterial.diamante,
    ),
    orangeTabbyCatId: (
      rarity: PetRarity.uncommon,
      material: HomeMaterial.diamante,
    ),
    blackCatId: (rarity: PetRarity.uncommon, material: HomeMaterial.diamante),
    grayLopRabbitId: (rarity: PetRarity.rare, material: HomeMaterial.diamante),
    sableFerretId: (rarity: PetRarity.rare, material: HomeMaterial.diamante),
    siameseCatId: (rarity: PetRarity.rare, material: HomeMaterial.diamante),
    bengalCatId: (rarity: PetRarity.epic, material: HomeMaterial.diamante),
    orientalShorthairCatId: (
      rarity: PetRarity.mythic,
      material: HomeMaterial.diamante,
    ),
    memoriId: (rarity: PetRarity.mythic, material: HomeMaterial.diamante),
  };

  /// Material de cada objeto de Home que lo suelta una vez colocado.
  static const _objects = <String, HomeMaterial>{
    'ramas_tronco_hueco': HomeMaterial.diamante,
    'ramas_arbol': HomeMaterial.diamante,
    'ramas_caja': HomeMaterial.diamante,
    'hojas_arbusto_otono': HomeMaterial.diamante,
    'hojas_refugio': HomeMaterial.diamante,
    'piedra_madriguera': HomeMaterial.diamante,
    'piedra_rocas_musgo': HomeMaterial.diamante,
    'madera_tocones': HomeMaterial.diamante,
    'madera_almacen': HomeMaterial.diamante,
    'mineral_mina': HomeMaterial.diamante,
  };

  /// Cantidad por globito de un objeto colocado (por ahora fija).
  static const objectAmount = 100;

  /// Segundos entre globitos de un objeto colocado (igual para todos).
  static const objectSeconds = SecondsRange(60, 90);

  static HomeMaterial? materialOfObject(String assetId) => _objects[assetId];

  static double rollObjectSeconds(math.Random random) =>
      objectSeconds.min +
      (objectSeconds.max - objectSeconds.min) * random.nextDouble();

  static PetRarity? rarityOf(String petId) => _pets[petId]?.rarity;

  static HomeMaterial? materialOf(String petId) => _pets[petId]?.material;

  static double _progress(int level) =>
      ((level - 1) / (maxLevel - 1)).clamp(0.0, 1.0).toDouble();

  static double _lerp(double from, double to, double t) =>
      from + (to - from) * t;

  static IntRange amountRange(int level) {
    final t = _progress(level);
    return IntRange(
      _lerp(
        amountAtLevelOne.min.toDouble(),
        amountAtMaxLevel.min.toDouble(),
        t,
      ).round(),
      _lerp(
        amountAtLevelOne.max.toDouble(),
        amountAtMaxLevel.max.toDouble(),
        t,
      ).round(),
    );
  }

  static SecondsRange secondsRange(PetRarity rarity, int level) {
    final t = _progress(level);
    final first = _secondsAtLevelOne[rarity]!;
    final last = _secondsAtMaxLevel[rarity]!;
    return SecondsRange(
      _lerp(first.min, last.min, t),
      _lerp(first.max, last.max, t),
    );
  }

  /// Segundos hasta la primera suelta (o la siguiente), al azar dentro del
  /// rango de la rareza y el nivel.
  static double rollSeconds(PetRarity rarity, int level, math.Random random) {
    final range = secondsRange(rarity, level);
    return range.min + (range.max - range.min) * random.nextDouble();
  }

  static int rollAmount(int level, math.Random random) {
    final amount = amountRange(level);
    return amount.min + random.nextInt(amount.max - amount.min + 1);
  }

  static MaterialDrop rollDrop(
    PetRarity rarity,
    int level,
    math.Random random,
  ) {
    final amount = amountRange(level);
    return MaterialDrop(
      amount: amount.min + random.nextInt(amount.max - amount.min + 1),
      nextInSeconds: rollSeconds(rarity, level, random),
    );
  }
}
