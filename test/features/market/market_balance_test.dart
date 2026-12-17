import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/market/domain/customer_market.dart';
import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:bounce_ball/features/market/domain/market_balance_rules.dart';
import 'package:bounce_ball/features/market/domain/market_patience.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';

void main() {
  test('fruit order quotas unlock one campaign fruit per level', () {
    expect(MarketBalanceRules.unlockedFruitCount(15, 1), 1);
    expect(MarketBalanceRules.unlockedFruitCount(15, 2), 2);
    expect(MarketBalanceRules.unlockedFruitCount(15, 15), 15);

    expect(MarketBalanceRules.maxSameFruitOrders(1), 4);
    expect(MarketBalanceRules.maxSameFruitOrders(2), 3);
    expect(MarketBalanceRules.maxSameFruitOrders(3), 2);
    expect(MarketBalanceRules.maxSameFruitOrders(15), 2);

    expect(MarketBalanceRules.advancedLineMaximum(15, 1), 1);
    expect(MarketBalanceRules.advancedLineMaximum(15, 2), 1);
    expect(MarketBalanceRules.advancedLineMaximum(15, 3), 1);
    expect(MarketBalanceRules.advancedLineMaximum(15, 4), 2);
    expect(MarketBalanceRules.advancedLineMaximum(15, 15), 7);
  });

  test(
    'market defaults make cargo upgrades cheaper and auto orders larger',
    () {
      final balance = const GameBalance.defaults();

      expect(balance[BalanceField.customerWholesaleMin], 50);
      expect(balance[BalanceField.customerWholesaleMax], 500);
      expect(balance[BalanceField.customerArrivalUpgradeBase], 1000);
      expect(balance[BalanceField.truckArrivalUpgradeBase], 2000);
      expect(balance[BalanceField.shipArrivalUpgradeBase], 1000000);
      expect(balance[BalanceField.advancedTrainInterval], 260);
      expect(balance[BalanceField.advancedTrainMinimumInterval], 20);
      expect(balance[BalanceField.advancedPlaneInterval], 305);
      expect(balance[BalanceField.advancedPlaneIntervalReduction], 35);
      expect(balance[BalanceField.advancedCruiseInterval], 350);
      expect(balance[BalanceField.advancedCruiseIntervalReduction], 40);
      expect(balance[BalanceField.advancedRocketInterval], 395);
      expect(balance[BalanceField.advancedRocketIntervalReduction], 45);
      expect(balance[BalanceField.advancedSpaceshipInterval], 440);
      expect(balance[BalanceField.advancedSpaceshipIntervalReduction], 50);
      expect(balance[BalanceField.advancedSpaceshipOrderMaximum], 1000000000);
      expect(balance[BalanceField.advancedPlaneMinimumInterval], 25);
      expect(balance[BalanceField.advancedCruiseMinimumInterval], 30);
      expect(balance[BalanceField.advancedRocketMinimumInterval], 35);
      expect(balance[BalanceField.advancedSpaceshipMinimumInterval], 40);
      expect(balance[BalanceField.advancedRocketIntervalReduction], 45);
      expect(balance[BalanceField.rocketUpgradePriceBase], 100000000000000);
      expect(balance[BalanceField.spaceshipUpgradePriceBase], 1000000000000000);
    },
  );

  test('first-floor vehicle prices keep the requested balance', () {
    final progress = Progress();
    final floor = progress.activeFloor;

    expect(formatCoins(progress.truckArrivalUpgradePrice(floor)), '2k');
    expect(formatCoins(progress.shipArrivalUpgradePrice(floor)), '1m');
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.train)),
      '500m',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.plane)),
      '10b',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.cruise)),
      '5t',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.rocket)),
      '100t',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.spaceship)),
      '1qa',
    );
    expect(formatCoins(progress.queueUpgradePrice(floor)), '100k');
  });

  test(
    'spaceship orders grow beyond the starting capacity without a stock cap',
    () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final stand = progress.fruitStands.first;
      stand.stock = 200000000;
      stand.totalSold = 200000000;
      final market = CustomerMarket(
        progress,
        harvestsPerMinute: (_) => 0,
        random: math.Random(1),
      );
      final floor = progress.activeFloor;

      market.prepareFirstArrival(floor, MarketOrderKind.spaceship);
      market.advance(.1);

      final order = market
          .ordersAt(floor)
          .singleWhere((order) => order.kind == MarketOrderKind.spaceship);
      expect(
        order.quantity,
        greaterThan(progress.balance[BalanceField.shipMaximumOrder]),
      );
      expect(order.quantity, lessThanOrEqualTo(200000000));
    },
  );

  test('advanced vehicles request only the unlocked fruit prefix', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    for (final stand in progress.fruitStands) {
      stand.stock = 100000000;
      stand.totalSold = 100000000;
    }

    final market = CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 0,
      random: math.Random(1),
    );
    final floor = progress.activeFloor;

    market.prepareFirstArrival(floor, MarketOrderKind.spaceship);
    market.advance(.1);

    final order = market
        .ordersAt(floor)
        .singleWhere((order) => order.kind == MarketOrderKind.spaceship);
    final requested = [
      for (final line in order.pendingLines) line.stand.art.id,
    ];

    // The laboratory profile uses level 5. The weighted selector may choose
    // any two fruits from the first five, but it must not escape that prefix.
    final eligiblePrefix = floor.products
        .take(MarketBalanceRules.unlockedFruitCount(floor.products.length, 5))
        .map((art) => art.id)
        .toSet();
    expect(requested, hasLength(MarketBalanceRules.advancedLineMaximum(15, 5)));
    expect(requested.every(eligiblePrefix.contains), isTrue);
  });

  test('four open plane orders distribute level-three fruits as 2-1-1', () {
    final saved = Map<String, dynamic>.from(
      DevelopmentProfile.createLaboratoryProgress().toJson(),
    );
    final rawUpgrades = saved['floorUpgrades'] as Map;
    saved['floorUpgrades'] = {
      for (final entry in rawUpgrades.entries)
        entry.key: {
          ...Map<String, dynamic>.from(entry.value as Map),
          'extraArrival': {
            ...Map<String, dynamic>.from(
              (entry.value as Map)['extraArrival'] as Map,
            ),
            'plane': 3,
          },
        },
    };
    final progress = Progress.fromJson(saved, version: 26);
    final balance = {
      ...progress.balance.toJson(),
      'advancedPlaneInterval': 95.0,
      'advancedPlaneMinimumInterval': 25.0,
      'advancedPlaneIntervalReduction': 35.0,
    };
    progress.applyBalance(GameBalance.fromJson(balance));
    for (final stand in progress.fruitStands) {
      stand.stock = 0;
      stand.totalSold = 0;
    }

    final market = CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 1000000,
      random: math.Random(4),
    );
    final floor = progress.activeFloor;

    market.prepareFirstArrival(floor, MarketOrderKind.plane);
    market.advance(.1);
    for (var i = 0; i < 3; i++) {
      market.advance(25.1);
    }

    final orders = market
        .ordersAt(floor)
        .where((order) => order.kind == MarketOrderKind.plane)
        .toList();
    expect(orders, hasLength(4));

    final counts = <String, int>{};
    for (final order in orders) {
      counts.update(
        order.stand.art.id,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }

    expect(counts, {
      floor.products[0].id: 2,
      floor.products[1].id: 1,
      floor.products[2].id: 1,
    });
  });

  test('advanced vehicles can request future production without stock', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    for (final stand in progress.fruitStands) {
      stand.stock = 0;
      stand.totalSold = 0;
    }

    final market = CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 1000000,
      random: math.Random(2),
    );
    final floor = progress.activeFloor;

    market.prepareFirstArrival(floor, MarketOrderKind.rocket);
    market.advance(.1);

    final order = market
        .ordersAt(floor)
        .singleWhere((order) => order.kind == MarketOrderKind.rocket);
    expect(order.stand, same(progress.fruitStands.first));
    expect(order.quantity, greaterThan(0));
  });

  test('maxed spaceship orders are capped at one billion fruits', () {
    final saved = Map<String, dynamic>.from(
      DevelopmentProfile.createLaboratoryProgress().toJson(),
    );
    final rawUpgrades = saved['floorUpgrades'] as Map;
    saved['floorUpgrades'] = {
      for (final entry in rawUpgrades.entries)
        entry.key: {
          ...Map<String, dynamic>.from(entry.value as Map),
          'extraArrival': {
            ...Map<String, dynamic>.from(
              (entry.value as Map)['extraArrival'] as Map,
            ),
            'spaceship': 9,
          },
        },
    };
    final progress = Progress.fromJson(saved, version: 26);
    for (final stand in progress.fruitStands) {
      stand.stock = 2000000000;
      stand.totalSold = 2000000000;
    }

    final market = CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 1000000000,
      random: math.Random(3),
    );
    final floor = progress.activeFloor;

    market.prepareFirstArrival(floor, MarketOrderKind.spaceship);
    market.advance(.1);

    final order = market
        .ordersAt(floor)
        .singleWhere((order) => order.kind == MarketOrderKind.spaceship);
    expect(
      order.pendingLines,
      hasLength(MarketBalanceRules.advancedLineMaximum(15, 9)),
    );
    expect(
      order.pendingLines.every(
        (line) => floor.products.take(9).contains(line.stand.art),
      ),
      isTrue,
    );
    expect(order.quantity, lessThanOrEqualTo(1000000000));
  });

  test('sale animation uses a short shared transition', () {
    expect(MarketPatience.particlesSeconds, .25);
    expect(MarketPatience.payoutSeconds, .35);
    expect(MarketPatience.saleSeconds, .6);
  });

  test('large market quantities survive save and restore', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    final stand = progress.fruitStands.first;
    const quantity = 200000000;

    progress.saveMarketTimeline(floor, [
      (
        artId: stand.art.id,
        quantity: quantity,
        kind: MarketOrderKind.spaceship,
        remaining: <QueuedCustomerOrder>[],
        priorityArtId: null,
        failedAttempts: 0,
        express: false,
        payout: BigInt.zero,
      ),
    ]);

    final restored = Progress.fromJson(progress.toJson(), version: 26);
    expect(restored.marketTimeline(floor).single.quantity, quantity);
  });

  test('advanced vehicle intervals use their own reduction per level', () {
    // Con las cosechas que abren la nave.
    final progress = Progress()
      ..coins = BigInt.from(10).pow(100)
      ..harvests = 8;
    final floor = progress.activeFloor;

    expect(progress.upgradeTruckArrival(floor), isTrue);
    expect(progress.upgradeShipArrival(floor), isTrue);

    final expected = <(MarketOrderKind, List<double>)>[
      (MarketOrderKind.train, [260, 230, 200, 170, 140, 110, 80, 50, 20]),
      (MarketOrderKind.plane, [305, 270, 235, 200, 165, 130, 95, 60, 25]),
      (MarketOrderKind.cruise, [350, 310, 270, 230, 190, 150, 110, 70, 30]),
      (MarketOrderKind.rocket, [395, 350, 305, 260, 215, 170, 125, 80, 35]),
      (MarketOrderKind.spaceship, [440, 390, 340, 290, 240, 190, 140, 90, 40]),
    ];

    for (final (kind, intervals) in expected) {
      for (final seconds in intervals) {
        expect(progress.upgradeExtra(floor, kind), isTrue);
        expect(progress.extraSeconds(floor, kind), seconds);
      }
    }
  });

  test(
    'checkout serves retail first and a later vehicle never skips an earlier one',
    () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final floor = progress.activeFloor;
      final stand = progress.fruitStands.last;
      stand.stock = 37;
      final empty = const <QueuedCustomerOrder>[];

      progress.saveMarketTimeline(floor, [
        (
          artId: stand.art.id,
          quantity: 5000000,
          kind: MarketOrderKind.spaceship,
          remaining: empty,
          priorityArtId: null,
          failedAttempts: 0,
          express: false,
          payout: BigInt.zero,
        ),
        (
          artId: stand.art.id,
          quantity: 30,
          kind: MarketOrderKind.ship,
          remaining: empty,
          priorityArtId: null,
          failedAttempts: 0,
          express: false,
          payout: BigInt.zero,
        ),
        (
          artId: stand.art.id,
          quantity: 7,
          kind: MarketOrderKind.retail,
          remaining: empty,
          priorityArtId: null,
          failedAttempts: 0,
          express: false,
          payout: BigInt.zero,
        ),
      ]);

      final market = CustomerMarket(
        progress,
        harvestsPerMinute: (_) => 0,
        random: math.Random(1),
      );
      market.advance(1.1);

      final orders = market.ordersAt(floor);
      expect(
        orders
            .singleWhere((order) => order.kind == MarketOrderKind.retail)
            .phase,
        CustomerPhase.selling,
      );
      expect(
        orders.singleWhere((order) => order.kind == MarketOrderKind.ship).phase,
        CustomerPhase.waiting,
      );
      expect(
        orders
            .singleWhere((order) => order.kind == MarketOrderKind.spaceship)
            .phase,
        CustomerPhase.waiting,
      );
      // Solo el minorista se atendió: la nave llegó después del cohete y no
      // puede quedarse con la fruta que este espera.
      expect(stand.stock, 30);
    },
  );

  group('entrega por orden de llegada', () {
    MarketTicket ticket(
      FruitStand stand,
      int quantity, {
      MarketOrderKind kind = MarketOrderKind.truck,
    }) => (
      artId: stand.art.id,
      quantity: quantity,
      kind: kind,
      remaining: const <QueuedCustomerOrder>[],
      priorityArtId: null,
      failedAttempts: 0,
      express: false,
      payout: BigInt.zero,
    );

    ({CustomerMarket market, Progress progress, FruitStand stand}) setUp({
      required List<MarketTicket> Function(FruitStand stand) orders,
      required int stock,
      FruitStand Function(Progress)? standOf,
    }) {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final stand = (standOf ?? (p) => p.fruitStands.last)(progress)
        ..stock = stock;
      progress.saveMarketTimeline(progress.activeFloor, orders(stand));
      return (
        market: CustomerMarket(
          progress,
          harvestsPerMinute: (_) => 0,
          random: math.Random(1),
        ),
        progress: progress,
        stand: stand,
      );
    }

    CustomerPhase phaseOf(
      CustomerMarket market,
      Progress progress,
      int index,
    ) => market.ordersAt(progress.activeFloor)[index].phase;

    test('un camión pequeño no se adelanta a uno grande que llegó antes', () {
      final game = setUp(
        orders: (stand) => [ticket(stand, 100), ticket(stand, 10)],
        stock: 10,
      );

      game.market.advance(1.1);

      // Hay fruta para el pequeño, pero el grande llegó primero y espera.
      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.waiting);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);
      expect(game.stand.stock, 10);
    });

    test('al reunirse la fruta se entrega primero al que llegó antes', () {
      final game = setUp(
        orders: (stand) => [ticket(stand, 100), ticket(stand, 10)],
        stock: 100,
      );

      game.market.advance(1.1);

      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.selling);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);
      expect(game.stand.stock, 0);
    });

    test('si alcanza para ambos, se atiende a los dos en orden', () {
      final game = setUp(
        orders: (stand) => [ticket(stand, 100), ticket(stand, 10)],
        stock: 110,
      );

      game.market.advance(1.1);

      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.selling);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.selling);
      expect(game.stand.stock, 0);
    });

    test('el pequeño que llegó primero sí se atiende antes', () {
      final game = setUp(
        orders: (stand) => [ticket(stand, 10), ticket(stand, 100)],
        stock: 10,
      );

      game.market.advance(1.1);

      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.selling);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);
    });

    test('el orden de llegada manda también entre tipos de vehículo', () {
      final game = setUp(
        orders: (stand) => [
          ticket(stand, 100, kind: MarketOrderKind.ship),
          ticket(stand, 10),
        ],
        stock: 10,
      );

      game.market.advance(1.1);

      // El camión es un tipo "menor", pero la nave llegó antes.
      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.waiting);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);
    });

    test('compradores de otra fruta no esperan', () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final big = progress.fruitStands.first..stock = 1;
      final small = progress.fruitStands.last..stock = 10;
      progress.saveMarketTimeline(progress.activeFloor, [
        ticket(big, 100),
        ticket(small, 10),
      ]);
      final market = CustomerMarket(
        progress,
        harvestsPerMinute: (_) => 0,
        random: math.Random(1),
      );

      market.advance(1.1);

      expect(phaseOf(market, progress, 0), CustomerPhase.waiting);
      expect(phaseOf(market, progress, 1), CustomerPhase.selling);
    });

    test('un minorista no queda detrás de un camión', () {
      final game = setUp(
        orders: (stand) => [
          ticket(stand, 100),
          ticket(stand, 5, kind: MarketOrderKind.retail),
        ],
        stock: 10,
      );

      game.market.advance(1.1);

      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.waiting);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.selling);
    });

    test('dos minoristas también se atienden por orden de llegada', () {
      final game = setUp(
        orders: (stand) => [
          ticket(stand, 8, kind: MarketOrderKind.retail),
          ticket(stand, 3, kind: MarketOrderKind.retail),
        ],
        stock: 5,
      );

      game.market.advance(1.1);

      expect(phaseOf(game.market, game.progress, 0), CustomerPhase.waiting);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);
    });

    test('cuando el primero se va sin fruta, se atiende al siguiente', () {
      final game = setUp(
        orders: (stand) => [ticket(stand, 100), ticket(stand, 10)],
        stock: 10,
      );

      game.market.advance(1.1);
      expect(phaseOf(game.market, game.progress, 1), CustomerPhase.waiting);

      // El camión grande se cansa de esperar y se va.
      game.market.ordersAt(game.progress.activeFloor).first.leave();

      game.market.advance(1.1);
      final small = game.market
          .ordersAt(game.progress.activeFloor)
          .singleWhere((order) => order.quantity == 10);
      expect(small.phase, CustomerPhase.selling);
    });
  });
}
