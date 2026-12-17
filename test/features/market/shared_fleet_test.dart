import 'dart:math' as math;

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/away/domain/away_progress.dart';
import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/arena_simulation.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/market/domain/customer_market.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// La Frutería y la Granja, las dos abiertas desde el principio.
final _catalog = () {
  final [fruits, farm] = defaultFloorCatalog.floors;
  return FloorCatalog([
    fruits,
    FloorDefinition(
      id: farm.id,
      englishName: farm.englishName,
      spanishName: farm.spanishName,
      products: farm.products,
    ),
  ]);
}();

FloorDefinition get _fruits => _catalog.floors.first;
FloorDefinition get _farm => _catalog.floors.last;

Progress _reload(Progress progress, [Map<String, dynamic>? save]) =>
    Progress.fromJson(
      save ?? progress.toJson(),
      version: SaveStore.currentVersion,
      catalog: _catalog,
    );

/// Todo completo y abierto, sin vehículos comprados.
Progress _noFleet({int harvests = 0}) {
  final save = DevelopmentProfile.createLaboratoryProgress(
    catalog: _catalog,
  ).toJson();
  save['floorUpgrades'] = <String, dynamic>{};
  return Progress.fromJson(
      save,
      version: SaveStore.currentVersion,
      catalog: _catalog,
    )
    ..harvests = harvests
    ..coins = BigInt.from(10).pow(40);
}

void main() {
  group('una sola flota para el edificio', () {
    test('comprar en un piso vale en todos, al mismo precio', () {
      final progress = _noFleet()..missionClaims[_fruits.id] = 4;
      expect(progress.upgradeTruckArrival(_farm), isTrue);
      expect(progress.truckArrivalUnlocked(_fruits), isTrue);
      expect(
        progress.truckArrivalUpgradePrice(_fruits),
        progress.truckArrivalUpgradePrice(_farm),
      );
      expect(
        progress.truckArrivalSeconds(_fruits),
        progress.truckArrivalSeconds(_farm),
      );
    });

    test('los precios nuevos, iguales en los dos pisos', () {
      final progress = Progress(catalog: _catalog);
      for (final floor in [_fruits, _farm]) {
        final prices = {
          MarketOrderKind.truck: progress.truckArrivalUpgradePrice(floor),
          MarketOrderKind.ship: progress.shipArrivalUpgradePrice(floor),
          for (final kind in MarketOrderKind.values.skip(3))
            kind: progress.extraPrice(floor, kind),
        };
        // En décimas de moneda, como se guardan.
        expect(prices.values.map((price) => price ~/ BigInt.from(10)), [
          BigInt.from(2000),
          BigInt.from(1000000),
          BigInt.from(500000000),
          BigInt.from(10000000000),
          BigInt.from(5000000000000),
          BigInt.from(100000000000000),
          BigInt.from(1000000000000000),
        ]);
      }
      expect(formatCoins(progress.shipArrivalUpgradePrice(_farm)), '1m');
    });

    test('se guarda, y lo de una partida vieja pasa a todo el edificio', () {
      final progress = Progress(catalog: _catalog);
      final save = progress.toJson();
      save['floorUpgrades'] = {
        _fruits.id: {'truckArrival': 1},
        _farm.id: {
          'truckArrival': 4,
          'shipArrival': 2,
          'extraArrival': {'train': 3},
        },
      };
      final restored = _reload(progress, save);
      final again = _reload(restored);
      for (final game in [restored, again]) {
        expect(game.extraLevel(_fruits, MarketOrderKind.train), 3);
        expect(game.shipArrivalUnlocked(_fruits), isTrue);
        expect(
          game.truckArrivalSeconds(_fruits),
          progress.balance[BalanceField.truckInterval] -
              4 * progress.balance[BalanceField.truckIntervalReduction],
        );
      }
    });

    test('un balance guardado con los precios viejos pasa a los nuevos', () {
      final progress = Progress(catalog: _catalog);
      final save = progress.toJson();
      save['cargoPricingVersion'] = 5;
      save['balance'] = {
        'shipArrivalUpgradeBase': '100000',
        'trainUpgradePriceBase': 100000000,
        'cruiseUpgradePriceBase': '1000000000000',
        'rocketUpgradePriceBase': '10000000000000',
        'spaceshipUpgradePriceBase': '100000000000000',
        // Uno puesto a mano se respeta.
        'planeUpgradePriceBase': '77',
      };
      final balance = _reload(progress, save).balance;
      expect(balance[BalanceField.shipArrivalUpgradeBase], 1000000);
      expect(balance[BalanceField.trainUpgradePriceBase], 500000000);
      expect(balance[BalanceField.cruiseUpgradePriceBase], 5000000000000);
      expect(balance[BalanceField.rocketUpgradePriceBase], 100000000000000);
      expect(balance[BalanceField.spaceshipUpgradePriceBase], 1000000000000000);
      expect(balance[BalanceField.planeUpgradePriceBase], 77);
    });
  });

  group('los vehículos se abren por cosecha', () {
    const opens = {
      MarketOrderKind.ship: 1,
      MarketOrderKind.train: 3,
      MarketOrderKind.plane: 4,
      MarketOrderKind.cruise: 6,
      MarketOrderKind.rocket: 7,
      MarketOrderKind.spaceship: 8,
    };

    bool buy(Progress progress, MarketOrderKind kind) => switch (kind) {
      MarketOrderKind.truck => progress.upgradeTruckArrival(_fruits),
      MarketOrderKind.ship => progress.upgradeShipArrival(_fruits),
      _ => progress.upgradeExtra(_fruits, kind),
    };

    for (final entry in opens.entries) {
      test('${entry.key.name} en la cosecha ${entry.value}', () {
        // Con todos los anteriores ya comprados.
        Progress at(int harvests) {
          final progress = _noFleet(harvests: harvests)
            ..missionClaims[_fruits.id] = 2;
          for (var i = 1; i < entry.key.index; i++) {
            final kind = MarketOrderKind.values[i];
            if ((opens[kind] ?? 0) <= harvests) buy(progress, kind);
          }
          return progress;
        }

        final early = at(entry.value - 1);
        expect(early.harvestLocking(entry.key), entry.value);
        expect(buy(early, entry.key), isFalse);

        final ready = at(entry.value);
        expect(ready.harvestLocking(entry.key), isNull);
        expect(buy(ready, entry.key), isTrue);
      });
    }

    test('lo ya comprado no se vuelve a cerrar', () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      expect(progress.harvestLocking(MarketOrderKind.spaceship), isNull);
    });

    test('los autos piden la misión de la Frutería, también en la Granja', () {
      final progress = _noFleet();
      expect(progress.harvestLocking(MarketOrderKind.truck), isNull);
      expect(progress.missionLocking(_farm, MarketOrderKind.truck), 4);
      expect(progress.upgradeTruckArrival(_farm), isFalse);
      progress.missionClaims[_fruits.id] = 4;
      expect(progress.missionLocking(_farm, MarketOrderKind.truck), isNull);
      expect(progress.upgradeTruckArrival(_farm), isTrue);
    });

    test('las misiones que solo abrían vehículos ahora dan diamantes', () {
      for (final missions in [fruitShopMissions, farmMissions]) {
        for (final (index, mission) in missions.indexed) {
          expect(
            mission.ticket ||
                mission.gold > 0 ||
                mission.diamonds > 0 ||
                mission.building != null ||
                mission.unlocks != null,
            isTrue,
            reason: 'la ${index + 1} no da nada',
          );
        }
      }
      expect(
        [
          for (final (index, m) in fruitShopMissions.indexed)
            if (m.unlocks != null) (index + 1, m.unlocks),
        ],
        [(4, MarketOrderKind.truck)],
      );
      expect(farmMissions.where((m) => m.unlocks != null), isEmpty);
      expect(farmMissions[1].diamonds, 10);
    });
  });

  group('los compradores piden de todos los pisos abiertos', () {
    CustomerMarket market(Progress progress) => CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 0,
      random: math.Random(3),
    );

    /// Solo la Frutería tiene fruta guardada.
    Progress onlyFruitStock() {
      final progress = DevelopmentProfile.createLaboratoryProgress(
        catalog: _catalog,
      );
      for (final stand in progress.fruitStands) {
        final fruit = _fruits.products.contains(stand.art);
        stand.stock = fruit ? 100000000 : 0;
        stand.totalSold = 100000000;
      }
      return progress;
    }

    List<String> requested(
      CustomerMarket market,
      FloorDefinition floor,
      MarketOrderKind kind,
    ) {
      market.prepareFirstArrival(floor, kind);
      market.advance(.1);
      final order = market
          .ordersAt(floor)
          .singleWhere((order) => order.kind == kind);
      return [for (final line in order.pendingLines) line.stand.art.id];
    }

    test('en la Granja también piden fruta, y la venta sale del puesto', () {
      final progress = onlyFruitStock();
      final customers = market(progress);
      final arts = requested(customers, _farm, MarketOrderKind.retail);
      expect(
        arts.every((id) => _fruits.products.any((art) => art.id == id)),
        isTrue,
      );
    });

    test('un pedido nunca trae más productos que antes', () {
      final progress = DevelopmentProfile.createLaboratoryProgress(
        catalog: _catalog,
      );
      for (final stand in progress.fruitStands) {
        stand.stock = 100000000;
        stand.totalSold = 100000000;
      }
      for (var seed = 0; seed < 20; seed++) {
        final customers = CustomerMarket(
          progress,
          harvestsPerMinute: (_) => 0,
          random: math.Random(seed),
        );
        expect(
          requested(customers, _farm, MarketOrderKind.ship).length,
          lessThanOrEqualTo(_farm.products.length),
        );
        customers.clearQueues();
      }
    });

    test('el avión de nivel 1 pide el primer producto de cualquier piso', () {
      final save = DevelopmentProfile.createLaboratoryProgress(
        catalog: _catalog,
      ).toJson();
      (save['floorUpgrades'] as Map)[_fruits.id] = {
        'truckArrival': 1,
        'shipArrival': 1,
        'extraArrival': {'train': 1, 'plane': 1},
      };
      (save['floorUpgrades'] as Map).remove(_farm.id);
      final progress = _reload(Progress(catalog: _catalog), save);
      for (final stand in progress.fruitStands) {
        stand.stock = 100000000;
        stand.totalSold = 100000000;
      }
      final firsts = {_fruits.products.first.id, _farm.products.first.id};
      final seen = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final customers = CustomerMarket(
          progress,
          harvestsPerMinute: (_) => 0,
          random: math.Random(seed),
        );
        final arts = requested(customers, _farm, MarketOrderKind.plane);
        expect(firsts.containsAll(arts), isTrue);
        seen.addAll(arts);
        customers.clearQueues();
      }
      expect(seen, firsts);
    });

    test('el pedido de otro piso sigue en su fila al guardar y cargar', () {
      final progress = onlyFruitStock();
      final customers = market(progress);
      final arts = requested(customers, _farm, MarketOrderKind.ship);
      final restored = _reload(progress);
      expect([
        for (final order in restored.marketTimeline(_farm))
          if (order.kind == MarketOrderKind.ship) ...[
            order.artId,
            for (final line in order.remaining) line.artId,
          ],
      ], arts);
      expect(
        restored
            .marketTimeline(_fruits)
            .where((order) => order.kind == MarketOrderKind.ship),
        isEmpty,
      );
    });

    test('estando fuera, la fila de la Granja también vende fruta', () {
      int sold(Progress progress) => settleAwayProgress(
        away: const Duration(minutes: 10),
        progress: progress,
        arena: ArenaSimulation(progress),
        home: HomeSimulation(progress, random: math.Random(1))
          ..area = const Size(280, 120),
      ).fruitSold;

      final both = onlyFruitStock();
      final one = DevelopmentProfile.createLaboratoryProgress();
      for (final stand in one.fruitStands) {
        stand.stock = 100000000;
        stand.totalSold = 100000000;
      }
      expect(sold(both), greaterThan(sold(one) * 1.5));
    });
  });

  test('una nueva cosecha quita la flota', () {
    final progress = DevelopmentProfile.createLaboratoryProgress(
      catalog: _catalog,
    )..coins = BigInt.from(10).pow(30);
    progress.missionClaims[_farm.id] = missionsFor(_farm.id).length;
    expect(progress.startNewHarvest(_farm), isTrue);
    for (final kind in MarketOrderKind.values.skip(1)) {
      expect(
        progress.marketUnlocked(_fruits, kind),
        isFalse,
        reason: kind.name,
      );
    }
  });
}
