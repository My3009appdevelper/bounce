import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../home/presentation/home_pets.dart';
import '../home/domain/home_simulation.dart';
import '../pets/catalog/pet_catalog.dart';
import 'scenario_definition.dart';
import 'scenario_repository.dart';
import 'scenario_scene_view.dart';

class HomeScenarioGarden extends StatefulWidget {
  const HomeScenarioGarden({
    super.key,
    required this.simulation,
    required this.workingCommunityPetIds,
    required this.active,
    this.pageAnimation,
  });

  final HomeSimulation simulation;
  final ValueListenable<Set<String>> workingCommunityPetIds;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  State<HomeScenarioGarden> createState() => _HomeScenarioGardenState();
}

class _HomeScenarioGardenState extends State<HomeScenarioGarden> {
  final _repository = ScenarioRepository();
  final _variantSeedRandom = math.Random();
  Future<ScenarioDefinition>? _load;
  int _revision = -1;
  late int _variantSeed;

  int _nextVariantSeed({int? previous}) {
    var seed = _variantSeedRandom.nextInt(0x7fffffff);
    if (seed == previous) seed = (seed + 1) % 0x7fffffff;
    return seed;
  }

  @override
  void initState() {
    super.initState();
    _variantSeed = _nextVariantSeed();
  }

  @override
  void didUpdateWidget(covariant HomeScenarioGarden oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _variantSeed = _nextVariantSeed(previous: _variantSeed);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: ScenarioRepository.revision,
    builder: (context, revision, _) {
      if (_load == null || revision != _revision) {
        _revision = revision;
        _load = _repository.load('sakura_garden');
      }
      return ValueListenableBuilder<Set<String>>(
        valueListenable: widget.workingCommunityPetIds,
        builder: (context, workingPets, _) => ValueListenableBuilder<int>(
          valueListenable: widget.simulation.unlockedPets,
          builder: (context, _, _) => FutureBuilder<ScenarioDefinition>(
            future: _load,
            builder: (context, snapshot) {
              if (snapshot.hasError || !snapshot.hasData) {
                if (snapshot.hasError) {
                  return HomePets(
                    simulation: widget.simulation,
                    workingCommunityPetIds: widget.workingCommunityPetIds,
                    active: widget.active,
                    pageAnimation: widget.pageAnimation,
                  );
                }
                return const ColoredBox(color: Color(0xFF87A85C));
              }
              final pets = [
                for (final pet in homePets)
                  if (widget.simulation.isUnlocked(pet) &&
                      !workingPets.contains(pet.id))
                    pet,
              ];
              return ScenarioSceneView(
                definition: snapshot.data!,
                variantSeed: _variantSeed,
                pets: pets,
                active: widget.active,
                pageAnimation: widget.pageAnimation,
                maxRenderedPets: 6,
                worldSizeOverride: scenarioHomeWorldSize,
              );
            },
          ),
        ),
      );
    },
  );
}
