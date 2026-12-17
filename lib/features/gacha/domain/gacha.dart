import 'dart:math' as math;

import '../../factory/domain/progress.dart';
import '../../materials/domain/home_material.dart';
import '../../pets/catalog/pet_catalog.dart';

/// Balance de los boletos y las estrellas.
class GachaBalance {
  const GachaBalance._();

  static const fruitsPerTicket = 3;
  static const shardsPerTicket = 1;
  static const maxStars = 5;

  /// Hasta tener estas mascotas, cada boleto da una que no se tenía.
  static const differentPets = 3;

  /// Cada estrella sube los px/s y el ritmo de diamantes de la mascota.
  static const starBonus = .25;

  /// Probabilidad (de 100) de cada rareza.
  static const weights = {
    PetRarity.common: 50,
    PetRarity.uncommon: 28,
    PetRarity.rare: 14,
    PetRarity.epic: 6,
    PetRarity.mythic: 2,
  };

  /// Pedazos por estrella. Con el primer pedazo se consigue la mascota, sin
  /// estrellas; las raras piden menos porque salen mucho menos.
  static const shardsPerStar = {
    PetRarity.common: 5,
    PetRarity.uncommon: 4,
    PetRarity.rare: 3,
    PetRarity.epic: 2,
    PetRarity.mythic: 1,
  };

  static PetRarity rarityOf(PetDefinition pet) =>
      MaterialBalance.rarityOf(pet.id) ?? PetRarity.common;

  static int shardsFor(PetDefinition pet) => shardsPerStar[rarityOf(pet)]!;

  /// Donde una estrella cuesta un solo pedazo, el que da la mascota no cuenta
  /// para estrella: si no, saldría ya con una.
  static int unlockShards(PetDefinition pet) => shardsFor(pet) == 1 ? 1 : 0;

  /// Pedazos con los que una mascota queda al máximo.
  static int maxShards(PetDefinition pet) =>
      shardsFor(pet) * maxStars + unlockShards(pet);
}

/// Lo que salió de un boleto.
class GachaPull {
  const GachaPull({
    required this.pet,
    required this.shards,
    required this.isNew,
  });

  final PetDefinition pet;

  /// Pedazos que dio este boleto.
  final int shards;

  /// Con este boleto se consiguió la mascota.
  final bool isNew;
}

extension PetGacha on Progress {
  /// Productos completados en pisos nuevos: los de un piso ya recorrido no
  /// vuelven a dar boletos.
  int get completedFruits => catalog.floors
      .where((floor) => !isReplay(floor))
      .fold(
        0,
        (sum, floor) => sum + floor.products.where(isArtworkComplete).length,
      );

  /// Boletos de frutas sin usar: salen de la cuenta de frutas completadas, así
  /// que también cuentan las que se completaron antes de que hubiera boletos.
  int get fruitTickets => math.max(
    0,
    completedFruits ~/ GachaBalance.fruitsPerTicket - fruitTicketsUsed,
  );

  /// Boletos que se pueden abrir: los de frutas y los de misiones.
  int get availableTickets => fruitTickets + gachaTickets;

  bool ownsPet(PetDefinition pet) => pet.levelAt(homeConstruction(pet.id)) >= 1;

  /// Pedazos acumulados. Una mascota que ya se tenía cuenta al menos con el
  /// que la da.
  int petShardCount(PetDefinition pet) =>
      math.max(petShards[pet.id] ?? 0, ownsPet(pet) ? 1 : 0);

  /// Pedazos que cuentan para las estrellas.
  int _starShards(PetDefinition pet) =>
      math.max(0, petShardCount(pet) - GachaBalance.unlockShards(pet));

  int petStars(PetDefinition pet) => math.min(
    GachaBalance.maxStars,
    _starShards(pet) ~/ GachaBalance.shardsFor(pet),
  );

  /// Pedazos juntados para la siguiente estrella.
  int petShardProgress(PetDefinition pet) =>
      petStars(pet) >= GachaBalance.maxStars
      ? GachaBalance.shardsFor(pet)
      : _starShards(pet) % GachaBalance.shardsFor(pet);

  /// Por cuánto se multiplican los px/s y el ritmo de diamantes de [pet].
  double petStarBonus(PetDefinition pet) =>
      1 + GachaBalance.starBonus * petStars(pet);

  /// Gasta un boleto. `null` si no hay boletos o ya todas están al máximo (ahí
  /// no se gasta).
  GachaPull? openTicket(math.Random random) {
    if (availableTickets <= 0) return null;
    final candidates = [
      for (final pet in homePets)
        if (petStars(pet) < GachaBalance.maxStars) pet,
    ];
    if (candidates.isEmpty) return null;

    // El hámster blanco es la primera mascota: el primer boleto siempre lo da.
    final pet = ownsPet(whiteHamster)
        ? _draw(
            homePets.where(ownsPet).length < GachaBalance.differentPets
                ? [
                    for (final pet in candidates)
                      if (!ownsPet(pet)) pet,
                  ]
                : candidates,
            random,
          )
        : whiteHamster;
    const shards = GachaBalance.shardsPerTicket;
    final isNew = !ownsPet(pet);
    petShards[pet.id] = math.min(
      GachaBalance.maxShards(pet),
      petShardCount(pet) + shards,
    );
    if (isNew) _unlockPet(pet);

    if (fruitTickets > 0) {
      fruitTicketsUsed++;
    } else {
      gachaTickets--;
    }
    return GachaPull(pet: pet, shards: shards, isNew: isNew);
  }

  /// Conseguirla es tenerla a nivel 1.
  void _unlockPet(PetDefinition pet) => creditHomeConstruction(
    pet.id,
    pet.basePixels - homeConstruction(pet.id),
    pet.basePixels,
  );

  /// Da las mascotas de las que ya se tenían pedazos sueltos, de cuando hacían
  /// falta varios para conseguirlas.
  void unlockPetsWithShards() {
    for (final pet in homePets) {
      if ((petShards[pet.id] ?? 0) > 0 && !ownsPet(pet)) _unlockPet(pet);
    }
  }

  /// Primero la rareza, entre las que aún tienen mascotas por completar, y
  /// luego una de sus mascotas.
  PetDefinition _draw(List<PetDefinition> candidates, math.Random random) {
    final rarities = {for (final pet in candidates) GachaBalance.rarityOf(pet)};
    var roll = random.nextInt(
      rarities.fold(0, (sum, r) => sum + GachaBalance.weights[r]!),
    );
    final rarity = rarities.firstWhere(
      (r) => (roll -= GachaBalance.weights[r]!) < 0,
    );
    final pool = [
      for (final pet in candidates)
        if (GachaBalance.rarityOf(pet) == rarity) pet,
    ];
    return pool[random.nextInt(pool.length)];
  }
}
