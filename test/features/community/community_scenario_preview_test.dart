import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/scenarios/community_scenario_preview.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_scene_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScenarioCatalog);

  testWidgets('community scenario fills the screen without a pet count badge', (
    tester,
  ) async {
    const viewport = Size(390, 844);
    await tester.binding.setSurfaceSize(viewport);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CommunityScenarioPreview(
            petCounts: {'hamster_white': 10},
            active: false,
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();

    final scene = find.byType(ScenarioSceneView);
    expect(scene, findsOneWidget);
    expect(tester.getSize(scene), viewport);
    expect(find.textContaining('/ 10'), findsNothing);
    expect(find.textContaining('mascotas'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
  });
}
