import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:bounce_ball/features/scenarios/scenario_generation.dart';
import 'package:bounce_ball/features/scenarios/scenario_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScenarioCatalog);

  test(
    'the bundled Sakura scene parses and passes functional validation',
    () async {
      await loadScenarioCatalog();
      final json =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/scenarios/sakura_garden.json',
                ),
              )
              as Map<String, dynamic>;
      final scene = ScenarioDefinition.fromJson(json);

      expect(scene.id, 'sakura_garden');
      expect(scene.groundAsset, 'assets/images/hogar/cespedes/cesped_sakura.webp');
      expect(scene.objects, hasLength(15));
      expect(ScenarioValidator.validate(scene), isEmpty);
      expect(await ScenarioRepository().validateResources(scene), isEmpty);
      expect(
        ScenarioDefinition.fromJson(scene.toJson()).toJson(),
        scene.toJson(),
      );
    },
  );

  test('seeded variants produce the same layout for the same seed', () async {
    final json =
        jsonDecode(
              await rootBundle.loadString(
                'assets/scenarios/sakura_garden.json',
              ),
            )
            as Map<String, dynamic>;
    final scene = ScenarioDefinition.fromJson(json);

    expect(
      ScenarioGenerator.resolve(scene).toJson(),
      ScenarioGenerator.resolve(scene).toJson(),
    );
    expect(StableRandom(917).nextUint32(), StableRandom(917).nextUint32());
  });
}
