import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/settings/presentation/balance_editor.dart';
import 'package:bounce_ball/core/theme/bounce_theme.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:bounce_ball/features/settings/presentation/market_balance_summary.dart';

void main() {
  testWidgets('game settings keeps the factory sections and wood actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: bounceTheme(Brightness.dark),
        home: BalanceEditor(
          balance: const GameBalance.defaults(),
          spanish: true,
        ),
      ),
    );

    expect(find.text('Ajustes del juego'), findsOneWidget);
    expect(find.text('Resumen del mercado'), findsOneWidget);
    expect(find.text('Clientes y vehículos'), findsOneWidget);
    expect(find.text('Progresión avanzada por nivel'), findsOneWidget);
    expect(find.text('Características'), findsOneWidget);
    expect(find.text('Economía y oro'), findsOneWidget);
    expect(find.text('Venta de frutas'), findsOneWidget);
    expect(find.text('Precios de bolas'), findsOneWidget);
    expect(find.text('Tiempos básicos por nivel'), findsNothing);
    expect(find.text('Primera bola blanca adicional'), findsNothing);
    expect(find.text('Cargar valores iniciales'), findsOneWidget);
    expect(find.text('Aplicar cambios'), findsOneWidget);

    final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
    final summary = tester.getRect(find.byType(MarketBalanceSummary));
    expect(summary.height, greaterThan(0));
    expect(summary.overlaps(viewport), isTrue);
  });

  testWidgets('market rows open an editable parameter dialog', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: bounceTheme(Brightness.dark),
        home: BalanceEditor(
          balance: const GameBalance.defaults(),
          spanish: true,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('market-vehicle-retail')));
    await tester.pumpAndSettle();

    expect(find.text('Editar Cliente'), findsOneWidget);
    expect(find.text('Segundos entre clientes'), findsOneWidget);
    expect(find.text('Segundos menos por mejora'), findsOneWidget);
    expect(find.text('Máximo de frutas por cliente'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('market-edit-customerInterval')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('market-edit-customerInterval')),
      '30',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('market-vehicle-retail')));
    await tester.pumpAndSettle();
    final editedField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('market-edit-customerInterval')),
    );
    expect(editedField.controller?.text, '30');
  });
}
