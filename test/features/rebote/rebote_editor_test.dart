@Skip('Defense está en pausa')
library;

import 'dart:io';

import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/rebote/data/rebote_scenario_repository.dart';
import 'package:bounce_ball/features/rebote/domain/rebote_scenario.dart';
import 'package:bounce_ball/features/rebote/game/rebote_art.dart';
import 'package:bounce_ball/features/rebote/presentation/rebote_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un repositorio en memoria: el editor no toca archivos en las pruebas.
class _Memory extends ReboteScenarioRepository {
  _Memory(this.scenario) : super(directory: Directory('.'), drafts: false);

  ReboteScenario scenario;

  @override
  Future<ReboteScenario> load() async => scenario;

  @override
  Future<void> saveDraft(ReboteScenario value) async => scenario = value;
}

final _empty = ReboteScenario(
  ground: 'assets/images/edificio/suelos/cesped-fruteria.webp',
  house: 'assets/images/hogar/casas/wooden-house1.webp',
);

Future<void> _open(WidgetTester tester, _Memory memory) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 760);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ReboteEditorScreen(
        simulation: HomeSimulation(Progress()),
        repository: memory,
      ),
    ),
  );
  // El catálogo de objetos se lee de los recursos.
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

/// Punto de la pantalla donde cae esa casilla.
Offset _cell(WidgetTester tester, int col, int row, {int stage = 1}) {
  final canvas = find.byKey(const ValueKey('editor-canvas'));
  final bounds = ReboteArt.boundsOf(stage);
  final corner = tester.getTopLeft(canvas);
  final scale = (tester.getBottomRight(canvas).dx - corner.dx) / bounds.width;
  final (x, y) = ReboteScenario.centerOf(col, row);
  return corner + (Offset(x, y) - bounds.topLeft) * scale;
}

void main() {
  testWidgets('dibujo el camino, deshago y pongo un marco', (tester) async {
    final memory = _Memory(_empty);
    await _open(tester, memory);

    final gesture = await tester.startGesture(_cell(tester, -2, -6));
    for (var row = -5; row <= -2; row++) {
      await tester.pump();
      await gesture.moveTo(_cell(tester, -2, row));
    }
    await gesture.up();
    await tester.pump();
    expect(memory.scenario.path.map((step) => (step.col, step.row)), [
      (-2, -6),
      (-2, -5),
      (-2, -4),
      (-2, -3),
      (-2, -2),
    ]);

    await tester.tap(find.byKey(const ValueKey('editor-tool-frames')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('editor-frame-marco_madera_delgado')),
    );
    await tester.pump();
    expect(memory.scenario.zones.single.stage, 1);
    expect(memory.scenario.problem, isNull);

    await tester.tap(find.byTooltip('Deshacer'));
    await tester.pump();
    expect(memory.scenario.zones, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en la etapa 2 alargo el camino desde la casa', (tester) async {
    final memory = _Memory(
      _empty.copyWith(
        path: const [RebotePathCell(-4, -7), RebotePathCell(-4, -8)],
      ),
    );
    await _open(tester, memory);
    await tester.tap(find.byKey(const ValueKey('editor-stage-2')));
    await tester.pump();

    final gesture = await tester.startGesture(_cell(tester, -4, -8, stage: 2));
    for (var row = -9; row >= -11; row--) {
      await tester.pump();
      await gesture.moveTo(_cell(tester, -4, row, stage: 2));
    }
    await gesture.up();
    await tester.pump();

    expect(memory.scenario.path.map((step) => (step.row, step.stage)), [
      (-7, 1),
      (-8, 1),
      (-9, 2),
      (-10, 2),
      (-11, 2),
    ]);
  });

  testWidgets('arrastro un marco a otro lugar', (tester) async {
    final memory = _Memory(
      _empty.copyWith(zones: const [ReboteZone('cuadrado_256', -120, -240)]),
    );
    await _open(tester, memory);
    await tester.tap(find.byKey(const ValueKey('editor-tool-frames')));
    await tester.pump();

    final gesture = await tester.startGesture(_cell(tester, -2, -4));
    await tester.pump();
    await gesture.moveTo(_cell(tester, -1, -2));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    final zone = memory.scenario.zones.single;
    expect((zone.x, zone.y), (-60.0, -120.0));
    expect(find.text('Quitar'), findsOneWidget);
    await tester.tap(find.text('Quitar'));
    await tester.pump();
    expect(memory.scenario.zones, isEmpty);
  });
}
