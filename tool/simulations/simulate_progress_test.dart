// ignore_for_file: avoid_print
// Simulador de progresión: juega solo con las reglas reales del juego y dice
// cuándo pasa cada cosa, comparado con el calendario meta.
//
//   flutter test tool/simulations/simulate_progress_test.dart
//
// Para comparar cuadrículas y bonos (tarda unos minutos):
//
//   flutter test tool/simulations/simulate_progress_test.dart --dart-define=COMPARAR=true
//
// El jugador que imita está siempre jugando, sin potenciadores: compra la bola
// que más le conviene, abre cada vehículo en cuanto le alcanza, reclama las
// misiones al momento y abre sus boletos.
import 'dart:math' as math;

import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/market/domain/customer_market.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/shared/artwork/pixel_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// Calendario meta: lo que queremos. Se cambia aquí.
// ---------------------------------------------------------------------------

/// Horas jugando que debería durar cada vuelta, por número de cosechas hechas.
const metaHoras = {0: 2.5, 1: 3.0, 2: 3.0, 4: 3.0, 6: 3.5, 8: 4.0, 10: 4.5};

/// Cuándo queremos que aparezca cada comprador (cosechas hechas).
const metaVehiculos = {
  MarketOrderKind.retail: 0,
  MarketOrderKind.truck: 0,
  MarketOrderKind.ship: 1,
  MarketOrderKind.train: 2,
  MarketOrderKind.plane: 4,
  MarketOrderKind.cruise: 6,
  MarketOrderKind.rocket: 8,
  MarketOrderKind.spaceship: 10,
};

const nombres = {
  MarketOrderKind.retail: 'cliente',
  MarketOrderKind.truck: 'auto',
  MarketOrderKind.ship: 'camión',
  MarketOrderKind.train: 'tren',
  MarketOrderKind.plane: 'avión',
  MarketOrderKind.cruise: 'crucero',
  MarketOrderKind.rocket: 'cohete',
  MarketOrderKind.spaceship: 'nave',
};

/// Vueltas a simular y tope de horas por vuelta (para cortar si se atora).
const vueltas = 3;
const topeHoras = 30.0;

/// Lo que se compara: la cuadrícula de la Granja (lado del primer dibujo y
/// cuánto crece cada uno).
const escenarios = [
  (lado: 36, paso: 12),
  (lado: 12, paso: 12),
  (lado: 48, paso: 6),
  (lado: 12, paso: 6),
  (lado: 96, paso: 2),
  (lado: 12, paso: 2),
];

/// Una misión que tarde más que esto desde la anterior se marca.
const esperaLarga = 15.0; // minutos

// ---------------------------------------------------------------------------

/// Rebotes por segundo de una bola en la cama, según su velocidad.
double _bounceRate(Progress p, FruitStand s) =>
    (2 / math.pi) * p.speedAt(s) * (1 / 2.159 + 1 / 1.428);

double _pixelsPerSecond(Progress p, FruitStand s) =>
    s.ballCount *
    _bounceRate(p, s) *
    s.pigmentMultiplier *
    p.harvestMultiplier(p.catalog.floorOf(s.art));

/// El juego con la Granja en otra cuadrícula.
FloorCatalog _catalogo(int lado, int paso) {
  final [fruits, farm] = defaultFloorCatalog.floors;
  return FloorCatalog([
    fruits,
    FloorDefinition(
      id: farm.id,
      englishName: farm.englishName,
      spanishName: farm.spanishName,
      requiredHarvests: farm.requiredHarvests,
      products: [
        for (final (i, art) in farm.products.indexed)
          PixelArt.fromAsset(
            art.id,
            art.name(true),
            art.name(false),
            asset: art.asset!,
            size: lado + paso * i,
            color: art.mainPigment.argb,
          ),
      ],
    ),
  ]);
}

class _Vuelta {
  _Vuelta(this.p)
    // Semillas fijas: la misma partida da siempre el mismo resultado.
    : home = HomeSimulation(p, random: math.Random(7))
        ..area = const Size(390, 520),
      market = CustomerMarket(
        p,
        random: math.Random(7),
        harvestsPerMinute: (stand) => p.isArtworkComplete(stand.art)
            ? _pixelsPerSecond(p, stand) * 60 / stand.art.canvasCells
            : 0,
      );

  final Progress p;
  final HomeSimulation home;
  final CustomerMarket market;

  static const dt = 1.0;
  double t = 0;
  double _lastClaim = 0;
  double _salesPerSecond = 0;
  final _carry = <FruitStand, double>{};
  final _prices = <FruitStand, ({int balls, BigInt price})>{};
  final _seen = <MarketOrderKind>{};
  final log = <String>[];

  String get _minuto => 'min ${(t / 60).toStringAsFixed(0).padLeft(4)}';

  BigInt _price(FruitStand stand) {
    final cached = _prices[stand];
    if (cached != null && cached.balls == stand.coloredBalls.length) {
      return cached.price;
    }
    final price = p.price(Upgrade.ball, stand: stand);
    _prices[stand] = (balls: stand.coloredBalls.length, price: price);
    return price;
  }

  /// Devuelve si se pudo cosechar antes del tope.
  bool jugar([double tope = topeHoras]) {
    while (t < tope * 3600) {
      if (p.canStartNewHarvest(p.topFloor)) return true;
      _producir();
      final sold = market.advance(dt).gold.toDouble() / dt;
      _salesPerSecond = _salesPerSecond * .99 + sold * .01;
      _verCompradores();
      _reclamar();
      _anotarProductos();
      _mejorasDeMercado();
      _comprarBolas();
      while (p.availableTickets > 0) {
        if (home.openTicket() == null) break;
      }
      if (t % 10 == 0) home.advance(10, workSeconds: 10);
      t += dt;
    }
    return false;
  }

  var _completed = 0;

  void _anotarProductos() {
    if (p.completedArt == _completed) return;
    _completed = p.completedArt;
    final art = p.lastCompletion?.art;
    if (art == null) return;
    final floor = p.catalog.floorOf(art);
    final sold = p.fruitStands
        .where((stand) => p.catalog.floorOf(stand.art) == floor)
        .fold(0, (sum, stand) => sum + stand.totalSold);
    log.add(
      '$_minuto      ${floor.spanishName}: '
      '${floor.products.where(p.isArtworkComplete).length}/15 (vendidas $sold)',
    );
  }

  void _producir() {
    for (final stand in p.fruitStands.toList()) {
      final exact =
          stand.ballCount * _bounceRate(p, stand) * dt + (_carry[stand] ?? 0);
      final whole = exact.floor();
      _carry[stand] = exact - whole;
      p.creditAwayBounces(stand, whole);
    }
  }

  void _verCompradores() {
    for (final floor in p.catalog.floors.take(p.arenaLevel)) {
      for (final order in market.ordersAt(floor)) {
        if (_seen.add(order.kind)) {
          log.add('$_minuto  primer pedido: ${nombres[order.kind]}');
        }
      }
    }
  }

  void _reclamar() {
    for (final floor in p.catalog.floors.take(p.arenaLevel)) {
      while (true) {
        final mission = p.currentMission(floor);
        if (mission == null || !p.claimMission(floor)) break;
        final wait = (t - _lastClaim) / 60;
        _lastClaim = t;
        log.add(
          '$_minuto  ${floor.spanishName} misión '
          '${p.missionsClaimed(floor)}: ${_texto(mission)}'
          '${wait > esperaLarga ? '   <-- ${wait.toStringAsFixed(0)} min esperando' : ''}',
        );
      }
    }
  }

  String _texto(Mission m) => switch (m.goal) {
    MissionGoal.fruits => 'completar ${m.target}',
    MissionGoal.sold => 'vender ${m.target}',
    MissionGoal.balls => '${m.target} bolas',
    MissionGoal.fruitBalls => '${m.target} bolas en una fruta',
    MissionGoal.pets => '${m.target} mascotas',
  };

  void _mejorasDeMercado() {
    if (t % 5 != 0) return;
    for (final floor in p.catalog.floors.take(p.arenaLevel)) {
      // Abrir un vehículo: en cuanto alcanza. Mejorarlo: si sale barato.
      bool vale(bool unlocked, BigInt price) =>
          !unlocked || price * BigInt.from(4) <= p.coins;
      if (p.canUpgradeTruckArrival(floor) &&
          vale(
            p.truckArrivalUnlocked(floor),
            p.truckArrivalUpgradePrice(floor),
          )) {
        p.upgradeTruckArrival(floor);
      }
      if (p.canUpgradeShipArrival(floor) &&
          vale(
            p.shipArrivalUnlocked(floor),
            p.shipArrivalUpgradePrice(floor),
          )) {
        p.upgradeShipArrival(floor);
      }
      if (p.canUpgradeArrival(floor) &&
          vale(true, p.arrivalUpgradePrice(floor))) {
        p.upgradeArrival(floor);
      }
      for (final kind in MarketOrderKind.values.skip(3)) {
        if (p.canUpgradeExtra(floor, kind) &&
            vale(p.marketUnlocked(floor, kind), p.extraPrice(floor, kind))) {
          p.upgradeExtra(floor, kind);
        }
      }
    }
  }

  void _comprarBolas() {
    for (var i = 0; i < 5; i++) {
      final target = _mejorBola();
      if (target == null || p.coins < _price(target)) return;
      p.buy(Upgrade.ball, stand: target);
    }
  }

  FruitStand? _mejorBola() {
    var income = _salesPerSecond;
    for (final s in p.fruitStands) {
      income += s.ballCount * _bounceRate(p, s) * p.rewardAt(s).toDouble();
    }
    double payback(FruitStand s) =>
        _price(s).toDouble() / (_bounceRate(p, s) * p.rewardAt(s).toDouble());

    // Cuánto falta para terminar el dibujo actual: nada que tarde más en
    // pagarse vale la pena.
    var horizon = 900.0;
    final art = p.currentArt;
    if (art != null) {
      final current = p.currentStand;
      horizon =
          (art.canvasCells - p.paintedCells(art)) /
          _pixelsPerSecond(p, current);
      if (_price(current).toDouble() / income <
          horizon / (current.ballCount + 1)) {
        return current;
      }
    }
    FruitStand? best;
    for (final s in p.fruitStands) {
      final value = payback(s);
      if (value < horizon) {
        horizon = value;
        best = s;
      }
    }
    return best;
  }
}

void main() {
  test('simulador de progresión', () {
    final p = Progress();
    for (var vuelta = 0; vuelta < vueltas; vuelta++) {
      final run = _Vuelta(p);
      final done = run.jugar();
      final meta = metaHoras[vuelta];
      print(
        '\n=== Vuelta ${vuelta + 1} (cosechas hechas: ${p.harvests}) ===\n'
        '${done ? 'Termina' : 'SE ATORA'} a las '
        '${(run.t / 3600).toStringAsFixed(1)} h'
        '${meta == null ? '' : ' (meta $meta h)'}',
      );
      run.log.forEach(print);

      final early = [
        for (final kind in run._seen)
          if (metaVehiculos[kind]! > p.harvests) nombres[kind],
      ];
      final missing = [
        for (final kind in MarketOrderKind.values)
          if (metaVehiculos[kind]! <= p.harvests && !run._seen.contains(kind))
            nombres[kind],
      ];
      print(
        'Compradores: ${early.isEmpty ? 'ninguno antes de tiempo' : 'antes de tiempo: ${early.join(', ')}'}'
        '${missing.isEmpty ? '' : '; faltan: ${missing.join(', ')}'}',
      );
      final pets = [
        for (final pet in homePets)
          if (p.ownsPet(pet)) pet,
      ];
      print(
        'Mascotas: ${pets.length}. Boletos sin abrir: ${p.availableTickets}.',
      );
      final top = p.topFloor;
      final pending = p.currentMission(top);
      if (!done) {
        if (pending != null) {
          print(
            'Atorado en ${top.spanishName}: ${run._texto(pending)} '
            '(lleva ${p.missionValue(top, pending)})',
          );
        }
        break;
      }
      expect(p.startNewHarvest(top), isTrue);
    }
  }, timeout: const Timeout(Duration(minutes: 9)));

  test(
    'comparar escenarios',
    () {
      print('\nHoras por vuelta (metas 2.5 / 3.0 / 3.0):');
      for (final (:lado, :paso) in escenarios) {
        final p = Progress(catalog: _catalogo(lado, paso));
        final hours = <String>[];
        for (var vuelta = 0; vuelta < vueltas; vuelta++) {
          final run = _Vuelta(p);
          if (!run.jugar(12)) {
            hours.add('más de 12');
            break;
          }
          hours.add((run.t / 3600).toStringAsFixed(1));
          p.startNewHarvest(p.topFloor);
        }
        print('ESC Granja $lado a ${lado + paso * 14}: ${hours.join(' / ')}');
      }
    },
    skip: !const bool.fromEnvironment('COMPARAR'),
    timeout: const Timeout(Duration(minutes: 9)),
  );
}
