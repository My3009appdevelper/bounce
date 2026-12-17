@Skip('Defense está en pausa')
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/rebote/data/rebote_progress.dart';
import 'package:bounce_ball/features/rebote/domain/rebote_run.dart';
import 'package:bounce_ball/features/rebote/game/rebote_art.dart';
import 'package:bounce_ball/features/rebote/game/rebote_game.dart';
import 'package:bounce_ball/features/rebote/presentation/rebote_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

HomeSimulation _home({bool withPet = true}) {
  final progress = Progress();
  if (withPet) {
    final pixels = whiteHamster.basePixels;
    progress.creditHomeConstruction(whiteHamster.id, pixels, pixels);
  }
  return HomeSimulation(progress);
}

Widget _app(
  HomeSimulation home,
  ReboteProgress progress, {
  bool active = true,
}) => MaterialApp(
  locale: const Locale('es'),
  supportedLocales: const [Locale('es'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(
    body: ReboteScreen(
      simulation: home,
      active: active,
      progress: progress,
      random: math.Random(3),
    ),
  ),
);

ReboteRun _run(WidgetTester tester) => tester
    .widget<GameWidget<ReboteGame>>(find.byType(GameWidget<ReboteGame>))
    .game!
    .run;

void _usePhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 640);
  addTearDown(tester.view.reset);
}

Future<void> _start(WidgetTester tester) async {
  await tester.tap(find.text('¡Jugar!'));
  await tester.pump();
}

Future<void> _tapArena(WidgetTester tester, double x, double y) async {
  final arena = find.byKey(const ValueKey('rebote-arena'));
  final bounds = ReboteArt.boundsOf(_run(tester).level + 1);
  final corner = tester.getTopLeft(arena);
  final scale = (tester.getBottomRight(arena).dx - corner.dx) / bounds.width;
  await tester.tapAt(corner + (Offset(x, y) - bounds.topLeft) * scale);
  await tester.pump();
}

void main() {
  testWidgets('juego una oleada, elijo carta y termino la corrida', (
    tester,
  ) async {
    _usePhone(tester);
    final progress = ReboteProgress(null);
    await tester.pumpWidget(_app(_home(), progress));
    await tester.pump();
    await _start(tester);

    final ball = _run(tester).balls.first;
    await _tapArena(tester, ball.x, ball.y);
    final zone = _run(tester).zones[4];
    await _tapArena(tester, zone.x - 30, zone.y - 20);
    expect(ball.zone, 4);

    await tester.tap(find.byKey(const ValueKey('rebote-speed')));
    await tester.tap(find.text('Oleada 1'));
    await tester.pump();
    for (var i = 0; i < 2000; i++) {
      if (_run(tester).phase != RebotePhase.wave) break;
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump();
    expect(_run(tester).phase, RebotePhase.choosing);

    await tester.tap(find.byKey(const ValueKey('rebote-card-0')));
    await tester.pump();
    expect(_run(tester).phase, RebotePhase.preparing);

    await tester.tap(find.byKey(const ValueKey('rebote-quit')));
    // El juego no se queda quieto: se espera a que abra el diálogo.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Terminar'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(progress.best, 1);
    expect(progress.diamonds, greaterThan(0));

    await tester.tap(find.text('Continuar'));
    await tester.pump();
    expect(find.text('Defiende tu edificio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('antes de una oleada con tema sale el aviso', (tester) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);
    final warning = find.byKey(const ValueKey('rebote-warning'));
    expect(warning, findsNothing);

    // Como si ya llevara cuatro; tocar una bola vuelve a pintar.
    _run(tester).wave = 4;
    final ball = _run(tester).balls.first;
    await _tapArena(tester, ball.x, ball.y);
    expect(warning, findsOneWidget);
    expect(find.textContaining('Estampida'), findsOneWidget);

    await tester.tap(find.text('Oleada 5'));
    await tester.pump();
    expect(warning, findsNothing);
  });

  testWidgets('saco una bola desde la barra y la pongo en otro marco', (
    tester,
  ) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);
    final ball = _run(tester).roster.first;
    final emblem = find.byKey(ValueKey('rebote-bar-${ball.id}'));

    await tester.tap(emblem);
    await tester.pump();
    expect(ball.zone, -1);
    expect(_run(tester).balls, isNot(contains(ball)));

    await tester.tap(emblem);
    await tester.pump();
    final zone = _run(tester).zones[4];
    await _tapArena(tester, zone.x, zone.y);
    expect(ball.zone, 4);
    expect(_run(tester).balls, contains(ball));

    await tester.longPress(emblem);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('Daño'), findsOneWidget);
    expect(find.text('Velocidad'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('regreso todas y con tocar un marco se van poniendo', (
    tester,
  ) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);
    final order = _run(tester).roster;

    await tester.tap(find.byKey(const ValueKey('rebote-return')));
    await tester.pump();
    expect(_run(tester).balls, isEmpty);

    final zone = _run(tester).zones[3];
    for (var i = 0; i < order.length; i++) {
      await _tapArena(tester, zone.x, zone.y);
      expect(order[i].zone, 3, reason: 'la bola $i, de mejor a peor');
      expect(_run(tester).balls, hasLength(i + 1));
    }
    // Sin nada en la barra, tocar el marco ya no mueve nada.
    await _tapArena(tester, zone.x - 40, zone.y - 30);
    expect(_run(tester).balls, hasLength(order.length));
  });

  testWidgets('en automático empieza las oleadas y elige cartas', (
    tester,
  ) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);

    await tester.tap(find.byKey(const ValueKey('rebote-auto')));
    for (var i = 0; i < 3000 && _run(tester).wave < 2; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(_run(tester).wave, 2);
  });

  testWidgets('sin mascotas también se puede jugar', (tester) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(withPet: false), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);

    expect(_run(tester).companion, isNull);
    expect(_run(tester).balls, hasLength(3));
  });

  testWidgets('entran solas mis mejores bolas', (tester) async {
    _usePhone(tester);
    final home = _home();
    for (final art in home.progress.catalog.floors.first.products.take(5)) {
      home.progress.specialUnits[art.id] = 1;
    }
    final owned = home.availableBalls();
    expect(owned.length, greaterThan(3));
    await tester.pumpWidget(_app(home, ReboteProgress(null)));
    await tester.pump();
    await _start(tester);
    expect(_run(tester).balls, hasLength(owned.length));
  });

  testWidgets('tocar un marco sin nada que poner ofrece más lugar', (
    tester,
  ) async {
    _usePhone(tester);
    await tester.pumpWidget(_app(_home(), ReboteProgress(null)));
    await tester.pump();
    await _start(tester);
    final zone = _run(tester).zones[5];
    await _tapArena(tester, zone.x, zone.y);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.byKey(const ValueKey('rebote-widen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('al salir de la pestaña la corrida se congela', (tester) async {
    _usePhone(tester);
    final home = _home();
    final progress = ReboteProgress(null);
    await tester.pumpWidget(_app(home, progress));
    await tester.pump();
    await _start(tester);
    await tester.tap(find.text('Oleada 1'));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(_app(home, progress, active: false));
    final frozen = _run(tester).time;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(_run(tester).time, frozen);
  });

  test('los diamantes, el récord y las mejoras se guardan', () async {
    final directory = await Directory.systemTemp.createTemp('rebote');
    addTearDown(() => directory.delete(recursive: true));
    final progress = ReboteProgress(directory);
    await progress.finishRun(reward: 100, cleared: 12);
    await progress.buy(ReboteUpgrade.strength);
    await progress.chooseCompanion(whiteHamster.id);

    final again = ReboteProgress(directory);
    await again.load();

    expect(again.diamonds, 80);
    expect(again.best, 12);
    expect(again.upgrades.strength, 1);
    expect(again.companionId, whiteHamster.id);
  });

  testWidgets('en el menú subo de nivel una carta de piso', (tester) async {
    _usePhone(tester);
    final progress = ReboteProgress(null)..diamonds = 60;
    await tester.pumpWidget(_app(_home(), progress));
    await tester.pump();

    final emblem = find.byKey(const ValueKey('rebote-slot-twin'));
    await tester.ensureVisible(emblem);
    await tester.pumpAndSettle();
    await tester.tap(emblem);
    await tester.pumpAndSettle();
    expect(find.textContaining('Épica'), findsOneWidget);

    final buy = find.byKey(const ValueKey('rebote-slot-buy'));
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    await tester.pumpAndSettle();
    expect(progress.cardLevel(ReboteBlock.fruitShop, ReboteSlot.twin), 2);
    expect(find.text('2/10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('los niveles de las cartas se guardan', () async {
    final directory = await Directory.systemTemp.createTemp('rebote');
    addTearDown(() => directory.delete(recursive: true));
    final progress = ReboteProgress(directory);
    await progress.finishRun(reward: 100, cleared: 1);
    await progress.buyCard(ReboteBlock.farm, ReboteSlot.aura);

    final again = ReboteProgress(directory);
    await again.load();

    expect(again.diamonds, 40);
    expect(again.cardLevel(ReboteBlock.farm, ReboteSlot.aura), 2);
    expect(again.upgrades.cardLevel(ReboteBlock.farm, ReboteSlot.aura), 2);
  });
}
