import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/shared/widgets/dialogs/completion_celebration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('al abrirse la Granja el juego se queda donde estaba', () {
    final progress = Progress()..harvests = 1;
    final jackfruit = progress.catalog.floors.first.products.last;
    while (progress.currentArt != jackfruit) {
      progress.creditAwayBounces(progress.currentStand, 100);
    }
    // Con el bono cada rebote pinta 3: que no se complete todavía.
    while (jackfruit.canvasCells - progress.paintedCells(jackfruit) > 10) {
      progress.creditAwayBounces(progress.currentStand, 1);
    }
    final game = FactoryGame(progress, onEconomyChanged: () {});
    expect(game.displayedFloor.id, 'fruit-shop');

    for (var i = 0; i < 400 && progress.activeFloor.id != 'farm'; i++) {
      game.update(.25);
    }

    expect(progress.activeFloor.id, 'farm');
    expect(game.displayedFloor.id, 'fruit-shop');
  });

  testWidgets('varios logros salen juntos en una sola pantalla', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => CompletionCelebration.showMany(
              context,
              title: 'Logros',
              items: [
                for (var i = 0; i < 15; i++)
                  (name: 'Cosa $i', image: const Placeholder(), badge: null),
              ],
              footer: const Text('pie'),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Logros'), findsOneWidget);
    for (var i = 0; i < 15; i++) {
      expect(find.text('Cosa $i'), findsOneWidget);
    }
    expect(find.text('pie'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('las celebraciones se cierran solas a los 5 segundos', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                CompletionCelebration.show(context, name: 'Logro'),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Logro'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Logro'), findsNothing);
    expect(find.text('abrir'), findsOneWidget);
  });
}
