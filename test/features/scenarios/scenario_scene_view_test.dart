import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:bounce_ball/features/scenarios/scenario_scene_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScenarioCatalog);

  testWidgets('Sakura view loads bundled art in a portrait viewport', (
    tester,
  ) async {
    final json =
        jsonDecode(
              await rootBundle.loadString(
                'assets/scenarios/sakura_garden.json',
              ),
            )
            as Map<String, dynamic>;
    final scene = ScenarioDefinition.fromJson(json);
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScenarioSceneView(
            definition: scene,
            pets: const [whiteHamster],
            active: false,
            simulate: false,
            showEditorGuides: true,
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pump();
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScenarioSceneView(
            definition: scene.copyWith(repeatGround: true),
            pets: const [whiteHamster],
            active: false,
            simulate: false,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
  });
}
