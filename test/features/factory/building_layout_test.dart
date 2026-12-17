import 'dart:io';
import 'dart:ui';

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/factory/presentation/factory_screen.dart';
import 'package:bounce_ball/features/factory/presentation/rain_overlay.dart';
import 'package:bounce_ball/features/factory/presentation/upgrade_page.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calls implements Canvas {
  final names = <Symbol>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    names.add(invocation.memberName);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no se enseña lo que todavía no se puede desbloquear', () {
    final progress = Progress();
    final floor = progress.catalog.floors.first;

    expect(progress.marketOnSale(floor, MarketOrderKind.retail), isTrue);
    for (final kind in MarketOrderKind.values.skip(1)) {
      expect(progress.marketOnSale(floor, kind), isFalse, reason: kind.name);
    }
  });

  testWidgets('el edificio solo pone los botones que ya se pueden usar', (
    tester,
  ) async {
    final progress = Progress();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarketUpgrades(
            progress,
            floor: progress.catalog.floors.first,
            arrivalClock: ValueNotifier(0),
            arrivalProgress: (_) => 0,
            onSpeedUpCustomers: null,
            onSpeedUpTrucks: null,
            onSpeedUpShips: null,
            onExtra: (_) => null,
          ),
        ),
      ),
    );

    expect(find.byType(FloorUpgradeTile), findsOneWidget);
  });

  test('la lluvia se dibuja de un solo golpe y solo cuando llueve', () {
    final dry = _Calls();
    RainPainter(ValueNotifier(null)).paint(dry, const Size(400, 700));
    final wet = _Calls();
    RainPainter(ValueNotifier(1)).paint(wet, const Size(400, 700));

    expect(dry.names, isEmpty);
    expect(wet.names.where((name) => name == #drawRawPoints), hasLength(1));
    expect(wet.names, isNot(contains(#drawLine)));
  });

  test('el juego avisa cuando llueve en el piso que se ve', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final game = FactoryGame(progress, onEconomyChanged: () {})
      ..onGameResize(Vector2(400, 700));
    game.update(.1);
    expect(game.rain.value, isNull);

    progress
      ..floorOrbs['fruit-shop'] = 1
      ..orbClock = 115;
    game.update(.1);
    expect(game.rain.value, isNotNull);
  });

  testWidgets('pantalla: mejoras en una tira, fila de 10 y lluvia en todo', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final directory = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('building'),
    ))!;
    await tester.runAsync(
      () => SaveStore(directory).save(Progress()..floorOrbs['fruit-shop'] = 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FactoryScreen(
          onLanguage: (_) {},
          onAppearance: (_) {},
          openStore: () async => SaveStore(directory),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        for (final element in find.byType(Image).evaluate()) {
          await tester.runAsync(
            () => precacheImage((element.widget as Image).image, element),
          );
        }
      }
    }

    await settle();

    // La tira de mejoras arriba, la fila de compradores debajo.
    final queue = find.byKey(const ValueKey('customer-queue-space'));
    final button = tester.getRect(find.byType(FloorUpgradeTile));
    expect(button.bottom, lessThanOrEqualTo(tester.getTopLeft(queue).dy));
    Offset slot(int index) =>
        tester.getCenter(find.byKey(ValueKey('market-slot-$index')));
    expect(slot(4).dy, slot(0).dy);
    expect(slot(5).dy, greaterThan(slot(0).dy));
    expect(slot(5).dx, slot(0).dx);
    expect(find.byKey(const ValueKey('market-slot-9')), findsOneWidget);
    expect(find.byKey(const ValueKey('market-slot-10')), findsNothing);
    expect(tester.getSize(queue).height, lessThan(170));
    const screen = Size(400, 800);
    expect(tester.getSize(find.byType(RainOverlay)), screen);

    await tester.tap(find.byTooltip('Pets'));
    await settle();
    expect(tester.getSize(find.byType(RainOverlay)), screen);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
