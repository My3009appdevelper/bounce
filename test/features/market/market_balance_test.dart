import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/market/domain/customer_market.dart';
import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:bounce_ball/features/market/domain/market_balance_rules.dart';
import 'package:bounce_ball/features/market/domain/market_patience.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';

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
      expect(balance[BalanceField.shipArrivalUpgradeBase], 100000);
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
      expect(balance[BalanceField.rocketUpgradePriceBase], 10000000000000);
      expect(balance[BalanceField.spaceshipUpgradePriceBase], 100000000000000);
    },
  );

  test('first-floor vehicle prices keep the requested balance', () {
    final progress = Progress();
    final floor = progress.activeFloor;

    expect(formatCoins(progress.truckArrivalUpgradePrice(floor)), '2k');
    expect(formatCoins(progress.shipArrivalUpgradePrice(floor)), '100k');
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.train)),
      '100m',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.plane)),
      '10b',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.cruise)),
      '1t',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.rocket)),
      '10t',
    );
    expect(
      formatCoins(progress.extraPrice(floor, MarketOrderKind.spaceship)),
      '100t',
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
        payout: BigInt.zero,
      ),
    ]);

    final restored = Progress.fromJson(progress.toJson(), version: 26);
    expect(restored.marketTimeline(floor).single.quantity, quantity);
  });

  test('advanced vehicle intervals use their own reduction per level', () {
    final progress = Progress()..coins = BigInt.from(10).pow(100);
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
    'checkout serves open orders by customer, cargo, then advanced priority',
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
          payout: BigInt.zero,
        ),
        (
          artId: stand.art.id,
          quantity: 30,
          kind: MarketOrderKind.ship,
          remaining: empty,
          priorityArtId: null,
          failedAttempts: 0,
          payout: BigInt.zero,
        ),
        (
          artId: stand.art.id,
          quantity: 7,
          kind: MarketOrderKind.retail,
          remaining: empty,
          priorityArtId: null,
          failedAttempts: 0,
          payout: BigInt.zero,
        ),
      ]);

      final market = CustomerMarket(progress, harvestsPerMinute: (_) => 0);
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
        CustomerPhase.selling,
      );
      expect(
        orders
            .singleWhere((order) => order.kind == MarketOrderKind.spaceship)
            .phase,
        CustomerPhase.waiting,
      );
      expect(stand.stock, 0);
    },
  );
}
