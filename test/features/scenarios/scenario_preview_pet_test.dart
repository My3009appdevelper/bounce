import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:bounce_ball/features/scenarios/scenario_scene_view.dart';
import 'package:bounce_ball/shared/widgets/buttons/wood_plaque_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScenarioCatalog);

  testWidgets('mantener pulsado un botón con nombre emergente ejecuta su '
      'acción', (tester) async {
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: WoodPlaqueButton(
              tooltip: 'Farol',
              onPressed: () => taps++,
              onLongPress: () => holds++,
              child: const Icon(Icons.park),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.byType(WoodPlaqueButton));
    expect((taps, holds), (0, 1));
    await tester.tap(find.byType(WoodPlaqueButton));
    expect((taps, holds), (1, 1));
  });

  testWidgets('la vista previa admite una mascota de prueba', (tester) async {
    const object = ScenarioObject(
      id: 'o',
      assetId: 'lantern_medium_03',
      x: .5,
      y: .5,
    );
    const scene = ScenarioDefinition(
      id: 's',
      name: 's',
      seed: 1,
      backgroundColor: '#7a9c3f',
      groundAsset: 'assets/images/hogar/cespedes/cesped_sakura.webp',
      objects: [object],
    );
    Widget view({PetDefinition? pet, double fill = .5}) => MaterialApp(
      home: Scaffold(
        body: ScenarioSceneView(
          definition: scene,
          pets: const [],
          maxRenderedPets: 0,
          active: false,
          simulate: false,
          useVariants: false,
          selectedObjectId: 'o',
          fillViewport: true,
          previewObjectId: 'o',
          previewFill: fill,
          previewPet: pet,
          onDeleteSelected: () {},
        ),
      ),
    );
    Future<void> load() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
    }

    await tester.pumpWidget(view());
    await load();
    // Poner, arrastrar, cambiar y quitar la mascota sin errores al pintar.
    for (final pet in [whiteHamster, whiteRabbit]) {
      await tester.pumpWidget(view(pet: pet));
      await load();
      await tester.drag(find.byType(ScenarioSceneView), const Offset(40, 20));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(view(fill: 1));
    await load();
    expect(tester.takeException(), isNull);
  });
}
