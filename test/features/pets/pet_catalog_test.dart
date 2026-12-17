import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:bounce_ball/features/home/presentation/home_pets.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/scene/pet_roaming_scene.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';

void main() {
  test('home pets share the complete default action set', () {
    expect(homePets, hasLength(11));
    expect(petForFrame(0), same(whiteHamster));
    expect(petForFrame(1), same(cappuccinoHamster));
    expect(petForFrame(2), same(whiteRabbit));
    expect(petForFrame(3), same(grayLopRabbit));
    expect(petForFrame(4), same(sableFerret));
    expect(petForFrame(5), same(orangeTabbyCat));
    expect(petForFrame(6), same(blackCat));
    expect(petForFrame(7), same(siameseCat));
    expect(petForFrame(8), same(bengalCat));
    expect(petForFrame(9), same(orientalShorthairCat));
    expect(petForFrame(10), same(memori));

    for (final pet in homePets) {
      expect(pet.clips, same(defaultPetClips));
      expect(pet.clips.keys, containsAll(PetAction.values));
      expect(pet.clips, hasLength(PetAction.values.length));
    }

    expect(whiteHamster.assetFor(PetAction.idle), endsWith('/idle.png'));
    expect(cappuccinoHamster.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(cappuccinoHamster.assetFor(PetAction.eat), endsWith('/eat.webp'));
    expect(whiteRabbit.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(sableFerret.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(orangeTabbyCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(blackCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(siameseCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    for (final pet in homePets) {
      expect(File(pet.constructionAsset).existsSync(), isTrue, reason: pet.id);
      for (final action in PetAction.values) {
        expect(File(pet.assetFor(action)).existsSync(), isTrue, reason: pet.id);
      }
    }
    expect(whiteHamster.nameEs, 'Hámster blanco');
    expect(cappuccinoHamster.nameEs, 'Hámster capuchino');
    expect(whiteRabbit.nameEs, 'Conejo blanco');
    expect(grayLopRabbit.nameEs, 'Conejo belier gris');
    expect(sableFerret.nameEs, 'Hurón sable');
    expect(orangeTabbyCat.nameEs, 'Gato naranja atigrado');
    expect(blackCat.nameEs, 'Gato negro');
    expect(siameseCat.nameEs, 'Gato siamés');
  });

  test('solo suben de nivel las mascotas que se tienen', () {
    final progress = Progress()
      ..floorOrbs['fruit-shop'] = 1
      ..creditHomeConstruction(
        whiteHamster.id,
        whiteHamster.basePixels,
        whiteHamster.basePixels,
      );
    progress.currentStand.coloredBalls.addAll([
      for (var i = 1; i < 100; i++)
        ColoredBall(progress.currentStand.art.mainPigment),
    ]);
    final simulation = HomeSimulation(progress)..area = const Size(60, 60);
    addTearDown(simulation.dispose);
    final before = progress.homeConstruction(whiteHamster.id);

    simulation.advance(5);

    expect(progress.homeConstruction(whiteHamster.id), greaterThan(before));
    expect(progress.homeConstruction(cappuccinoHamster.id), 0);
    expect(simulation.isUnlocked(cappuccinoHamster), isFalse);
  });

  testWidgets('a pet assigned to Community leaves Home and returns on recall', (
    tester,
  ) async {
    final progress = Progress()
      ..creditHomeConstruction(
        whiteHamster.id,
        whiteHamster.basePixels,
        whiteHamster.basePixels,
      );
    final simulation = HomeSimulation(progress);
    final workingPets = ValueNotifier<Set<String>>({whiteHamster.id});

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 360,
          height: 180,
          child: HomePets(
            simulation: simulation,
            workingCommunityPetIds: workingPets,
            active: false,
          ),
        ),
      ),
    );

    // Revisa la lista de mascotas que la casa muestra, no el dibujo en pantalla.
    List<String> housePetIds() => [
      for (final pet
          in tester.widget<PetRoamingScene>(find.byType(PetRoamingScene)).pets)
        pet.id,
    ];

    expect(housePetIds(), isNot(contains(whiteHamster.id)));

    workingPets.value = const {};
    await tester.pump();

    expect(housePetIds(), contains(whiteHamster.id));

    await tester.pumpWidget(const SizedBox.shrink());
    workingPets.dispose();
    simulation.dispose();
  });

  test('every catalog pet keeps the default frame dimensions', () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    for (final pet in homePets) {
      for (final entry in pet.clips.entries) {
        final bytes = await rootBundle.load(pet.assetFor(entry.key));
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();

        expect(image.width, pet.frameSize * entry.value.frames);
        expect(image.height, pet.frameSize);
        image.dispose();
      }
    }
  });
}
