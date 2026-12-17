import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/scenarios/community_scenario_preview.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_scene_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory supportDirectory;

  setUpAll(() async {
    // El repositorio de escenarios lee su configuración desde el directorio de
    // soporte de la app. En la prueba se usa un directorio temporal.
    supportDirectory = await Directory.systemTemp.createTemp(
      'community_preview_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => supportDirectory.path,
        );
    await loadScenarioCatalog();
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (await supportDirectory.exists()) {
      await supportDirectory.delete(recursive: true);
    }
  });

  testWidgets('community scenario fills the screen without a pet count badge', (
    tester,
  ) async {
    const viewport = Size(390, 844);
    await tester.binding.setSurfaceSize(viewport);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CommunityScenarioPreview(
            artworkId: 'apple_tree',
            petCounts: {'hamster_white': 10},
            active: false,
          ),
        ),
      ),
    );
    // El escenario y sus imágenes se leen de archivos reales: se espera a que
    // la escena aparezca, en lugar de usar un tiempo fijo.
    for (
      var attempt = 0;
      attempt < 100 && find.byType(ScenarioSceneView).evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }

    final scene = find.byType(ScenarioSceneView);
    expect(scene, findsOneWidget);
    // El visor ocupa toda la pantalla; el mundo del escenario es más grande y
    // se muestra con la cámara.
    final view = find.byType(InteractiveViewer);
    expect(view, findsOneWidget);
    expect(tester.getSize(view), viewport);
    expect(find.textContaining('/ 10'), findsNothing);
    expect(find.textContaining('mascotas'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
  });
}
