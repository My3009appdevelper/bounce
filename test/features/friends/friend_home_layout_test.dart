import 'dart:io';

import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('friend-home');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => directory.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, null);
    await directory.delete(recursive: true);
  });

  test('la visita ignora los objetos que este juego no conoce', () async {
    final scene = await HomeLayoutRepository.visitLayout({
      'schema_version': scenarioSchemaVersion,
      'id': 'home_layout_2',
      'name': 'Home 2',
      'backgroundColor': '#87A85C',
      'groundAsset': 'assets/images/no-existe.webp',
      'seed': 2,
      'objects': [
        {'id': 'a', 'asset_id': 'cerca_ramas', 'x': .5, 'y': .5},
        {'id': 'b', 'asset_id': 'de_otra_version', 'x': .4, 'y': .4},
      ],
    });

    expect(scene.id, 'home_layout_2');
    expect(scene.objects.map((object) => object.assetId), ['cerca_ramas']);
    expect(scene.groundAsset, isNot('assets/images/no-existe.webp'));
  });
}
