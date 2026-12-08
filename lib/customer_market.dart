import 'dart:math' as math;

import 'floor_catalog.dart';
import 'game_balance.dart';
import 'progress.dart';

enum CustomerPhase {
  entering(1.2),
  waiting(0),
  leaving(1.1);

  const CustomerPhase(this.seconds);
  final double seconds;
}

class CustomerOrder {
  CustomerOrder(
    this.stand,
    this.quantity, {
    this.kind = MarketOrderKind.retail,
    bool restored = false,
  }) : phase = restored ? CustomerPhase.waiting : CustomerPhase.entering,
       _remaining = restored ? 0 : CustomerPhase.entering.seconds;

  final FruitStand stand;
  final int quantity;
  final MarketOrderKind kind;
  bool get wholesale => kind != MarketOrderKind.retail;
  CustomerPhase phase;
  int _payout = 0;
  int get payout => _payout;
  double _remaining;
}

class CustomerMarket {
  CustomerMarket(
    this.progress, {
    required double Function(FruitStand) harvestsPerMinute,
    math.Random? random,
  }) : _harvestsPerMinute = harvestsPerMinute,
       _random = random ?? math.Random();

  final Progress progress;
  final double Function(FruitStand) _harvestsPerMinute;
  final math.Random _random;
  final _queues = <FloorDefinition, _Queue>{};

  List<CustomerOrder> ordersAt(FloorDefinition floor) =>
      List.unmodifiable(_queueAt(floor).orders);

  _Queue _queueAt(FloorDefinition floor) => _queues.putIfAbsent(floor, () {
    final stands = {
      for (final stand in progress.fruitStands) stand.art.id: stand,
    };
    return _Queue([
      for (final saved in progress.marketTimeline(floor))
        if (stands[saved.artId] case final stand?)
          CustomerOrder(
            stand,
            saved.quantity,
            kind: saved.kind,
            restored: true,
          ),
    ]);
  });

  ({bool changed, bool queueChanged, int gold}) advance(double seconds) {
    var changed = false;
    var queueChanged = false;
    var gold = 0;
    if (seconds <= 0) {
      return (changed: changed, queueChanged: queueChanged, gold: gold);
    }

    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      final queue = _queueAt(floor);
      final hadWholesale = progress.wholesaleUnlockedOn(floor);
      final hadShips = progress.shipUnlockedOn(floor);
      final unlocked = progress.unlockWholesaleByStock(floor);
      var dirty = unlocked;
      queue.elapsedSinceRetail += seconds;
      queue.untilCheckout -= seconds;

      for (final order in queue.orders) {
        if (order.phase != CustomerPhase.entering) continue;
        order._remaining -= seconds;
        if (order._remaining > 0) continue;
        order.phase = CustomerPhase.waiting;
        changed = true;
      }
      final before = queue.orders.length;
      queue.orders.removeWhere((order) {
        if (order.phase != CustomerPhase.leaving) return false;
        order._remaining -= seconds;
        return order._remaining <= 0;
      });
      if (queue.orders.length != before) changed = true;

      // Use arrival order. Earlier cargo orders reserve their fruit while waiting.
      if (queue.untilCheckout <= 0) {
        final reserved = <FruitStand, int>{};
        for (final order in queue.orders) {
          if (order.phase == CustomerPhase.leaving) continue;
          final held = reserved[order.stand] ?? 0;
          if (order.phase != CustomerPhase.waiting ||
              order.stand.stock - held < order.quantity) {
            if (order.wholesale) reserved[order.stand] = held + order.quantity;
            continue;
          }
          final payout = progress.sellFruit(order.stand, order.quantity);
          if (payout == 0) continue;
          gold += payout;
          order._payout = payout;
          order.phase = CustomerPhase.leaving;
          order._remaining = order.phase.seconds;
          queue.untilCheckout = .7;
          dirty = true;
          break;
        }
      }

      if (hadWholesale || unlocked) {
        final interval = progress.truckArrivalSeconds(floor);
        queue.elapsedSinceTruck += hadWholesale ? seconds : interval;
        if (queue.elapsedSinceTruck + 1e-9 >= interval) {
          queue.elapsedSinceTruck =
              math.max(0, queue.elapsedSinceTruck - interval) % interval;
          final truckCount = queue.orders
              .where((order) => order.kind == MarketOrderKind.truck)
              .length;
          if (truckCount < maxWholesaleTrucks) {
            final truck = _cargoOrder(
              floor,
              _committed(queue),
              MarketOrderKind.truck,
            );
            if (truck != null) {
              queue.orders.add(truck);
              dirty = true;
            }
          }
        }
      }
      if (hadShips || progress.shipUnlockedOn(floor)) {
        final interval = progress.shipArrivalSeconds(floor);
        queue.elapsedSinceShip += hadShips ? seconds : interval;
        if (queue.elapsedSinceShip + 1e-9 >= interval) {
          queue.elapsedSinceShip =
              math.max(0, queue.elapsedSinceShip - interval) % interval;
          if (queue.orders
                  .where((order) => order.kind == MarketOrderKind.ship)
                  .length <
              maxWholesaleShips) {
            final ship = _cargoOrder(
              floor,
              _committed(queue),
              MarketOrderKind.ship,
            );
            if (ship != null) {
              queue.orders.add(ship);
              dirty = true;
            }
          }
        }
      }
      final interval = progress.customerArrivalSeconds(floor);
      // Retain fractional time across frames to avoid drift over many arrivals.
      if (queue.elapsedSinceRetail + 1e-9 >= interval) {
        queue.elapsedSinceRetail =
            math.max(0, queue.elapsedSinceRetail - interval) % interval;
        final full =
            queue.orders.where((order) => !order.wholesale).length >=
            progress.queueCapacity(floor);
        final order = full ? null : _retailOrder(floor, _committed(queue));
        if (order != null) {
          queue.orders.add(order);
          dirty = true;
        }
      }

      if (dirty) {
        progress.saveMarketTimeline(floor, [
          for (final order in queue.orders)
            if (order.phase != CustomerPhase.leaving)
              (
                artId: order.stand.art.id,
                quantity: order.quantity,
                kind: order.kind,
              ),
        ]);
        changed = true;
        queueChanged = true;
      }
    }
    return (changed: changed, queueChanged: queueChanged, gold: gold);
  }

  Map<FruitStand, int> _committed(_Queue queue) {
    final committed = <FruitStand, int>{};
    for (final order in queue.orders) {
      if (order.phase == CustomerPhase.leaving) continue;
      committed.update(
        order.stand,
        (count) => count + order.quantity,
        ifAbsent: () => order.quantity,
      );
    }
    return committed;
  }

  CustomerOrder? _cargoOrder(
    FloorDefinition floor,
    Map<FruitStand, int> committed,
    MarketOrderKind kind,
  ) {
    final ship = kind == MarketOrderKind.ship;
    final minimum = ship
        ? 101
        : progress.balance[BalanceField.customerWholesaleMin].toInt();
    final maximum = ship
        ? 500
        : math.max(
            minimum,
            progress.balance[BalanceField.customerWholesaleMax].toInt(),
          );
    FruitStand? best;
    var surplus = minimum - 1;
    for (final stand in progress.fruitStands) {
      if (progress.catalog.floorOf(stand.art) != floor ||
          !(ship
              ? progress.shipUnlockedFor(stand)
              : progress.wholesaleUnlockedFor(stand))) {
        continue;
      }
      // Accept orders that existing stock and a short harvest window can cover.
      final predicted = (_harvestsPerMinute(stand) * (ship ? 4 : 2)).floor();
      final available = stand.stock + predicted - (committed[stand] ?? 0);
      final quantity = math.min(available, math.max(minimum, predicted));
      if (quantity <= surplus) continue;
      best = stand;
      surplus = quantity;
    }
    if (best == null) return null;
    final limit = math.min(maximum, surplus);
    final lower = math.max(minimum, (limit + 1) ~/ 2);
    return CustomerOrder(
      best,
      lower + _random.nextInt(limit - lower + 1),
      kind: kind,
    );
  }

  CustomerOrder? _retailOrder(
    FloorDefinition floor,
    Map<FruitStand, int> committed,
  ) {
    // Queue capacity is independent of the number of unlocked fruit types.
    final candidates = [
      for (final stand in progress.fruitStands)
        if (progress.catalog.floorOf(stand.art) == floor) stand,
    ];
    if (candidates.isEmpty) return null;

    final harvested = candidates
        .where((stand) => progress.isArtworkComplete(stand.art))
        .toList();
    final ripe = harvested
        .where((stand) => stand.stock > (committed[stand] ?? 0))
        .toList();
    final choices = ripe.isNotEmpty
        ? ripe
        : harvested.isNotEmpty
        ? harvested
        : candidates;
    int weight(FruitStand stand) =>
        math.max(1, stand.stock - (committed[stand] ?? 0));
    var ticket =
        _random.nextDouble() *
        choices.fold(0.0, (sum, stand) => sum + weight(stand));
    final stand = choices.firstWhere((stand) {
      ticket -= weight(stand);
      return ticket < 0;
    });
    final available = math.max(0, stand.stock - (committed[stand] ?? 0));
    final expected = (_harvestsPerMinute(stand) * .5).floor();
    final maximum = math
        .min(available + expected, expected + 1)
        .clamp(1, progress.balance[BalanceField.customerRetailMax].toInt());
    final minimum = (maximum + 1) ~/ 2;
    return CustomerOrder(
      stand,
      minimum + _random.nextInt(maximum - minimum + 1),
    );
  }
}

class _Queue {
  _Queue(this.orders);

  final List<CustomerOrder> orders;
  double elapsedSinceRetail = 0;
  double elapsedSinceTruck = 0;
  double elapsedSinceShip = 0;
  double untilCheckout = 0;
}
