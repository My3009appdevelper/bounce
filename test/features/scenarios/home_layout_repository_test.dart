import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_editor_screen.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScenarioCatalog);

  late Directory profileDirectory;
  late HomeLayoutRepository repository;

  setUp(() async {
    profileDirectory = await Directory.systemTemp.createTemp(
      'bounceball-home-layouts-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => profileDirectory.path,
        );
    repository = HomeLayoutRepository(profileDirectory);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (await profileDirectory.exists()) {
      await profileDirectory.delete(recursive: true);
    }
  });

  test('loads exactly three fixed, empty home layouts by default', () async {
    final layouts = await repository.loadLayouts(unlockedArtworkIds: const {});

    expect(layouts, hasLength(3));
    expect(layouts.map((layout) => layout.id), [
      'home_layout_1',
      'home_layout_2',
      'home_layout_3',
    ]);
    for (final layout in layouts) {
      expect(layout.worldSize, homeLayoutWorldSize);
      expect(layout.camera.minZoom, .5);
      expect(layout.camera.initialZoom, 1);
      expect(layout.camera.maxZoom, 1.5);
      expect(layout.objects, isEmpty);
    }
  });

  test(
    'clearing local layouts removes saved layouts and the selection',
    () async {
      final layouts = await repository.loadLayouts(
        unlockedArtworkIds: const {},
      );
      await repository.save(layouts[1], unlockedArtworkIds: const {});
      await repository.saveSelectedLayoutId('home_layout_2');
      final savedFile = File(
        '${profileDirectory.path}${Platform.pathSeparator}home-layouts'
        '${Platform.pathSeparator}home_layout_2.json',
      );
      expect(await savedFile.exists(), isTrue);

      await repository.clearLocalLayouts();

      expect(await savedFile.parent.exists(), isFalse);
      expect(await repository.loadSelectedLayoutId(), 'home_layout_1');
      final fresh = await repository.loadLayouts(unlockedArtworkIds: const {});
      expect(fresh.map((layout) => layout.objects.length), [0, 0, 0]);
    },
  );

  test('clearing local layouts is harmless when none were saved', () async {
    await repository.clearLocalLayouts();
    await repository.clearLocalLayouts();

    expect(await repository.loadSelectedLayoutId(), 'home_layout_1');
  });

  test(
    'saves each layout separately and only reloads unlocked artwork',
    () async {
      const appleArtworkId = 'apple_tree';
      final layouts = await repository.loadLayouts(
        unlockedArtworkIds: const {appleArtworkId},
      );
      final first = layouts.first.copyWith(
        objects: const [
          ScenarioObject(
            id: 'apple_tree_1',
            assetId: 'apple_tree',
            x: .5,
            y: .5,
          ),
        ],
      );

      await repository.save(first, unlockedArtworkIds: const {appleArtworkId});
      final reloaded = await repository.loadLayouts(
        unlockedArtworkIds: const {appleArtworkId},
      );

      expect(reloaded, hasLength(3));
      expect(reloaded.first.objects.single.assetId, 'apple_tree');
      expect(reloaded[1].objects, isEmpty);
      expect(
        (await repository.loadLayouts(
          unlockedArtworkIds: const {},
        )).first.objects,
        isEmpty,
      );
    },
  );

  test('remembers the selected home layout inside this save profile', () async {
    expect(await repository.loadSelectedLayoutId(), 'home_layout_1');

    await repository.saveSelectedLayoutId('home_layout_3');

    expect(await repository.loadSelectedLayoutId(), 'home_layout_3');
  });

  test(
    'restores all layouts and the selected Home from a cloud snapshot',
    () async {
      final cloudState = await repository.exportCloudState();
      cloudState['selected_id'] = 'home_layout_2';

      await repository.restoreCloudState(
        cloudState,
        unlockedArtworkIds: const {},
      );

      expect(await repository.loadSelectedLayoutId(), 'home_layout_2');
      expect(
        await repository.loadLayouts(unlockedArtworkIds: const {}),
        hasLength(3),
      );
    },
  );

  testWidgets('home editor fits a phone viewport without scenario tools', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        home: ScenarioEditorScreen.home(
          profileDirectory: profileDirectory,
          unlockedArtworkIds: const {},
          homeSimulation: null,
          workingCommunityPetIds: null,
          active: true,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Import JSON'), findsNothing);
    expect(find.byTooltip('Export scenario JSON'), findsNothing);
    expect(find.byTooltip('Create scenario'), findsNothing);
    expect(find.byTooltip('Duplicate scenario'), findsNothing);
    expect(find.byTooltip('Hide guides'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
  });
}
