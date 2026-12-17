import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/gacha/presentation/gacha_dialog.dart';
import 'package:bounce_ball/features/gacha/presentation/gacha_reward.dart';
import 'package:bounce_ball/features/gacha/presentation/orb_view.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada boleto da la mascota y el orbe de un piso abierto', () {
    final progress = Progress()..gachaTickets = 1;

    final pull = progress.openTicket(math.Random(1))!;

    expect(pull.orb!.floorId, 'fruit-shop');
    expect(pull.orb!.isNew, isTrue);
    expect(pull.orb!.tier, OrbTier.crystal);
    expect(progress.floorOrbs, {'fruit-shop': 1});
  });

  test('al repetirse sube a dorado, arcoíris y cósmico, y ahí se queda', () {
    final progress = Progress()..gachaTickets = 40;
    final random = math.Random(3);
    final tiers = <OrbTier>[];

    for (var i = 0; i < 12; i++) {
      final orb = progress.openTicket(random)!.orb;
      if (orb != null) tiers.add(orb.tier);
    }

    expect(tiers.toSet(), OrbTier.values.toSet());
    expect(tiers, hasLength(OrbBalance.maxCopies));
    expect(progress.floorOrbs['fruit-shop'], OrbBalance.maxCopies);
  });

  test('el de Verdulería sale después de florecer', () {
    final progress = Progress()
      ..harvests = 1
      ..gachaTickets = 20;
    final random = math.Random(5);

    for (var i = 0; i < 20; i++) {
      progress.openTicket(random);
    }

    expect(progress.floorOrbs.keys.toSet(), {'fruit-shop', 'farm'});
  });

  test('los orbes se guardan en el teléfono', () {
    final progress = Progress()..floorOrbs['fruit-shop'] = 4;

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );

    expect(restored.floorOrbs, {'fruit-shop': 4});
  });

  test('cada orbe rebota en Mascotas en su piso', () {
    final progress = Progress()
      ..floorOrbs['fruit-shop'] = 3
      ..floorOrbs['farm'] = 1;

    final orbs = HomeSimulation(
      progress,
    ).availableBalls().where((ball) => ball.orb != null).toList();

    expect(orbs.map((ball) => ball.orb!.definition.floorId).toSet(), {
      'fruit-shop',
      'farm',
    });
    // La Verdulería no tiene mascotas: su orbe rebota con las de la Frutería.
    // Cada uno rebota en su piso.
    expect(
      orbs.every((ball) => ball.floorId == ball.orb!.definition.floorId),
      isTrue,
    );
    expect(orbs.first.level, OrbTier.golden.index + 1);
  });

  test('los diez orbes de la etapa 1 tienen su dibujo', () async {
    expect(floorOrbDefinitions, hasLength(10));
    for (final orb in floorOrbDefinitions) {
      expect((await rootBundle.load(orb.asset)).lengthInBytes, greaterThan(0));
    }
  });

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) show,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('el premio del boleto enseña también el orbe', (tester) async {
    final progress = Progress()..gachaTickets = 1;
    final pull = progress.openTicket(math.Random(1))!;

    await open(
      tester,
      (context) => showGachaReward(context, progress: progress, pull: pull),
    );

    expect(find.text(pull.pet.nameEs), findsOneWidget);
    expect(find.text('Orbe de Frutería'), findsOneWidget);
    expect(find.byType(OrbView), findsOneWidget);
    expect(find.textContaining('Lluvia'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('la máquina no enseña los orbes', (tester) async {
    final progress = Progress()..floorOrbs['fruit-shop'] = 3;

    await open(
      tester,
      (context) => showGachaDialog(
        context,
        progress: () => progress,
        onOpen: () => null,
      ),
    );

    expect(find.byType(OrbView), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
