import 'dart:convert';
import 'dart:math' as math;

import 'package:bounce_ball/features/boosts/domain/boost_balance.dart';
import 'package:bounce_ball/features/boosts/domain/boost_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// Avanza el manager en pasos de un segundo con ingreso constante.
void _run(
  BoostManager manager,
  int seconds, {
  int gold = 100,
  bool rush = false,
}) {
  for (var i = 0; i < seconds; i++) {
    manager.advance(
      1,
      normalGold: BigInt.from(gold),
      unlocked: true,
      rushEligible: rush,
    );
  }
}

/// Avanza hasta que el manager ofrece [kind], rechazando las demás ofertas.
BoostManager _offering(BoostKind kind) {
  final manager = BoostManager(random: math.Random(3));
  for (var second = 0; second < 1200; second++) {
    _run(manager, 1, rush: kind == BoostKind.rushHour);
    if (manager.offer == kind) return manager;
    if (manager.offer != null) manager.dismiss();
  }
  fail('el manager nunca ofreció $kind');
}

BoostManager _roundTrip(BoostManager manager) => BoostManager.fromJson(
  jsonDecode(jsonEncode(manager.toJson())),
  random: math.Random(1),
);

void main() {
  test('un boost activo conserva su tiempo restante al guardar y cargar', () {
    final manager = _offering(BoostKind.goldRush);
    manager.claim(BoostKind.goldRush);
    _run(manager, 50);
    final remaining = manager.remaining(BoostKind.goldRush);
    expect(remaining, closeTo(BoostBalance.duration - 50, .01));

    final restored = _roundTrip(manager);

    expect(restored.active(BoostKind.goldRush), isTrue);
    expect(restored.remaining(BoostKind.goldRush), closeTo(remaining, .01));
    expect(restored.goldMultiplier, BoostBalance.goldMultiplier);
    expect(restored.speedMultiplier, 1.0);
  });

  test('cada boost mantiene su efecto al restaurarse', () {
    final speed = _offering(BoostKind.superProduction)
      ..claim(BoostKind.superProduction);
    expect(_roundTrip(speed).speedMultiplier, BoostBalance.speedMultiplier);

    final rush = _offering(BoostKind.rushHour)..claim(BoostKind.rushHour);
    expect(_roundTrip(rush).rushActive, isTrue);
  });

  test('al restaurar, el boost sigue contando y caduca a su hora', () {
    final manager = _offering(BoostKind.superProduction)
      ..claim(BoostKind.superProduction);
    _run(manager, 100);
    final restored = _roundTrip(manager);

    _run(restored, 79);
    expect(restored.active(BoostKind.superProduction), isTrue);
    _run(restored, 2);
    expect(restored.active(BoostKind.superProduction), isFalse);
    expect(restored.speedMultiplier, 1.0);
  });

  test('el tiempo con la app cerrada no consume el boost', () {
    final manager = _offering(BoostKind.goldRush)..claim(BoostKind.goldRush);
    final before = manager.remaining(BoostKind.goldRush);

    // Guardar, y restaurar mucho después: no hay reloj de pared involucrado.
    final saved = jsonEncode(manager.toJson());
    final restored = BoostManager.fromJson(jsonDecode(saved));

    expect(restored.remaining(BoostKind.goldRush), closeTo(before, .01));
  });

  test('el enfriamiento posterior al boost se conserva', () {
    final manager = _offering(BoostKind.goldRush)..claim(BoostKind.goldRush);
    _run(manager, BoostBalance.duration.toInt() + 10);
    expect(manager.active(BoostKind.goldRush), isFalse);

    final restored = _roundTrip(manager);
    // Le quedan ~50 s de los 60 de enfriamiento, y se conservan tal cual.
    final cooldowns = restored.toJson()['cooldowns'] as Map;
    expect(cooldowns['goldRush'], closeTo(50, 1.5));
    // Mientras enfría no puede volver a ofrecerse; después sí es elegible.
    var offeredWhileCooling = false;
    for (var i = 0; i < 40; i++) {
      _run(restored, 1);
      if (restored.offer == BoostKind.goldRush) offeredWhileCooling = true;
    }
    expect(offeredWhileCooling, isFalse);
  });

  test('la oferta pendiente y su tiempo se conservan', () {
    final manager = _offering(BoostKind.superProduction);
    _run(manager, 5);
    final offerLeft = BoostBalance.offerDuration - 5;

    final restored = _roundTrip(manager);
    expect(restored.offer, BoostKind.superProduction);

    // Caduca con el tiempo que le quedaba, no con uno nuevo.
    _run(restored, offerLeft.toInt() - 1);
    expect(restored.offer, BoostKind.superProduction);
    _run(restored, 2);
    expect(restored.offer, isNull);
  });

  test('la lluvia de oro recuerda lo ganado en la ventana de ingresos', () {
    final manager = BoostManager(random: math.Random(1));
    _run(manager, 200, gold: 70);
    final reward = manager.rainReward;
    expect(reward, greaterThan(BigInt.zero));

    final restored = _roundTrip(manager);

    expect(restored.rainReward, reward);
    // Y sigue deslizando la ventana como si no hubiera pasado nada.
    _run(manager, 30, gold: 70);
    _run(restored, 30, gold: 70);
    expect(restored.rainReward, manager.rainReward);
  });

  test('guardar no crece sin límite ni usa tipos que JSON no soporte', () {
    final manager = BoostManager(random: math.Random(1));
    _run(manager, 2000);

    final json = manager.toJson();
    final samples = json['samples'] as List;
    expect(samples.length, lessThanOrEqualTo(BoostBalance.incomeWindow));
    expect(jsonDecode(jsonEncode(json)), isA<Map<String, dynamic>>());
    expect(json['time'], BoostBalance.incomeWindow);
  });

  test('un guardado vacío o corrupto no rompe: arranca limpio', () {
    for (final bad in <Object?>[
      null,
      'texto',
      42,
      [],
      <String, Object?>{},
      {'active': 'x', 'cooldowns': 5, 'samples': 'y', 'offer': 3},
      {
        'time': double.nan,
        'active': {'inexistente': 10, 'goldRush': -5, 'goldRain': 20},
        'cooldowns': {'goldRush': double.infinity},
        'nextOfferIn': 'pronto',
        'offer': 'superProduction',
        'offerRemaining': 'mucho',
        'samples': [
          1,
          {'ago': -1, 'gold': '5'},
          {'ago': 10, 'gold': 'abc'},
          {'ago': 9999, 'gold': '5'},
          {'ago': 10, 'gold': '-5'},
        ],
      },
    ]) {
      final manager = BoostManager.fromJson(bad, random: math.Random(1));
      for (final kind in BoostKind.values) {
        expect(manager.active(kind), isFalse, reason: '$bad → $kind');
      }
      expect(manager.offer, isNull, reason: '$bad');
      expect(manager.rainReward, BigInt.zero, reason: '$bad');
      expect(manager.goldMultiplier, 1);
      expect(manager.speedMultiplier, 1.0);
    }
  });

  test('un guardado manipulado no puede dar más tiempo que la duración', () {
    final restored = BoostManager.fromJson({
      'active': {'goldRush': 999999},
      'cooldowns': {'superProduction': 999999},
    });

    expect(
      restored.remaining(BoostKind.goldRush),
      lessThanOrEqualTo(BoostBalance.duration),
    );
  });

  test('la oferta de un boost ya activo no se restaura', () {
    final restored = BoostManager.fromJson({
      'active': {'goldRush': 60},
      'offer': 'goldRush',
      'offerRemaining': 20,
    });

    expect(restored.active(BoostKind.goldRush), isTrue);
    expect(restored.offer, isNull);
  });
}
