import 'dart:math' as math;

import 'package:bounce_ball/features/market/domain/market_patience.dart';

import '../../factory/catalog/floor_catalog.dart';
import '../../boosts/domain/boost_balance.dart';
import '../../../core/formatting/economy_amount.dart';
import '../../settings/domain/game_balance.dart';
import 'market_balance_rules.dart';
import '../../factory/domain/progress.dart';

enum CustomerPhase {
  entering(1.2),
  waiting(0),
  selling(MarketPatience.saleSeconds),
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
    Iterable<({FruitStand stand, int quantity})> remaining = const [],
    String? priorityArtId,
    int failedAttempts = 0,
    Object payout = 0,
    this.express = false,
  }) : _remainingLines = remaining.toList(),
       _payout = requireGameAmount(payout),
       phase = restored ? CustomerPhase.waiting : CustomerPhase.entering,
       _remaining = restored ? 0 : CustomerPhase.entering.seconds;

  FruitStand stand;
  int quantity;

  final MarketOrderKind kind;
  final int customerSprite = 1 + math.Random().nextInt(2);
  final bool express;
  bool _expressClaimed = false;
  bool get canExpress =>
      express &&
      !_expressClaimed &&
      phase == CustomerPhase.waiting &&
      pendingCount > 0;

  final List<({FruitStand stand, int quantity})> _remainingLines;

  // Compatibilidad con partidas anteriores.
  // Ya no utilizamos prioridades ni reintentos.
  String? get _priorityArtId => null;
  int get _failedAttempts => 0;

  // Tiempo esperando el producto actual.
  double _waitingSeconds = 0;

  CustomerPhase phase;

  // Ganancias acumuladas de todo el comprador.
  BigInt _payout;

  // Ganancia de la última venta individual.
  BigInt _lastPayout = BigInt.zero;

  FruitStand? _lastSoldStand;
  int _lastSoldQuantity = 0;

  FruitStand? get lastSoldStand => _lastSoldStand;

  int get lastSoldQuantity => _lastSoldQuantity;

  bool get canCheckout =>
      phase == CustomerPhase.waiting &&
      _waitingSeconds >= MarketPatience.minimumDisplaySeconds;

  double get saleElapsed => (MarketPatience.saleSeconds - _remaining)
      .clamp(0.0, MarketPatience.saleSeconds)
      .toDouble();

  // Tiempo restante de la fase actual.
  double _remaining;

  // Indica si quedan productos después de la venta.
  bool _hasNextProduct = false;

  BigInt get payout => _payout;

  BigInt get lastPayout => _lastPayout;

  bool get wholesale => kind != MarketOrderKind.retail;

  double get patienceSeconds => MarketPatience.secondsFor(kind);

  double get patienceProgress =>
      (1.0 - _waitingSeconds / patienceSeconds).clamp(0.0, 1.0).toDouble();

  bool get patienceExpired => _waitingSeconds >= patienceSeconds;

  int get pendingCount {
    if (phase == CustomerPhase.leaving) {
      return 0;
    }

    if (phase == CustomerPhase.selling && !_hasNextProduct) {
      return 0;
    }

    return 1 + _remainingLines.length;
  }

  Iterable<({FruitStand stand, int quantity})> get pendingLines sync* {
    if (phase == CustomerPhase.leaving) return;

    if (phase == CustomerPhase.selling && !_hasNextProduct) {
      return;
    }

    yield (stand: stand, quantity: quantity);
    yield* _remainingLines;
  }

  void _activateProduct(({FruitStand stand, int quantity}) line) {
    stand = line.stand;
    quantity = line.quantity;
    _waitingSeconds = 0;
  }

  // Avanzar al siguiente producto pendiente.
  bool nextProduct() {
    _waitingSeconds = 0;

    if (_remainingLines.isEmpty) {
      return false;
    }

    _activateProduct(_remainingLines.removeAt(0));

    return true;
  }

  // Descartar definitivamente el producto actual.
  bool skipProduct() {
    return nextProduct();
  }

  // Registrar una venta individual e iniciar transición.
  void registerSale(BigInt amount) {
    // Conservar los datos de la fruta vendida
    // antes de avanzar al siguiente producto.
    _lastSoldStand = stand;
    _lastSoldQuantity = quantity;

    _payout += amount;
    _lastPayout = amount;

    _hasNextProduct = nextProduct();

    phase = CustomerPhase.selling;
    _remaining = phase.seconds;
  }

  // Finalizar la transición de venta.
  void finishSale() {
    if (_hasNextProduct) {
      phase = CustomerPhase.waiting;
      _waitingSeconds = 0;
      _remaining = 0;
    } else {
      leave();
    }
  }

  void leave() {
    phase = CustomerPhase.leaving;
    _remaining = phase.seconds;
    _waitingSeconds = 0;
  }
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
  bool rushActive = false;

  /// Los clientes que esperaban ya se fueron: se vacía la fila de cada piso.
  void clearQueues() {
    _queues.clear();
    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      progress.saveMarketTimeline(floor, const []);
    }
  }

  bool rushEligible(FloorDefinition floor) {
    final queue = _queueAt(floor);
    final committed = <FruitStand, int>{};
    for (final order in queue.orders) {
      for (final line in order.pendingLines) {
        committed.update(
          line.stand,
          (n) => n + line.quantity,
          ifAbsent: () => line.quantity,
        );
      }
    }
    final retailLimit = progress.balance[BalanceField.customerRetailMax]
        .toInt();
    final freeSlot =
        queue.orders.length < lineCapacity &&
        MarketOrderKind.values.any(
          (kind) =>
              queue.orders.where((o) => o.kind == kind).length <
              _arrivalSettings(floor, kind).$2,
        );
    if (!freeSlot) return false;
    return progress.fruitStands.any((stand) {
      if (progress.catalog.floorOf(stand.art) != floor ||
          !progress.isArtworkComplete(stand.art)) {
        return false;
      }
      final rate = _harvestsPerMinute(stand);
      final free = stand.stock - (committed[stand] ?? 0);
      return rate >= 2 &&
          free >= math.max(2, math.min(retailLimit, rate.ceil()));
    });
  }

  bool claimExpress(CustomerOrder order) {
    if (!order.canExpress) return false;
    for (final entry in _queues.entries) {
      final queue = entry.value;
      if (!queue.orders.contains(order)) continue;
      final lines = order.pendingLines.toList();
      order._expressClaimed = true;
      var gold = BigInt.zero;
      for (final line in lines) {
        gold += progress.creditExpressOrder(
          line.stand,
          line.quantity,
          multiplier: BoostBalance.expressMultiplier,
        );
      }
      order._remainingLines.clear();
      order.registerSale(gold);
      _saveQueue(entry.key, queue);
      return true;
    }
    return false;
  }

  static const int truckMinimumOrder = 21;

  /// Compradores que caben en la fila de un piso, de cualquier vehículo. El que
  /// no cabe espera a que haya lugar.
  static const int lineCapacity = 10;

  List<CustomerOrder> ordersAt(FloorDefinition floor) =>
      List.unmodifiable(_queueAt(floor).orders);

  void prepareFirstArrival(FloorDefinition floor, MarketOrderKind kind) {
    final queue = _queueAt(floor);
    queue.firstArrival.add(kind);
    queue.elapsed[kind] = _arrivalSettings(floor, kind).$1;
  }

  double arrivalProgressAt(FloorDefinition floor, MarketOrderKind kind) {
    final queue = _queueAt(floor);
    final (interval, _) = _arrivalSettings(floor, kind);
    return ((queue.elapsed[kind] ?? 0) / interval).clamp(0.0, 1.0);
  }

  (double, int) _arrivalSettings(FloorDefinition floor, MarketOrderKind kind) =>
      switch (kind) {
        MarketOrderKind.retail => (
          progress.customerArrivalSeconds(floor) /
              (rushActive ? BoostBalance.arrivalMultiplier : 1),
          progress.queueCapacity(floor),
        ),
        MarketOrderKind.truck => (
          progress.truckArrivalSeconds(floor) /
              (rushActive ? BoostBalance.arrivalMultiplier : 1),
          progress.truckArrivalUnlocked(floor) ? maxWholesaleTrucks : 0,
        ),
        MarketOrderKind.ship => (
          progress.shipArrivalSeconds(floor) /
              (rushActive ? BoostBalance.arrivalMultiplier : 1),
          progress.shipArrivalUnlocked(floor) ? maxWholesaleShips : 0,
        ),
        _ => (
          progress.extraSeconds(floor, kind) /
              (rushActive ? BoostBalance.arrivalMultiplier : 1),
          progress.marketUnlocked(floor, kind) ? 4 : 0,
        ),
      };

  _Queue _queueAt(FloorDefinition floor) => _queues.putIfAbsent(floor, () {
    final stands = {
      for (final stand in progress.fruitStands) stand.art.id: stand,
    };
    final orders = <CustomerOrder>[];
    String? lastTruckFruit;
    for (final saved in progress.marketTimeline(floor)) {
      // Cada fila es de su piso: lo que una partida vieja pedía de otro se
      // retira.
      final lines =
          [
                (artId: saved.artId, quantity: saved.quantity),
                for (final line in saved.remaining)
                  (artId: line.artId, quantity: line.quantity),
              ]
              .map(
                (line) => (stand: stands[line.artId], quantity: line.quantity),
              )
              .where(
                (line) =>
                    line.stand != null &&
                    progress.catalog.floorOf(line.stand!.art) == floor,
              )
              .map((line) => (stand: line.stand!, quantity: line.quantity))
              .toList();
      if (lines.isEmpty || orders.length >= lineCapacity) continue;
      if (saved.kind == MarketOrderKind.truck) {
        lastTruckFruit = lines.first.stand.art.id;
      }
      orders.add(
        CustomerOrder(
          lines.first.stand,
          lines.first.quantity,
          kind: saved.kind,
          restored: true,
          priorityArtId: saved.priorityArtId,
          failedAttempts: saved.failedAttempts,
          payout: saved.payout,
          express: saved.express,
          remaining: lines.skip(1),
        ),
      );
    }
    return _Queue(orders, progress.lastTruckFruit(floor) ?? lastTruckFruit);
  });

  ({bool changed, bool queueChanged, BigInt gold}) advance(double seconds) {
    var changed = false;
    var queueChanged = false;
    var gold = BigInt.zero;
    if (seconds <= 0) {
      return (changed: changed, queueChanged: queueChanged, gold: gold);
    }

    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      final queue = _queueAt(floor);
      var dirty = false;
      for (final order in queue.orders) {
        // Animación de llegada.
        if (order.phase == CustomerPhase.entering) {
          order._remaining -= seconds;

          if (order._remaining > 0) continue;

          order.phase = CustomerPhase.waiting;
          order._waitingSeconds = 0;

          changed = true;
          continue;
        }

        // Transición después de una venta.
        if (order.phase == CustomerPhase.selling) {
          order._remaining -= seconds;

          if (order._remaining > 0) continue;

          order.finishSale();

          changed = true;
          dirty = true;
          continue;
        }

        // Paciencia del producto actual.
        if (order.phase == CustomerPhase.waiting) {
          order._waitingSeconds += seconds;
        }
      }
      final before = queue.orders.length;
      queue.orders.removeWhere((order) {
        if (order.phase != CustomerPhase.leaving) return false;
        order._remaining -= seconds;
        return order._remaining <= 0;
      });
      if (queue.orders.length != before) changed = true;

      final firstCargo = <FruitStand, CustomerOrder>{
        for (final order in queue.orders.reversed)
          if (order.wholesale && order.pendingCount > 0) order.stand: order,
      };
      final checkoutOrders =
          [
            for (final (index, order) in queue.orders.indexed)
              if (order.canCheckout) (index: index, order: order),
          ]..sort((a, b) {
            // Los minoristas tienen prioridad sobre la carga; dentro de cada
            // grupo manda el orden de llegada.
            final byGroup = a.order.wholesale == b.order.wholesale
                ? 0
                : (a.order.wholesale ? 1 : -1);
            return byGroup == 0 ? a.index.compareTo(b.index) : byGroup;
          });

      // A floor can serve every order whose product window is open during the
      // same update. Retail customers have priority over cargo, and inside
      // each group the buyer who arrived first is served first: a later
      // buyer never takes the stock of a fruit an earlier one is still
      // waiting for, even if its smaller order would fit.
      for (final entry in checkoutOrders) {
        final order = entry.order;
        if (!order.canCheckout) continue;
        final stand = order.stand;
        if (_waitsForSameFruitAhead(queue, entry.index, order)) continue;
        final protected = order.wholesale ? 0 : queue.cargoReserve[stand] ?? 0;
        if (stand.stock - protected < order.quantity) continue;

        final payout = progress.sellFruit(stand, order.quantity);
        if (payout == BigInt.zero) continue;
        if (order.wholesale) {
          queue.cargoReserve.remove(stand);
        } else if (firstCargo[stand] case final cargo?) {
          // Give each side a share of new harvests while cargo is waiting.
          queue.cargoReserve[stand] = math.min(
            cargo.quantity,
            protected + order.quantity,
          );
        }
        gold += payout;

        order.registerSale(payout);
        dirty = true;
      }

      // Procesar compradores que agotaron su paciencia.
      // Se ejecuta después de intentar realizar las ventas.

      for (final order in queue.orders) {
        if (order.phase != CustomerPhase.waiting) {
          continue;
        }

        if (!order.patienceExpired) {
          continue;
        }

        if (!order.skipProduct()) {
          order.leave();
        }

        dirty = true;
      }

      // Liberar las reservas mayoristas que ya no corresponden
      // a ningún pedido activo.

      final activeCargo = <FruitStand, int>{};

      for (final order in queue.orders.reversed) {
        if (!order.wholesale || order.pendingCount == 0) {
          continue;
        }

        activeCargo[order.stand] = order.quantity;
      }

      queue.cargoReserve.removeWhere(
        (stand, _) => !activeCargo.containsKey(stand),
      );

      queue.cargoReserve.updateAll(
        (stand, reserved) => math.min(reserved, activeCargo[stand]!),
      );

      for (final kind in MarketOrderKind.values) {
        final (interval, capacity) = _arrivalSettings(floor, kind);
        if (capacity == 0) continue;
        final previous = queue.elapsed[kind] ?? 0;
        final elapsed = previous + seconds;
        if (elapsed + 1e-9 < interval) {
          queue.elapsed[kind] = elapsed;
          continue;
        }
        // Keep the arrival ready until a place opens. Do not accumulate orders.
        queue.elapsed[kind] = interval;
        if (queue.orders.length >= lineCapacity ||
            queue.orders.where((order) => order.kind == kind).length >=
                capacity) {
          continue;
        }
        final firstArrival = queue.firstArrival.contains(kind);
        final order = _newOrder(floor, queue, kind, firstArrival: firstArrival);
        if (order != null) queue.firstArrival.remove(kind);
        if (order == null) continue;
        queue.elapsed[kind] = previous >= interval
            ? 0
            : math.max(0, elapsed - interval) % interval;
        void add(CustomerOrder next) {
          queue.orders.add(next);
          if (kind == MarketOrderKind.truck) {
            queue.lastTruckFruitId = next.stand.art.id;
            progress.recordTruckFruit(floor, next.stand.art);
          }
        }

        add(order);
        if (rushActive &&
            _random.nextDouble() < BoostBalance.extraArrivalChance &&
            queue.orders.length < lineCapacity &&
            queue.orders.where((o) => o.kind == kind).length < capacity) {
          final extra = _newOrder(floor, queue, kind);
          if (extra != null) add(extra);
        }
        dirty = true;
      }

      if (dirty) {
        _saveQueue(floor, queue);
        changed = true;
        queueChanged = true;
      }
    }
    return (changed: changed, queueChanged: queueChanged, gold: gold);
  }

  /// Whether a buyer of the same group that arrived earlier is still present,
  /// unserved, and waiting for the fruit [order] wants now.
  bool _waitsForSameFruitAhead(_Queue queue, int index, CustomerOrder order) {
    for (var i = 0; i < index; i++) {
      final earlier = queue.orders[i];
      if (earlier.wholesale == order.wholesale &&
          earlier.stand == order.stand &&
          earlier.pendingCount > 0 &&
          (earlier.phase == CustomerPhase.entering ||
              earlier.phase == CustomerPhase.waiting)) {
        return true;
      }
    }
    return false;
  }

  void _saveQueue(FloorDefinition floor, _Queue queue) {
    progress.saveMarketTimeline(floor, [
      for (final order in queue.orders)
        if (order.pendingCount > 0)
          (
            artId: order.stand.art.id,
            quantity: order.quantity,
            kind: order.kind,
            priorityArtId: order._priorityArtId,
            failedAttempts: order._failedAttempts,
            payout: order.payout,
            express: order.express,
            remaining: [
              for (final line in order._remainingLines)
                (artId: line.stand.art.id, quantity: line.quantity),
            ],
          ),
    ]);
  }

  bool _shouldOfferExpress(
    _Queue queue,
    MarketOrderKind kind,
    int largestQuantity,
    int? maximum,
  ) {
    if (kind == MarketOrderKind.retail ||
        maximum == null ||
        largestQuantity < (maximum + 1) ~/ 2) {
      return false;
    }

    final alreadyExists = queue.orders.any(
      (order) => order.kind == kind && order.express && order.pendingCount > 0,
    );

    if (alreadyExists) {
      return false;
    }

    return _random.nextDouble() < BoostBalance.expressChance;
  }

  int _advancedOrderLevel(FloorDefinition floor, MarketOrderKind kind) =>
      progress
          .extraLevel(floor, kind)
          .clamp(1, MarketBalanceRules.advancedOrderLevels)
          .toInt();

  int _advancedLineCount(int candidates, int level) {
    return MarketBalanceRules.advancedLineMaximum(candidates, level);
  }

  CustomerOrder? _newOrder(
    FloorDefinition floor,
    _Queue queue,
    MarketOrderKind kind, {
    bool firstArrival = false,
  }) {
    // 1. Calcular todos los productos comprometidos,
    // incluyendo los pedidos múltiples pendientes.

    final committed = <FruitStand, int>{};

    for (final order in queue.orders) {
      if (order.phase == CustomerPhase.leaving) continue;

      for (final line in order.pendingLines) {
        committed.update(
          line.stand,
          (value) => value + line.quantity,
          ifAbsent: () => line.quantity,
        );
      }
    }

    // 2. Horizonte de producción por comprador.

    final balance = progress.balance;
    final horizon =
        MarketPatience.secondsFor(kind) /
        60.0 *
        balance[BalanceField.orderProductionHorizonFactor];
    final retailLimit = balance[BalanceField.customerRetailMax].toInt();
    final advanced = kind.index >= 3;
    final advancedLevel = advanced ? _advancedOrderLevel(floor, kind) : null;
    final minimum = MarketBalanceRules.orderMinimum(balance, kind);
    final maximum = advanced
        ? MarketBalanceRules.advancedOrderCapacity(
            balance,
            kind,
            advancedLevel!,
          )
        : MarketBalanceRules.orderMaximum(balance, kind);
    final factor = _demandFactor();

    // 3. Funciones de producción y disponibilidad.

    double rate(FruitStand stand) => math.max(0.0, _harvestsPerMinute(stand));

    int free(FruitStand stand) =>
        math.max(0, stand.stock - (committed[stand] ?? 0));

    int expected(FruitStand stand) => (rate(stand) * horizon).floor();

    int supply(FruitStand stand) =>
        math.max(0, stand.stock + expected(stand) - (committed[stand] ?? 0));

    double availability(FruitStand stand) =>
        1 /
        (1 +
            (committed[stand] ?? 0) /
                math.max(1.0, stand.stock + rate(stand) * horizon));

    // Reservar parte de la producción para clientes.

    int retailReserve(FruitStand stand) =>
        (rate(stand) * .5).ceil().clamp(1, retailLimit).toInt();

    // Disponibilidad estimada para transporte.

    int cargoSupply(FruitStand stand) =>
        math.max(0, supply(stand) - retailReserve(stand));

    int quantityFor(FruitStand stand) => math.min(
      maximum,
      ((kind == MarketOrderKind.retail ? supply(stand) : cargoSupply(stand)) *
              factor)
          .floor(),
    );

    // 4. Filtrar productos elegibles.

    final candidates = <FruitStand>[];
    final standsByArtId = {
      for (final stand in progress.fruitStands) stand.art.id: stand,
    };

    // The catalog is the source of truth for the campaign order. This keeps
    // vehicle requests predictable even if the saved stand list was restored
    // in a different order.
    // Cada fila pide solo de su piso. El nivel de un vehículo abre sus primeros
    // productos.
    final fruitLimit = advanced
        ? MarketBalanceRules.unlockedFruitCount(
            floor.products.length,
            advancedLevel!,
          )
        : floor.products.length;

    for (final art in floor.products.take(fruitLimit)) {
      final stand = standsByArtId[art.id];
      if (stand == null) continue;

      if (!progress.isArtworkComplete(stand.art)) {
        continue;
      }

      if (kind == MarketOrderKind.truck) {
        if (!stand.truckMarketUnlocked) continue;
      }

      if (kind == MarketOrderKind.ship) {
        if (!stand.shipMarketUnlocked) continue;
      }
      if (quantityFor(stand) < minimum) continue;
      candidates.add(stand);
    }

    // Mantener el cooldown preparado si no existen
    // productos que puedan abastecer al comprador.

    if (candidates.isEmpty) return null;

    // 5. Determinar cuántos productos diferentes solicitar.

    final n = candidates.length;
    final count = advanced
        ? _advancedLineCount(n, advancedLevel!)
        : _randomLineCount(n);

    final lines = <({FruitStand stand, int quantity})>[];
    final activeFruitOrders = advanced
        ? _activeFruitOrderCounts(queue, kind)
        : null;
    // Preserve advanced fruit quotas, then use the same weighted selection.
    for (var i = 0; i < count; i++) {
      final eligible = candidates
          .where(
            (stand) =>
                !advanced ||
                (activeFruitOrders![stand.art.id] ?? 0) <
                    MarketBalanceRules.maxSameFruitOrders(advancedLevel!),
          )
          .toList();
      if (eligible.isEmpty) break;
      final selected = _selectWeightedCandidate(
        eligible,
        rate,
        free,
        availability,
      );
      candidates.remove(selected);
      final quantity = quantityFor(selected);
      if (quantity < minimum) continue;
      lines.add((stand: selected, quantity: quantity));
      activeFruitOrders?.update(
        selected.art.id,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
    }

    // 8. Crear el comprador con todos sus productos.

    if (lines.isEmpty) return null;

    var first = lines.removeAt(0);

    final express = _shouldOfferExpress(
      queue,
      kind,
      lines.fold<int>(
        first.quantity,
        (largest, line) => math.max(largest, line.quantity),
      ),
      maximum,
    );

    // Un pedido exprés trae el doble de cada fruta, aunque supere el máximo
    // normal del pedido.
    if (express) {
      first = (
        stand: first.stand,
        quantity: first.quantity * BoostBalance.expressSizeMultiplier,
      );
      for (var i = 0; i < lines.length; i++) {
        lines[i] = (
          stand: lines[i].stand,
          quantity: lines[i].quantity * BoostBalance.expressSizeMultiplier,
        );
      }
    }

    return CustomerOrder(
      first.stand,
      first.quantity,
      kind: kind,
      remaining: lines,
      express: express,
    );
  }

  Map<String, int> _activeFruitOrderCounts(_Queue queue, MarketOrderKind kind) {
    final counts = <String, int>{};

    for (final order in queue.orders) {
      if (order.kind != kind || order.pendingCount == 0) continue;

      // A fruit counts once per open order, even if that order contains more
      // than one line. This is the unit the player sees in the vehicle queue.
      final fruitIds = <String>{
        for (final line in order.pendingLines) line.stand.art.id,
      };
      for (final fruitId in fruitIds) {
        counts.update(fruitId, (count) => count + 1, ifAbsent: () => 1);
      }
    }

    return counts;
  }

  double _demandFactor() {
    final b = progress.balance;
    final a = b[BalanceField.orderDemandMinFactor];
    final z = b[BalanceField.orderDemandMaxFactor];
    final low = math.min(a, z);
    final high = math.max(a, z);
    return low + _random.nextDouble() * (high - low);
  }

  int _randomLineCount(int candidates) {
    final draw = _random.nextDouble();
    var count = 1;

    for (var k = 2; k <= candidates; k++) {
      final probability = (.5 + .1 * (candidates - 2) - .2 * (k - 2)).clamp(
        .1,
        1.0,
      );

      if (draw >= probability) break;

      count = k;
    }
    return count;
  }

  FruitStand _selectWeightedCandidate(
    List<FruitStand> candidates,
    double Function(FruitStand) rate,
    int Function(FruitStand) free,
    double Function(FruitStand) availability,
  ) {
    final totalRate = candidates.fold(
      0.0,
      (value, stand) => value + rate(stand),
    );
    final totalFree = candidates.fold(
      0.0,
      (value, stand) => value + free(stand),
    );
    final totalAvailability = candidates.fold(
      0.0,
      (value, stand) => value + availability(stand),
    );
    final uniform = 1 / candidates.length;

    final b = progress.balance;
    final w = [
      b[BalanceField.orderProductionWeight],
      b[BalanceField.orderInventoryWeight],
      b[BalanceField.orderAvailabilityWeight],
      b[BalanceField.orderRandomWeight],
    ];
    final total = w.reduce((a, b) => a + b);
    double weight(FruitStand stand) => total <= 0
        ? uniform
        : (w[0] * (totalRate > 0 ? rate(stand) / totalRate : uniform) +
                  w[1] * (totalFree > 0 ? free(stand) / totalFree : uniform) +
                  w[2] *
                      (totalAvailability > 0
                          ? availability(stand) / totalAvailability
                          : uniform) +
                  w[3] * uniform) /
              total;

    var ticket = _random.nextDouble();
    var selected = candidates.last;
    for (final stand in candidates) {
      ticket -= weight(stand);
      if (ticket < 0) {
        selected = stand;
        break;
      }
    }
    return selected;
  }
}

class _Queue {
  _Queue(this.orders, this.lastTruckFruitId);

  final List<CustomerOrder> orders;
  String? lastTruckFruitId;
  final elapsed = <MarketOrderKind, double>{};
  final firstArrival = <MarketOrderKind>{};
  final cargoReserve = <FruitStand, int>{};
}
