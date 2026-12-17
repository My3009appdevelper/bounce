import 'dart:io';
import 'dart:ui' as ui;

import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/factory/game/planting_bed.dart';
import 'package:bounce_ball/features/floors/game_floor_catalog.dart';
import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:bounce_ball/features/missions/presentation/new_harvest.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final floors = defaultFloorCatalog.floors;

  test('el edificio tiene los 10 pisos de Agricultura, en orden', () {
    expect(floors.map((floor) => floor.id), [
      for (final orb in floorOrbDefinitions) orb.floorId,
    ]);
    for (final (index, floor) in floors.indexed) {
      expect(floor.products, hasLength(15), reason: floor.id);
      expect(floor.requiredHarvests, index, reason: floor.id);
      expect(missionsFor(floor.id), isNotEmpty, reason: floor.id);
    }
    expect(defaultFloorCatalog.products, hasLength(150));
  });

  test('cada producto tiene su imagen y esta se empaqueta', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final art in defaultFloorCatalog.products) {
      final file = File(art.asset!);
      expect(file.existsSync(), isTrue, reason: art.id);
      final folder = art.asset!.substring(0, art.asset!.lastIndexOf('/') + 1);
      expect(pubspec, contains('- $folder'), reason: art.id);
    }
  });

  test('cada piso tiene su fachada, marco, suelo y portada', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final building = gameFloorDefinitions.skip(1).toList();

    expect(building.map((floor) => floor.id), floors.map((floor) => floor.id));
    for (final (index, floor) in building.indexed) {
      expect(floor.number, index + 1, reason: floor.id);
      expect(floor.specialBallArtIds, [
        for (final art in floors[index].products) art.id,
      ]);
      for (final asset in [
        floor.facadeAsset,
        floor.fenceAsset,
        floor.groundAsset,
        floor.previewAsset,
      ]) {
        expect(File(asset).existsSync(), isTrue, reason: asset);
        final folder = asset.substring(0, asset.lastIndexOf('/') + 1);
        expect(pubspec, contains('- $folder'), reason: asset);
      }
    }
    for (final pick in [
      (GameFloorDefinition floor) => floor.facadeAsset,
      (GameFloorDefinition floor) => floor.fenceAsset,
      (GameFloorDefinition floor) => floor.groundAsset,
      (GameFloorDefinition floor) => floor.previewAsset,
    ]) {
      expect(building.map(pick).toSet(), hasLength(10));
    }
  });

  testWidgets('cada piso tiene su bancal, todos del mismo tamaño', (
    tester,
  ) async {
    final building = gameFloorDefinitions.skip(1).toList();
    expect(building.map((floor) => floor.bedAsset).toSet(), hasLength(10));
    await tester.runAsync(() async {
      for (final floor in building) {
        final codec = await ui.instantiateImageCodec(
          await File(floor.bedAsset).readAsBytes(),
        );
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (1402, 1122), reason: floor.id);
      }
    });
  });

  testWidgets('el edificio carga sus bancales', (tester) async {
    await tester.runAsync(() async {
      final game = FactoryGame(Progress(), onEconomyChanged: () {});
      await game.onLoad();
      for (final floor in gameFloorDefinitions) {
        await game.images.load(PlantingBed.imageFor(floor.bedAsset));
      }
    });
  });

  testWidgets('las fachadas dejan libre el hueco de la puerta', (tester) async {
    await tester.runAsync(() async {
      for (final floor in gameFloorDefinitions.skip(1)) {
        final codec = await ui.instantiateImageCodec(
          await File(floor.facadeAsset).readAsBytes(),
        );
        final image = (await codec.getNextFrame()).image;
        final data = (await image.toByteData())!;
        final x = image.width ~/ 2;
        final y = image.height * 3 ~/ 4;
        expect(
          data.getUint8((y * image.width + x) * 4 + 3),
          0,
          reason: floor.facadeAsset,
        );
      }
    });
  });

  test('el oro y los precios siguen subiendo hasta el último piso', () {
    final progress = Progress()..harvests = floors.length - 1;

    expect(progress.topFloor, floors.last);
    expect(defaultFloorCatalog.tierOf(floors.last.products.last), 149);
    expect(progress.harvestMultiplier(floors.first), 19683);
    expect(progress.harvestMultiplier(floors.last), 1);
  });

  testWidgets('Florecer cabe en un teléfono aunque haya 9 pisos abiertos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final progress = Progress()..harvests = floors.length - 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showNewHarvest(context, progress),
            child: const Text('go'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
