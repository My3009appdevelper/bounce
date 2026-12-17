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
  final [fruits, farm, ...] = defaultFloorCatalog.floors;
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

  group('cada piso vende lo suyo', () {
    CustomerMarket market(Progress progress, [int seed = 3]) => CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 0,
      random: math.Random(seed),
    );

    /// Todo completo; con fruta guardada solo en los pisos que se digan.
    Progress stocked(
      Iterable<FloorDefinition> floors, {
      FloorCatalog? catalog,
    }) {
      final progress = DevelopmentProfile.createLaboratoryProgress(
        catalog: catalog ?? _catalog,
      );
      for (final stand in progress.fruitStands) {
        final has = floors.any((floor) => floor.products.contains(stand.art));
        stand.stock = has ? 100000000 : 0;
        stand.totalSold = 100000000;
      }
      return progress;
    }

    Iterable<String> arts(CustomerMarket market, FloorDefinition floor) => [
      for (final order in market.ordersAt(floor))
        for (final line in order.pendingLines) line.stand.art.id,
    ];

    test('en la Granja no piden fruta, aunque no tenga nada', () {
      final customers = market(stocked([_fruits]));
      customers
        ..prepareFirstArrival(_farm, MarketOrderKind.retail)
        ..prepareFirstArrival(_fruits, MarketOrderKind.retail)
        ..advance(.1);
      expect(customers.ordersAt(_farm), isEmpty);
      expect(customers.ordersAt(_fruits), isNotEmpty);
    });

    test('el avión de nivel 1 pide el primer producto de su piso', () {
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
      for (var seed = 0; seed < 20; seed++) {
        final customers = market(progress, seed)
          ..prepareFirstArrival(_farm, MarketOrderKind.plane)
          ..advance(.1);
        final plane = customers
            .ordersAt(_farm)
            .singleWhere((order) => order.kind == MarketOrderKind.plane);
        expect(
          [for (final line in plane.pendingLines) line.stand.art.id],
          [_farm.products.first.id],
        );
        customers.clearQueues();
      }
    });

    test('lo que quedó pidiendo otro piso se retira de la fila', () {
      final progress = stocked([_fruits, _farm]);
      MarketTicket ticket(String artId) => (
        artId: artId,
        quantity: 10,
        kind: MarketOrderKind.retail,
        remaining: const <QueuedCustomerOrder>[],
        priorityArtId: null,
        failedAttempts: 0,
        express: false,
        payout: BigInt.zero,
      );
      progress.saveMarketTimeline(_farm, [
        ticket(_fruits.products.first.id),
        ticket(_farm.products.first.id),
      ]);
      expect(arts(market(progress), _farm), [_farm.products.first.id]);
    });

    test('en la fila caben 10, de cualquier vehículo', () {
      final progress = stocked([_fruits, _farm]);
      final customers = market(progress);
      for (var round = 0; round < 6; round++) {
        for (final kind in MarketOrderKind.values) {
          customers.prepareFirstArrival(_fruits, kind);
        }
        customers.advance(.1);
        expect(
          customers.ordersAt(_fruits).length,
          lessThanOrEqualTo(CustomerMarket.lineCapacity),
        );
      }
      expect(CustomerMarket.lineCapacity, 10);
      expect(customers.ordersAt(_fruits), hasLength(10));
    });

    test('estando fuera, cada fila vende solo lo de su piso', () {
      // Cuánta fruta de la Frutería se vende.
      int sold(Progress progress) {
        int total() => progress.fruitStands
            .where((stand) => _fruits.products.contains(stand.art))
            .fold(0, (sum, stand) => sum + stand.totalSold);
        final before = total();
        settleAwayProgress(
          away: const Duration(minutes: 10),
          progress: progress,
          arena: ArenaSimulation(progress),
          home: HomeSimulation(progress, random: math.Random(1))
            ..area = const Size(280, 120),
        );
        return total() - before;
      }

      // Que la Granja esté abierta no cambia lo que se vende de fruta.
      final alone = stocked([_fruits], catalog: FloorCatalog([_fruits]));
      expect(sold(stocked([_fruits])), sold(alone));
    });
  });

  group('la llegada de clientes se compra una vez', () {
    test('vale en todos los pisos, al mismo precio', () {
      final progress = _noFleet();
      final before = progress.customerArrivalSeconds(_fruits);
      expect(progress.upgradeArrival(_farm), isTrue);
      expect(progress.customerArrivalSeconds(_fruits), lessThan(before));
      expect(
        progress.customerArrivalSeconds(_fruits),
        progress.customerArrivalSeconds(_farm),
      );
      expect(
        progress.arrivalUpgradePrice(_fruits),
        progress.arrivalUpgradePrice(_farm),
      );
    });

    test('de una partida vieja se queda con el nivel más alto', () {
      final save = Progress(catalog: _catalog).toJson();
      save['floorUpgrades'] = {
        _fruits.id: {'arrival': 1},
        _farm.id: {'arrival': 4},
      };
      final restored = _reload(Progress(catalog: _catalog), save);
      final balance = restored.balance;
      for (final game in [restored, _reload(restored)]) {
        expect(
          game.customerArrivalSeconds(_fruits),
          balance[BalanceField.customerInterval] -
              4 * balance[BalanceField.customerIntervalReduction],
        );
      }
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
