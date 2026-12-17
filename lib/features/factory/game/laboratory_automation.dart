import '../catalog/floor_catalog.dart';
import '../domain/progress.dart';
import 'factory_game.dart';

/// Una compra que la automatización podría hacer ahora mismo.
class AutoPurchase {
  const AutoPurchase({
    required this.cost,
    required this.label,
    required this.execute,
  });

  final BigInt cost;
  final String label;

  /// Hace la compra y devuelve cuántas unidades se compraron (0 si falló).
  final int Function() execute;
}

/// Ayudas del laboratorio: compras y boosts automáticos.
///
/// Las compras se hacen **de una en una**: en cada movimiento gana lo más
/// barato que se pueda pagar en ese momento (bola de cualquier fruta o mejora
/// del mercado). Tras cada compra los precios cambian, así que se vuelve a
/// decidir. No depende de la interfaz: sigue comprando con diálogos o logros
/// encima.
class LaboratoryAutomation {
  LaboratoryAutomation(
    this.game, {
    bool Function(FloorDefinition, bool Function(FloorDefinition))?
    applyMarketUpgrade,
  }) : _applyMarketUpgrade = applyMarketUpgrade ?? game.applyMarketUpgrade;

  final FactoryGame game;
  final bool Function(FloorDefinition, bool Function(FloorDefinition))
  _applyMarketUpgrade;

  /// Compras que se pueden pagar ahora, de la más barata a la más cara. A igual
  /// precio manda el orden del catálogo.
  List<AutoPurchase> candidates() => _candidates({});

  /// El precio de una bola solo cambia al comprar una de esa fruta; calcularlo
  /// es caro, así que en una ráfaga se reutiliza mientras no cambie el número
  /// de bolas.
  BigInt _ballPrice(
    FruitStand stand,
    Map<FruitStand, ({int balls, BigInt price})> cache,
  ) {
    final balls = stand.coloredBalls.length;
    final cached = cache[stand];
    if (cached != null && cached.balls == balls) return cached.price;
    final price = game.progress.price(Upgrade.ball, stand: stand);
    cache[stand] = (balls: balls, price: price);
    return price;
  }

  List<AutoPurchase> _candidates(
    Map<FruitStand, ({int balls, BigInt price})> cache,
  ) {
    final progress = game.progress;
    final result = <AutoPurchase>[];

    for (final stand in progress.fruitStands) {
      final cost = _ballPrice(stand, cache);
      if (progress.coins >= cost) {
        result.add(
          AutoPurchase(
            cost: cost,
            label: 'ball:${stand.art.id}',
            execute: () => game.buyBallPaying(stand, cost) ? 1 : 0,
          ),
        );
      }
    }

    void market(
      FloorDefinition floor,
      String label,
      BigInt Function() price,
      bool Function(FloorDefinition) buy,
    ) => result.add(
      AutoPurchase(
        cost: price(),
        label: '$label:${floor.id}',
        execute: () => _applyMarketUpgrade(floor, buy) ? 1 : 0,
      ),
    );

    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      if (progress.canUpgradeArrival(floor)) {
        market(
          floor,
          'arrival',
          () => progress.arrivalUpgradePrice(floor),
          progress.upgradeArrival,
        );
      }
      if (progress.canUpgradeTruckArrival(floor)) {
        market(
          floor,
          'truck',
          () => progress.truckArrivalUpgradePrice(floor),
          progress.upgradeTruckArrival,
        );
      }
      if (progress.canUpgradeShipArrival(floor)) {
        market(
          floor,
          'ship',
          () => progress.shipArrivalUpgradePrice(floor),
          progress.upgradeShipArrival,
        );
      }
      for (final kind in MarketOrderKind.values.skip(3)) {
        if (progress.canUpgradeExtra(floor, kind)) {
          market(
            floor,
            kind.name,
            () => progress.extraPrice(floor, kind),
            (target) => progress.upgradeExtra(target, kind),
          );
        }
      }
    }

    // `sort` no es estable: el índice desempata por orden del catálogo.
    final order = {
      for (final (index, purchase) in result.indexed) purchase: index,
    };
    result.sort((a, b) {
      final cost = a.cost.compareTo(b.cost);
      return cost == 0 ? order[a]!.compareTo(order[b]!) : cost;
    });
    return result;
  }

  /// Hace la compra más barata. Devuelve las unidades compradas (0 si no hay
  /// nada que pagar).
  int buyCheapest() => _buyCheapest({});

  int _buyCheapest(Map<FruitStand, ({int balls, BigInt price})> cache) {
    final options = _candidates(cache);
    return options.isEmpty ? 0 : options.first.execute();
  }

  /// Gasta rápido, pero de una compra a la vez y siempre la más barata en cada
  /// paso. Se detiene al no poder pagar nada, al llegar a [maximum] o al
  /// agotar [budget] (para no congelar la interfaz).
  int spend({
    int maximum = 60,
    Duration budget = const Duration(milliseconds: 12),
  }) {
    final clock = Stopwatch()..start();
    final cache = <FruitStand, ({int balls, BigInt price})>{};
    var purchases = 0;
    while (purchases < maximum && clock.elapsed < budget) {
      final bought = _buyCheapest(cache);
      if (bought <= 0) break;
      purchases += bought;
    }
    return purchases;
  }

  /// Reclama lo que el juego ofrece: boosts del Edificio y de Mascotas, y los
  /// compradores especiales (pedido exprés). Devuelve cuántos reclamó.
  int claimBoosts() {
    var claimed = 0;
    for (final offer in [game.boosts.offer, game.boosts.petOffer]) {
      if (offer == null) continue;
      game.claimBoost(offer);
      claimed++;
    }
    for (final order in game.expressOrders()) {
      if (!order.canExpress) continue;
      game.claimExpress(order);
      claimed++;
    }
    return claimed;
  }
}
