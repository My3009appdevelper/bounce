import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../domain/home_simulation.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../pets/scene/pet_roaming_scene.dart';

class HomePets extends StatelessWidget {
  const HomePets({
    required this.simulation,
    required this.workingCommunityPetIds,
    required this.active,
    this.pets = homePets,
    this.pageAnimation,
    this.prop,
    super.key,
  });

  final PetSceneProp Function(Size area)? prop;

  final HomeSimulation simulation;
  final List<PetDefinition> pets;
  final ValueListenable<Set<String>> workingCommunityPetIds;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
    valueListenable: workingCommunityPetIds,
    builder: (context, workingPets, _) => ValueListenableBuilder<int>(
      valueListenable: simulation.unlockedPets,
      builder: (context, _, _) => PetRoamingScene(
        pets: [
          for (final pet in pets)
            if (simulation.isUnlocked(pet) && !workingPets.contains(pet.id))
              pet,
        ],
        active: active,
        pageAnimation: pageAnimation,
        prop: prop,
      ),
    ),
  );
}
