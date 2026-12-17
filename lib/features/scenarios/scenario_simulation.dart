import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pets/catalog/pet_catalog.dart';
import '../pets/scene/pet_roaming_actor.dart';
import 'scenario_definition.dart';
import 'scenario_generation.dart';

class ScenarioSimulation {
  ScenarioSimulation({
    required this.definition,
    required Iterable<PetDefinition> pets,
    int? totalPetCount,
    this.maxRenderedPets = 6,
    this.useVariants = true,
    this.variantSeed,
    this.worldSizeOverride,
    this.walkableBounds,
  }) : totalPetCount = math.max(totalPetCount ?? pets.length, 0).toInt() {
    scene = useVariants
        ? ScenarioGenerator.resolve(
            definition,
            seed: variantSeed,
            worldSize: worldSizeOverride ?? definition.worldSize,
          )
        : definition;
    _updateObstacles();
    updateRoster(pets, maxRenderedPets: maxRenderedPets);
  }

  ScenarioDefinition definition;
  late ScenarioDefinition scene;
  int totalPetCount;
  int maxRenderedPets;
  bool useVariants;
  int? variantSeed;
  Size? worldSizeOverride;
  Rect? walkableBounds;
  final List<PetRoamingActor> actors = [];
  List<Rect> _obstacles = const [];

  /// Objetos por los que no se puede pasar, en coordenadas del mundo.
  List<Rect> get obstacles => _obstacles;
  Size get worldSize => worldSizeOverride ?? scene.worldSize;

  void updateDefinition(
    ScenarioDefinition next, {
    required bool useVariants,
    int? variantSeed,
    Size? worldSizeOverride,
    Rect? walkableBounds,
  }) {
    if (identical(definition, next) &&
        this.useVariants == useVariants &&
        this.variantSeed == variantSeed &&
        this.worldSizeOverride == worldSizeOverride &&
        this.walkableBounds == walkableBounds) {
      return;
    }
    final previousWorldSize = worldSize;
    definition = next;
    this.useVariants = useVariants;
    this.variantSeed = variantSeed;
    this.worldSizeOverride = worldSizeOverride;
    this.walkableBounds = walkableBounds;
    scene = useVariants
        ? ScenarioGenerator.resolve(
            next,
            seed: variantSeed,
            worldSize: worldSizeOverride ?? next.worldSize,
          )
        : next;
    if (previousWorldSize != worldSize) {
      for (final actor in actors) {
        actor.resize(previousWorldSize, worldSize);
      }
    }
    _updateObstacles();
  }

  void _updateObstacles() {
    _obstacles = [
      for (final object in scene.objects)
        if (object.blocksMovement) ?object.collisionRectIn(worldSize),
    ];
  }

  void updateRoster(
    Iterable<PetDefinition> pets, {
    required int maxRenderedPets,
  }) {
    this.maxRenderedPets = math.max(maxRenderedPets, 0).toInt();
    final selected = pets.take(this.maxRenderedPets).toList(growable: false);
    final available = <String, List<PetRoamingActor>>{};
    for (final actor in actors) {
      (available[actor.pet.id] ??= []).add(actor);
    }

    final nextActors = List<PetRoamingActor?>.filled(selected.length, null);
    final newActors = <(int, PetDefinition)>[];
    for (final (index, pet) in selected.indexed) {
      final matches = available[pet.id];
      if (matches?.isNotEmpty ?? false) {
        nextActors[index] = matches!.removeAt(0);
        continue;
      }
      newActors.add((index, pet));
    }

    final placementRandom = math.Random(
      (definition.seed ^ (variantSeed ?? 0)) & 0x7fffffff,
    );
    final enteringCount = newActors.isEmpty
        ? 0
        : math
              .max(1, (newActors.length * .35).round())
              .clamp(0, newActors.length);
    final enteringIndices = {
      for (final (index, _)
          in (newActors.toList()..shuffle(placementRandom)).take(enteringCount))
        index,
    };
    final occupied = <Rect>[
      for (final actor in nextActors.whereType<PetRoamingActor>())
        if (actor.boundsIn(worldSize).overlaps(Offset.zero & worldSize))
          actor.boundsIn(worldSize).intersect(Offset.zero & worldSize),
    ];
    for (final (index, pet) in newActors) {
      final actorSeed =
          (petRoamingActorSeed(pet.id, index) ^
              (variantSeed ?? definition.seed)) &
          0x7fffffff;
      final actor = PetRoamingActor(pet, random: math.Random(actorSeed));
      if (enteringIndices.contains(index)) {
        final landing = actor.initializeEntering(
          worldSize,
          obstacles: _obstacles,
          occupied: occupied,
          maxStartDelay: 5,
          walkableBounds: walkableBounds,
        );
        occupied.add(landing);
      } else {
        occupied.add(
          actor.initializeInWorld(
            worldSize,
            obstacles: _obstacles,
            occupied: occupied,
            walkableBounds: walkableBounds,
          ),
        );
      }
      nextActors[index] = actor;
    }

    actors
      ..clear()
      ..addAll(nextActors.whereType<PetRoamingActor>());
  }

  void update(double dt) {
    if (dt <= 0 || !dt.isFinite) return;
    final step = math.min(dt, .05);
    for (final actor in actors) {
      actor.update(
        step,
        worldSize,
        obstacles: _obstacles,
        walkableBounds: walkableBounds,
      );
    }
  }

  void tap(Offset position) {
    PetRoamingActor? closest;
    var nearest = double.infinity;
    for (final actor in actors) {
      final bounds = actor.boundsIn(worldSize);
      if (!bounds.contains(position)) continue;
      final distance = (bounds.center - position).distance;
      if (distance < nearest) {
        closest = actor;
        nearest = distance;
      }
    }
    closest?.tap();
  }
}
