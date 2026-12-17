import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/floors/game_floor_catalog.dart';
import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/gacha/presentation/orb_view.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/home/presentation/factory_home.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/shared/artwork/artwork_panel.dart';
import 'package:bounce_ball/shared/widgets/dialogs/bounce_dialog.dart';
import 'package:bounce_ball/shared/widgets/emblems/fruit_emblem.dart';
import 'package:bounce_ball/shared/widgets/wood_plaque_text_form_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el orbe va en la fila de las Súper bolas, un poco más grande', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final progress = DevelopmentProfile.createLaboratoryProgress()
      ..floorOrbs[defaultGameFloorId] = 1;
    final simulation = HomeSimulation(progress)
      ..area = const Size(400, 700)
      ..advance(.1);
    final working = ValueNotifier<Set<String>>(const {});
    addTearDown(simulation.dispose);
    addTearDown(working.dispose);
    await tester.runAsync(loadScenarioCatalog);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FactoryHome(
            progress,
            active: false,
            floor: gameFloorById(defaultGameFloorId),
            simulation: simulation,
            workingCommunityPetIds: working,
            onGacha: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    final orb = find.byKey(const ValueKey('home-orb-emblem-fruit-shop'));
    final product = simulation
        .ballsForFloor(defaultGameFloorId)
        .firstWhere((ball) => ball.art != null);
    final emblem = find.byKey(
      ValueKey('home-special-ball-$defaultGameFloorId-${product.art!.id}'),
    );
    expect(orb, findsOneWidget);
    expect(emblem, findsOneWidget);
    expect(
      tester.getSize(orb).width,
      greaterThan(tester.getSize(emblem).width),
    );
    expect(tester.getCenter(orb).dy, tester.getCenter(emblem).dy);

    // Al tocarlo se abre su diálogo, sin círculo de madera, con lo que hace.
    await tester.tap(orb);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final dialog = find.byType(BounceDialog);
    Finder inDialog(Finder finder) =>
        find.descendant(of: dialog, matching: finder);
    final definition = floorOrbById(defaultGameFloorId)!;
    expect(inDialog(find.text(definition.name(false))), findsOneWidget);
    expect(inDialog(find.byType(OrbView)), findsOneWidget);
    expect(inDialog(find.byType(FruitEmblem)), findsNothing);
    expect(inDialog(find.byType(FruitDetailStat)), findsNWidgets(3));
    expect(
      find.descendant(
        of: inDialog(find.byType(WoodPlaqueTextFormField)),
        matching: find.text(definition.effect(false)),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('close-orb-details')));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });
}
