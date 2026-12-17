import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:bounce_ball/features/pets/presentation/pet_progress_dialog.dart';
import 'package:bounce_ball/shared/artwork/artwork_panel.dart'
    show FruitDetailStat;
import 'package:bounce_ball/shared/widgets/game_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _openDialog(WidgetTester tester, HomeSimulation simulation) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('es'),
      supportedLocales: const [Locale('en'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showPetProgress(context, simulation, whiteHamster),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

HomeSimulation _simulationAtLevel2() {
  // Nivel 2 con 1,000 px hacia el nivel 3.
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(2, whiteHamster.basePixels) + 1000,
    whiteHamster.basePixels,
  );
  final simulation = HomeSimulation(progress);
  addTearDown(simulation.dispose);
  return simulation;
}

void main() {
  testWidgets('el diálogo ordena nivel, barra, píxeles y características', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(500, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _openDialog(tester, _simulationAtLevel2());

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final title = find.text(whiteHamster.nameEs);
    final image = find.byKey(const ValueKey('pet-progress-image'));
    final level = find.byKey(const ValueKey('pet-progress-level'));
    final nextLevel = find.byKey(const ValueKey('pet-progress-next-level'));
    final bar = find.byKey(const ValueKey('pet-progress-bar'));
    final pixelsText = find.byKey(const ValueKey('pet-progress-pixels'));
    final characteristics = find.byTooltip('Píxeles por segundo');

    // Título, mascota, nivel actual, barra, píxeles y características, en
    // ese orden de arriba abajo.
    final order = [title, image, level, nextLevel, pixelsText, characteristics];
    for (var i = 0; i < order.length - 1; i++) {
      expect(order[i], findsOneWidget);
      expect(top(order[i]), lessThan(top(order[i + 1])), reason: 'paso $i');
    }

    expect(tester.widget<Text>(level).data, 'Nivel 2');
    expect(tester.widget<Text>(nextLevel).data, 'Nivel 3:');

    // "Nivel 3:" a la izquierda y la barra a su derecha, en la misma línea.
    expect(
      tester.getTopRight(nextLevel).dx,
      lessThan(tester.getTopLeft(bar).dx),
    );
    expect(
      tester.getCenter(nextLevel).dy,
      closeTo(tester.getCenter(bar).dy, 2),
    );

    // Los píxeles quedan debajo de la barra.
    expect(top(pixelsText), greaterThan(tester.getBottomLeft(bar).dy));
    expect(
      tester.widget<Text>(pixelsText).data,
      '${formatWholeNumber(1000)} / '
      '${formatWholeNumber(PetBalance.requiredPixels(3, whiteHamster.basePixels))}'
      ' px',
    );

    // Un solo valor de px/s, el de la mascota, con la fórmula local del juego:
    // nivel 2 → 0.50 + 10 × 1 / 40 = 0.75.
    // Cuadrados de madera (pedazos y px/s), sin divisores ni encabezado.
    expect(find.byType(FruitDetailStat), findsNWidgets(2));
    expect(
      find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.pixels,
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Píxeles por segundo'), findsOneWidget);
    expect(find.text('0.75 px/s'), findsOneWidget);
    expect(find.textContaining('px/s'), findsOneWidget);
    expect(find.textContaining('→'), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(find.text('Características'), findsNothing);
  });

  testWidgets('una mascota de nivel 0 no produce y el diálogo cabe', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 560)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final simulation = HomeSimulation(Progress());
    addTearDown(simulation.dispose);

    await _openDialog(tester, simulation);

    // Cabe en un teléfono pequeño sin desbordar.
    expect(tester.takeException(), isNull);
    expect(find.byType(FruitDetailStat), findsNWidgets(2));
    // Sin nivel no produce: muestra 0, no una raya.
    expect(find.text('0 px/s'), findsOneWidget);
    expect(find.text('—'), findsNothing);
  });
}
