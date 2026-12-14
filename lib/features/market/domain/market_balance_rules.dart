import 'dart:math' as math;

import '../../settings/domain/game_balance.dart';
import '../../factory/domain/progress.dart';

/// Derived market values shared by the order engine and the settings tables.
///
/// Keeping these formulas here prevents the visual summary from drifting away
/// from the rules used to create orders.
class MarketBalanceRules {
  const MarketBalanceRules._();

  static const int advancedOrderLevels = 9;
  static const int maxMarketOrderQuantity = 9007199254740991;
  static const int defaultOpenVehicleOrders = 4;

  /// Returns the campaign prefix that a vehicle can request at [level].
  ///
  /// The formula intentionally depends on the number of catalog products, not
  /// on the current maximum vehicle level. If the progression is expanded to
  /// fifteen levels later, the same rule unlocks all fifteen fruits without a
  /// second implementation.
  static int unlockedFruitCount(int fruitCount, int level) {
    if (fruitCount <= 0) return 0;
    return math.min(fruitCount, math.max(1, level));
  }

  /// Maximum number of simultaneous orders that may contain one fruit.
  ///
  /// The first two levels deliberately mirror the intended onboarding:
  /// level one can be entirely blueberry, while level two leaves one slot for
  /// the next fruit. From level three onward, no fruit can occupy more than
  /// two open vehicle orders at once.
  static int maxSameFruitOrders(
    int level, {
    int simultaneousOrders = defaultOpenVehicleOrders,
  }) {
    final slots = math.max(1, simultaneousOrders);
    if (level <= 1) return slots;
    if (level == 2) return math.max(1, slots - 1);
    return math.min(2, slots);
  }

  static double advancedInterval(
    GameBalance balance,
    MarketOrderKind kind,
    int level,
  ) {
    final base = switch (kind) {
      MarketOrderKind.train => balance[BalanceField.advancedTrainInterval],
      MarketOrderKind.plane => balance[BalanceField.advancedPlaneInterval],
      MarketOrderKind.cruise => balance[BalanceField.advancedCruiseInterval],
      MarketOrderKind.rocket => balance[BalanceField.advancedRocketInterval],
      MarketOrderKind.spaceship =>
        balance[BalanceField.advancedSpaceshipInterval],
      _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
    };
    final reduction = switch (kind) {
      MarketOrderKind.train =>
        balance[BalanceField.advancedTrainIntervalReduction],
      MarketOrderKind.plane =>
        balance[BalanceField.advancedPlaneIntervalReduction],
      MarketOrderKind.cruise =>
        balance[BalanceField.advancedCruiseIntervalReduction],
      MarketOrderKind.rocket =>
        balance[BalanceField.advancedRocketIntervalReduction],
      MarketOrderKind.spaceship =>
        balance[BalanceField.advancedSpaceshipIntervalReduction],
      _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
    };
    final minimum = switch (kind) {
      MarketOrderKind.train =>
        balance[BalanceField.advancedTrainMinimumInterval],
      MarketOrderKind.plane =>
        balance[BalanceField.advancedPlaneMinimumInterval],
      MarketOrderKind.cruise =>
        balance[BalanceField.advancedCruiseMinimumInterval],
      MarketOrderKind.rocket =>
        balance[BalanceField.advancedRocketMinimumInterval],
      MarketOrderKind.spaceship =>
        balance[BalanceField.advancedSpaceshipMinimumInterval],
      _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
    };

    return math.max(minimum, base - reduction * (level - 1));
  }

  // Absolute per-fruit bands; normalize old saved settings without overlap.
  static int orderMinimum(GameBalance balance, MarketOrderKind kind) =>
      kind.index == 0
      ? 1
      : orderMaximum(balance, MarketOrderKind.values[kind.index - 1]) + 1;

  static int orderMaximum(GameBalance balance, MarketOrderKind kind) {
    final configured = switch (kind) {
      MarketOrderKind.retail => balance[BalanceField.customerRetailMax].round(),
      MarketOrderKind.truck =>
        balance[BalanceField.customerWholesaleMax].round(),
      MarketOrderKind.ship => balance[BalanceField.shipMaximumOrder].round(),
      MarketOrderKind.spaceship =>
        balance[BalanceField.advancedSpaceshipOrderMaximum].round(),
      _ =>
        (balance[BalanceField.advancedOrderMaximumBase] *
                math.pow(
                  balance[BalanceField.advancedOrderGrowth],
                  kind.index - 3,
                ))
            .round(),
    };
    return math
        .max(orderMinimum(balance, kind), configured)
        .clamp(1, maxMarketOrderQuantity - (7 - kind.index))
        .toInt();
  }

  static int advancedOrderCapacity(
    GameBalance balance,
    MarketOrderKind kind,
    int level,
  ) {
    final minimum = orderMinimum(balance, kind);
    final maximum = orderMaximum(balance, kind);
    final initial = kind == MarketOrderKind.spaceship
        ? (minimum * 1.1).round().clamp(minimum, maximum).toInt()
        : (minimum + (maximum - minimum) * .1).round();
    final t =
        (level.clamp(1, advancedOrderLevels) - 1) / (advancedOrderLevels - 1);
    if (kind == MarketOrderKind.spaceship) {
      return (initial * math.pow(maximum / initial, t))
          .round()
          .clamp(minimum, maximum)
          .toInt();
    }
    return (initial + (maximum - initial) * t).round();
  }

  static int intervalLevels({
    required double base,
    required double reduction,
    required double minimum,
  }) {
    if (reduction <= 0 || base <= minimum) return 1;
    return 1 + ((base - minimum) / reduction).ceil();
  }

  static int advancedLineMaximum(
    int candidates,
    int level, {
    int simultaneousOrders = defaultOpenVehicleOrders,
  }) {
    final unlocked = unlockedFruitCount(candidates, level);
    if (unlocked <= 0) return 0;

    final base = switch (unlocked) {
      1 => 1,
      _ when level <= 1 => math.min(2, unlocked),
      _ when unlocked <= 2 => unlocked,
      _ when level >= advancedOrderLevels => unlocked,
      _ =>
        2 +
            ((unlocked - 2) *
                    (math.min(level, advancedOrderLevels) - 1) /
                    (advancedOrderLevels - 1))
                .round(),
    };

    // A line count is also constrained by the global fruit quotas. This
    // keeps the four open orders from recreating the same hard fruit four
    // times while still allowing more variety at higher levels.
    final quotaLimit = math.max(
      1,
      (unlocked *
              maxSameFruitOrders(
                level,
                simultaneousOrders: simultaneousOrders,
              )) ~/
          math.max(1, simultaneousOrders),
    );

    return math.min(base, quotaLimit).clamp(1, unlocked).toInt();
  }
}
