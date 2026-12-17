import 'package:bounce_ball/shared/widgets/game_icons.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:bounce_ball/features/boosts/domain/boost_balance.dart';
import 'package:bounce_ball/features/boosts/domain/boost_manager.dart';
import 'package:bounce_ball/features/boosts/presentation/boost_banner.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/home/domain/home_object_catalog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:bounce_ball/features/boosts/presentation/boost_signs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _run(
  BoostManager manager,
  int seconds, {
  bool pets = true,
  bool rush = false,
}) {
  for (var i = 0; i < seconds; i++) {
    manager.advance(
      1,
      normalGold: BigInt.from(100),
      unlocked: true,
      rushEligible: rush,
      petsEligible: pets,
    );
  }
}

/// Avanza hasta que aparece la oferta de Construcción.
BoostManager _withPetOffer() {
  final manager = BoostManager(random: math.Random(1));
  for (var i = 0; i < 200 && manager.petOffer == null; i++) {
    _run(manager, 1);
    if (manager.offer != null) manager.dismiss();
  }
  expect(manager.petOffer, BoostKind.construction);
  return manager;
}

String _bed(PetDefinition pet) => homeUnlockableObjects
    .firstWhere((object) => object.petId == pet.id)
    .assetId;

Progress _progressWithHamsterAt(int level) {
  final progress = Progress();
  progress.creditHomeConstruction(
    whiteHamsterId,
    PetBalance.cumulativePixels(level, whiteHamster.basePixels),
    whiteHamster.basePixels,
  );
  return progress;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ofertas', () {
    test('es un boost de Mascotas: el Edificio nunca lo ofrece', () {
      expect(BoostKind.construction.scope, BoostScope.pets);
      final manager = BoostManager(random: math.Random(5));
      for (var i = 0; i < 3000; i++) {
        _run(manager, 1, pets: false, rush: true);
        expect(manager.offer, isNot(BoostKind.construction));
        if (manager.offer != null) manager.dismiss();
      }
      expect(manager.petOffer, isNull);
    });

    test('solo se ofrece mientras alguna cama está en construcción', () {
      final manager = BoostManager(random: math.Random(1));
      _run(manager, 300, pets: false);
      expect(manager.petOffer, isNull);

      // En cuanto una cama empieza a construirse, la oferta ya puede salir
      // (su temporizador venció mientras no había cama).
      _run(manager, 1);
      expect(manager.petOffer, BoostKind.construction);
    });

    test('la oferta caduca a los 30 s y tarda 60 s en volver', () {
      final manager = _withPetOffer();

      _run(manager, 29);
      expect(manager.petOffer, BoostKind.construction);
      _run(manager, 2);
      expect(manager.petOffer, isNull);

      _run(manager, 55);
      expect(manager.petOffer, isNull, reason: 'sigue enfriando');
      _run(manager, 20);
      expect(manager.petOffer, BoostKind.construction);
    });

    test('rechazarla enfría 60 s', () {
      final manager = _withPetOffer();

      manager.dismissPetOffer();
      expect(manager.petOffer, isNull);

      _run(manager, 55);
      expect(manager.petOffer, isNull);
      _run(manager, 20);
      expect(manager.petOffer, BoostKind.construction);
    });

    test('si se acaban las camas la oferta se retira sin castigo', () {
      final manager = _withPetOffer();

      _run(manager, 1, pets: false);
      expect(manager.petOffer, isNull);

      // Al volver a haber una cama, no hay 60 s de enfriamiento.
      _run(manager, 31);
      expect(manager.petOffer, BoostKind.construction);
    });

    test('no se ofrece mientras está activo, y enfría al terminar', () {
      final manager = _withPetOffer();
      manager.claim(BoostKind.construction);
      expect(manager.active(BoostKind.construction), isTrue);

      _run(manager, 170);
      expect(manager.petOffer, isNull);

      _run(manager, 15); // termina a los 180 s
      expect(manager.active(BoostKind.construction), isFalse);
      _run(manager, 50);
      expect(manager.petOffer, isNull, reason: 'enfría 60 s tras terminar');
      _run(manager, 30);
      expect(manager.petOffer, BoostKind.construction);
    });
  });

  group('reclamar', () {
    test('activa ×2 durante 3 minutos y no toca la oferta del Edificio', () {
      final manager = _withPetOffer();
      expect(manager.constructionMultiplier, 1.0);

      expect(manager.claim(BoostKind.construction), BigInt.zero);

      expect(manager.active(BoostKind.construction), isTrue);
      expect(
        manager.constructionMultiplier,
        BoostBalance.constructionMultiplier,
      );
      expect(manager.remaining(BoostKind.construction), BoostBalance.duration);
      expect(manager.petOffer, isNull);
      // Los multiplicadores del Edificio no cambian.
      expect(manager.goldMultiplier, 1);
      expect(manager.speedMultiplier, 1.0);

      _run(manager, 181);
      expect(manager.constructionMultiplier, 1.0);
    });

    test('sin oferta no se puede reclamar', () {
      final manager = BoostManager(random: math.Random(1));

      manager.claim(BoostKind.construction);

      expect(manager.active(BoostKind.construction), isFalse);
    });
  });

  group('guardado', () {
    BoostManager roundTrip(BoostManager manager) => BoostManager.fromJson(
      jsonDecode(jsonEncode(manager.toJson())),
      random: math.Random(1),
    );

    test('la oferta de Mascotas y su tiempo se conservan', () {
      final manager = _withPetOffer();
      _run(manager, 5);

      final restored = roundTrip(manager);

      expect(restored.petOffer, BoostKind.construction);
      _run(restored, 24);
      expect(restored.petOffer, BoostKind.construction);
      _run(restored, 2);
      expect(restored.petOffer, isNull);
    });

    test('el boost activo y su enfriamiento se conservan', () {
      final manager = _withPetOffer()..claim(BoostKind.construction);
      _run(manager, 60);

      final restored = roundTrip(manager);

      expect(restored.active(BoostKind.construction), isTrue);
      expect(restored.remaining(BoostKind.construction), closeTo(120, .01));
      expect(restored.constructionMultiplier, 2.0);
    });

    test('una oferta de Construcción en el Edificio guardado se ignora', () {
      final restored = BoostManager.fromJson({
        'offer': 'construction',
        'offerRemaining': 20,
      });

      expect(restored.offer, isNull);
    });

    test('una oferta de un boost del Edificio en Mascotas se ignora', () {
      final restored = BoostManager.fromJson({
        'petOffer': 'goldRush',
        'petOfferRemaining': 20,
      });

      expect(restored.petOffer, isNull);
    });
  });

  group('camas', () {
    HomeSimulation simulation(Progress progress) => HomeSimulation(progress);

    test('con el boost las camas avanzan el doble y la mascota no cambia', () {
      int bedAfter({required double multiplier}) {
        final progress = _progressWithHamsterAt(1);
        final home = simulation(progress)..constructionMultiplier = multiplier;
        final levelBefore = progress.homeConstruction(whiteHamsterId);
        for (var i = 0; i < 1000; i++) {
          home.advance(.1);
        }
        // Sin bolas especiales, el nivel de la mascota no se mueve.
        expect(progress.homeConstruction(whiteHamsterId), levelBefore);
        home.dispose();
        return progress.homeObjectConstruction(_bed(whiteHamster));
      }

      // Un píxel de margen por el redondeo de los decimales acumulados.
      expect(bedAfter(multiplier: 1), inInclusiveRange(49, 50));
      expect(bedAfter(multiplier: 2), inInclusiveRange(99, 100));
    });

    test('la cama no pasa de su total', () {
      final progress = _progressWithHamsterAt(1);
      progress.creditHomeObjectConstruction(
        _bed(whiteHamster),
        whiteHamster.basePixels - 5,
        whiteHamster.basePixels,
      );
      final home = simulation(progress)..constructionMultiplier = 2;
      addTearDown(home.dispose);

      for (var i = 0; i < 600; i++) {
        home.advance(.1);
      }

      expect(
        progress.homeObjectConstruction(_bed(whiteHamster)),
        whiteHamster.basePixels,
      );
    });

    test('hay construcción en marcha solo si una mascota la está haciendo', () {
      // Sin mascotas desbloqueadas no hay nada que construir.
      final empty = simulation(Progress());
      addTearDown(empty.dispose);
      expect(empty.hasConstructionUnderway, isFalse);

      final progress = _progressWithHamsterAt(1);
      final home = simulation(progress);
      addTearDown(home.dispose);
      expect(home.hasConstructionUnderway, isTrue);

      // En una obra comunitaria no está en casa.
      home.setWorkingCommunityPetIds({whiteHamsterId});
      expect(home.hasConstructionUnderway, isFalse);
      home.setWorkingCommunityPetIds(const {});
      expect(home.hasConstructionUnderway, isTrue);

      // Con todo lo suyo terminado ya no hay nada que acelerar.
      for (final object in homeUnlockableObjects) {
        if (object.petId != whiteHamsterId) continue;
        progress.creditHomeObjectConstruction(
          object.assetId,
          object.requiredPixels,
          object.requiredPixels,
        );
      }
      expect(home.hasConstructionUnderway, isFalse);
    });
  });

  group('en el juego', () {
    test('el boost guardado acelera las camas del juego', () {
      int bedWith({required bool boosted}) {
        final progress = _progressWithHamsterAt(1);
        if (boosted) {
          progress.boostState = {
            'active': {'construction': BoostBalance.duration},
          };
        }
        final game = FactoryGame(progress, onEconomyChanged: () {});
        for (var i = 0; i < 400; i++) {
          game.update(.1); // 40 s
        }
        return progress.homeObjectConstruction(_bed(whiteHamster));
      }

      expect(bedWith(boosted: false), inInclusiveRange(19, 20));
      expect(bedWith(boosted: true), inInclusiveRange(39, 40));
    });

    test('la oferta aparece sola, se reclama y se guarda', () {
      final progress = _progressWithHamsterAt(1);
      var changes = 0;
      final game = FactoryGame(progress, onEconomyChanged: () => changes++);

      for (var i = 0; i < 150 && game.boosts.petOffer == null; i++) {
        game.update(.1);
      }
      expect(game.boosts.petOffer, BoostKind.construction);
      expect(changes, greaterThan(0));

      game.claimBoost(BoostKind.construction);

      expect(game.boosts.active(BoostKind.construction), isTrue);
      expect(game.home.constructionMultiplier, 2.0);
      final saved = progress.boostState!['active'] as Map;
      expect(saved, contains('construction'));

      // Termina y el multiplicador vuelve a 1.
      for (var i = 0; i < 1900; i++) {
        game.update(.1);
      }
      expect(game.home.constructionMultiplier, 1.0);
    });

    test('rechazar la oferta se guarda', () {
      final progress = _progressWithHamsterAt(1);
      final game = FactoryGame(progress, onEconomyChanged: () {});
      for (var i = 0; i < 150 && game.boosts.petOffer == null; i++) {
        game.update(.1);
      }

      game.dismissPetBoost();

      expect(game.boosts.petOffer, isNull);
      expect(progress.boostState!['cooldowns'], contains('construction'));
    });
  });

  group('interfaz', () {
    Widget banner(
      BoostManager manager, {
      required BoostScope scope,
      ValueChanged<BoostKind>? onClaim,
      VoidCallback? onDismiss,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 360,
            height: 600,
            child: BoostBanner(
              manager: manager,
              spanish: true,
              scope: scope,
              maxSignDiameter: 150,
              offerAlignment: scope == BoostScope.pets
                  ? const Alignment(0, -.96)
                  : Alignment.center,
              onClaim: onClaim ?? (_) {},
              onDismiss: onDismiss ?? () {},
            ),
          ),
        ),
      ),
    );

    testWidgets(
      'la oferta se ve en Mascotas, no en el Edificio, y se reclama',
      (tester) async {
        final manager = _withPetOffer();
        BoostKind? claimed;

        await tester.pumpWidget(
          banner(manager, scope: BoostScope.pets, onClaim: (k) => claimed = k),
        );
        expect(find.text('Construcciones'), findsOneWidget);
        expect(find.text('Velocidad ×2'), findsOneWidget);

        await tester.tap(find.byWidgetPredicate(
          (w) => w is GameIcon && w.asset == GameIcon.play,
        ));
        expect(claimed, BoostKind.construction);

        await tester.pumpWidget(banner(manager, scope: BoostScope.factory));
        expect(find.text('Construcciones'), findsNothing);
      },
    );

    testWidgets('descartar llama a onDismiss', (tester) async {
      final manager = _withPetOffer();
      var dismissed = 0;

      await tester.pumpWidget(
        banner(manager, scope: BoostScope.pets, onDismiss: () => dismissed++),
      );
      await tester.tap(find.byWidgetPredicate(
          (w) => w is GameIcon && w.asset == GameIcon.close,
        ));

      expect(dismissed, 1);
    });

    void activate(BoostManager manager, BoostKind kind) => manager
      ..offer = kind
      ..claim(kind);

    testWidgets('sin oferta, los activos van en una línea centrada', (
      tester,
    ) async {
      final manager = _withPetOffer()..claim(BoostKind.construction);
      activate(manager, BoostKind.goldRush);
      activate(manager, BoostKind.superProduction);

      for (final scope in BoostScope.values) {
        await tester.pumpWidget(banner(manager, scope: scope));
        final area = tester.getRect(find.byType(BoostBanner));
        final rects = [
          for (final badge in find.byType(BoostActiveBadge).evaluate())
            tester.getRect(find.byWidget(badge.widget)),
        ];
        expect(rects, hasLength(3));
        // Misma altura (una sola línea) y el grupo centrado en el área.
        for (final rect in rects) {
          expect(rect.center.dy, closeTo(rects.first.center.dy, 1));
        }
        final left = rects.map((r) => r.left).reduce(math.min);
        final right = rects.map((r) => r.right).reduce(math.max);
        expect((left + right) / 2, closeTo(area.center.dx, 1));
      }
    });

    testWidgets('con oferta, el letrero queda al centro y los activos a los '
        'lados', (tester) async {
      final manager = _withPetOffer();
      activate(manager, BoostKind.goldRush);
      activate(manager, BoostKind.superProduction);
      activate(manager, BoostKind.rushHour);
      expect(manager.petOffer, BoostKind.construction);

      await tester.pumpWidget(banner(manager, scope: BoostScope.pets));
      final area = tester.getRect(find.byType(BoostBanner));
      final sign = tester.getRect(find.byType(BoostOfferSign));
      expect(sign.center.dx, closeTo(area.center.dx, 1));
      expect(sign.top, lessThan(area.top + 16));

      final badges = [
        for (final label in ['Ingresos', 'Velocidad', 'Llegadas'])
          tester.getRect(find.text(label)),
      ];
      final onLeft = badges.where((b) => b.center.dx < sign.left).length;
      final onRight = badges.where((b) => b.center.dx > sign.right).length;
      // Repartidos a los dos lados, sin amontonarse en uno.
      expect(onLeft + onRight, 3);
      expect(onLeft, 2);
      expect(onRight, 1);
      for (final badge in badges) {
        expect(badge.center.dy, closeTo(sign.center.dy, 40));
      }
    });

    testWidgets('en el Edificio la línea queda en el centro del área', (
      tester,
    ) async {
      final manager = _withPetOffer()..claim(BoostKind.construction);

      await tester.pumpWidget(banner(manager, scope: BoostScope.factory));
      final area = tester.getRect(find.byType(BoostBanner));
      final badge = tester.getRect(find.byType(BoostActiveBadge));
      expect(badge.center.dx, closeTo(area.center.dx, 1));
      expect(badge.center.dy, closeTo(area.center.dy, 1));
    });

    testWidgets('los boosts activos se ven en las dos pestañas', (
      tester,
    ) async {
      final manager = _withPetOffer()..claim(BoostKind.construction);
      manager
        ..offer = BoostKind.goldRush
        ..claim(BoostKind.goldRush);

      for (final scope in BoostScope.values) {
        await tester.pumpWidget(banner(manager, scope: scope));
        expect(find.text('Obras'), findsOneWidget, reason: '$scope');
        expect(find.text('Ingresos'), findsOneWidget, reason: '$scope');
      }
    });
  });
}
