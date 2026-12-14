import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:bounce_ball/features/home/presentation/home_pets.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';

void main() {
  test('home pets share the complete default action set', () {
    expect(homePets, hasLength(10));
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

    for (final pet in homePets) {
      expect(pet.clips, same(defaultPetClips));
      expect(pet.clips.keys, containsAll(PetAction.values));
      expect(pet.clips, hasLength(PetAction.values.length));
    }

    expect(whiteHamster.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(cappuccinoHamster.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(cappuccinoHamster.assetFor(PetAction.eat), endsWith('/eat.webp'));
    expect(whiteRabbit.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(sableFerret.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(orangeTabbyCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(blackCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(siameseCat.assetFor(PetAction.idle), endsWith('/idle.webp'));
    expect(whiteHamster.nameEs, 'Hámster blanco');
    expect(cappuccinoHamster.nameEs, 'Hámster capuchino');
    expect(whiteRabbit.nameEs, 'Conejo blanco');
    expect(grayLopRabbit.nameEs, 'Conejo belier gris');
    expect(sableFerret.nameEs, 'Hurón sable');
    expect(orangeTabbyCat.nameEs, 'Gato naranja atigrado');
    expect(blackCat.nameEs, 'Gato negro');
    expect(siameseCat.nameEs, 'Gato siamés');
  });

  test('pets unlock in catalog order at level one', () {
    final locked = HomeSimulation(Progress());

    expect(locked.isAvailable(whiteHamster), isTrue);
    expect(locked.isAvailable(cappuccinoHamster), isFalse);
    expect(locked.isAvailable(whiteRabbit), isFalse);
    expect(locked.isAvailable(grayLopRabbit), isFalse);
    expect(locked.isAvailable(sableFerret), isFalse);
    expect(locked.isAvailable(orangeTabbyCat), isFalse);
    expect(locked.isAvailable(blackCat), isFalse);
    expect(locked.isAvailable(siameseCat), isFalse);

    final progress = Progress()
      ..creditHomeConstruction(
        whiteHamster.id,
        whiteHamster.basePixels,
        whiteHamster.basePixels,
      );
    final available = HomeSimulation(progress);

    expect(available.isAvailable(cappuccinoHamster), isTrue);
    expect(available.isAvailable(whiteRabbit), isFalse);
    expect(available.isAvailable(grayLopRabbit), isFalse);
    expect(available.isAvailable(sableFerret), isFalse);
    expect(available.isAvailable(orangeTabbyCat), isFalse);
    expect(available.isAvailable(blackCat), isFalse);
    expect(available.isAvailable(siameseCat), isFalse);

    progress.creditHomeConstruction(
      cappuccinoHamster.id,
      cappuccinoHamster.basePixels,
      cappuccinoHamster.basePixels,
    );

    expect(available.isAvailable(whiteRabbit), isTrue);

    progress.creditHomeConstruction(
      whiteRabbit.id,
      whiteRabbit.basePixels,
      whiteRabbit.basePixels,
    );

    expect(available.isAvailable(grayLopRabbit), isTrue);

    progress.creditHomeConstruction(
      grayLopRabbit.id,
      grayLopRabbit.basePixels,
      grayLopRabbit.basePixels,
    );

    expect(available.isAvailable(sableFerret), isTrue);

    expect(available.isAvailable(orangeTabbyCat), isFalse);
    progress.creditHomeConstruction(
      sableFerret.id,
      sableFerret.basePixels,
      sableFerret.basePixels,
    );

    expect(available.isAvailable(orangeTabbyCat), isTrue);

    expect(available.isAvailable(blackCat), isFalse);
    progress.creditHomeConstruction(
      orangeTabbyCat.id,
      orangeTabbyCat.basePixels,
      orangeTabbyCat.basePixels,
    );

    expect(available.isAvailable(blackCat), isTrue);

    expect(available.isAvailable(siameseCat), isFalse);
    progress.creditHomeConstruction(
      blackCat.id,
      blackCat.basePixels,
      blackCat.basePixels,
    );

    expect(available.isAvailable(siameseCat), isTrue);

    expect(available.isAvailable(bengalCat), isFalse);
    progress.creditHomeConstruction(
      siameseCat.id,
      siameseCat.basePixels,
      siameseCat.basePixels,
    );
    expect(available.isAvailable(bengalCat), isTrue);

    expect(available.isAvailable(orientalShorthairCat), isFalse);
    progress.creditHomeConstruction(
      bengalCat.id,
      bengalCat.basePixels,
      bengalCat.basePixels,
    );
    expect(available.isAvailable(orientalShorthairCat), isTrue);
  });

  test(
    'all available pets progress and newly available pets start next tick',
    () {
      final progress = Progress()
        ..creditHomeConstruction(
          whiteHamster.id,
          whiteHamster.basePixels,
          whiteHamster.basePixels,
        )
        ..creditHomeConstruction(
          cappuccinoHamster.id,
          cappuccinoHamster.basePixels - 1,
          cappuccinoHamster.basePixels,
        );
      progress.currentStand.coloredBalls.addAll([
        for (var i = 1; i < 100; i++)
          ColoredBall(progress.currentStand.art.mainPigment),
      ]);
      final simulation = HomeSimulation(progress)..area = const Size(60, 60);

      final hamsterBefore = progress.homeConstruction(whiteHamster.id);
      final capuchinoBefore = progress.homeConstruction(cappuccinoHamster.id);
      simulation.advance(5);

      final hamsterProgress =
          progress.homeConstruction(whiteHamster.id) - hamsterBefore;
      final capuchinoProgress =
          progress.homeConstruction(cappuccinoHamster.id) - capuchinoBefore;
      expect(hamsterProgress, greaterThan(0));
      expect(capuchinoProgress, hamsterProgress);
      expect(simulation.isAvailable(whiteRabbit), isTrue);
      expect(progress.homeConstruction(whiteRabbit.id), 0);

      simulation.advance(5);
      expect(progress.homeConstruction(whiteRabbit.id), greaterThan(0));
      simulation.dispose();
    },
  );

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

    expect(find.byKey(ValueKey(whiteHamster.id)), findsNothing);

    workingPets.value = const {};
    await tester.pump();

    expect(find.byKey(ValueKey(whiteHamster.id)), findsOneWidget);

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
