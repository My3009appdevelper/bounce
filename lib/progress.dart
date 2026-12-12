import 'dart:collection';
import 'dart:math' as math;

import 'floor_catalog.dart';
import 'game_balance.dart';
import 'pixel_art.dart';

enum Upgrade {
  ball,
  // Preserve the saved names and ordering used by older progress files.
  speed,
  value,
  whiteBall;

  bool get buysBall => this == ball || this == whiteBall;
}

enum Appearance { system, light, dark }

final _thousandsSeparator = RegExp(r'\B(?=(\d{3})+(?!\d))');

String formatWholeNumber(int value) =>
    value.toString().replaceAll(_thousandsSeparator, ',');

const _moneySuffixes = ['', 'k', 'm', 'b', 't', 'qa', 'qi'];

String formatCompactMoney(int wholeCoins) {
  var amount = wholeCoins;
  var group = 0;
  var decimal = 0;
  while ((amount >= 1000 || amount <= -1000) &&
      group < _moneySuffixes.length - 1) {
    decimal = amount.remainder(1000).abs() ~/ 100;
    amount ~/= 1000;
    group++;
  }
  final fraction = decimal == 0 ? '' : '.$decimal';
  return '$amount$fraction${_moneySuffixes[group]}';
}

String formatCoins(int tenths) => formatCompactMoney(tenths ~/ 10);

String formatCompactQuantity(int value) {
  var amount = value;
  var group = 0;
  var decimal = 0;

  while ((amount >= 1000 || amount <= -1000) &&
      group < _moneySuffixes.length - 1) {
    decimal = amount.remainder(1000).abs() ~/ 100;
    amount ~/= 1000;
    group++;
  }

  if (group == 0) return value.toString();

  return '$amount.$decimal${_moneySuffixes[group]}';
}

class ColoredBall {
  ColoredBall(this.pigment);

  Pigment pigment;
}

class FruitStand {
  FruitStand(
    this.art,
    this.coloredBalls, {
    this.whiteBalls = 1,
    this.stock = 0,
    this.totalSold = 0,
    this.speedLevel = 0,
    this.valueLevel = 0,
    int? productionPixels,
    int? openingReference,
  }) : _productionPixels = productionPixels,
       _openingReference = openingReference;

  final PixelArt art;
  final List<ColoredBall> coloredBalls;
  int whiteBalls;
  int stock;
  int totalSold;
  bool get truckMarketUnlocked => totalSold >= 30;
  bool get shipMarketUnlocked => totalSold >= 100;
  int speedLevel;
  int valueLevel;
  int? _productionPixels;
  int? _openingReference;
  int _milestonePurchaseCount = -1;
  int _pigmentMultiplier = 1;

  Iterable<Pigment> get palette => art.requirements.keys;

  // The saved list counts purchases. Each tier changes the weight of future buys.
  ({int weight, int count, int specialTiers}) get fleet {
    var remaining = coloredBalls.length;
    if (remaining < 100) return (weight: 1, count: remaining, specialTiers: 0);
    remaining -= 100;
    var weight = 10;
    var tiers = 1;
    while (remaining >= 90) {
      remaining -= 90;
      weight *= 10;
      tiers++;
    }
    return (weight: weight, count: 10 + remaining, specialTiers: tiers);
  }

  int get ballCount => fleet.count * fleet.weight;

  int get pigmentMultiplier {
    final purchases = coloredBalls.length;
    if (purchases == _milestonePurchaseCount) return _pigmentMultiplier;
    final count = ballCount;
    var bonus = const [
      5,
      10,
      15,
      25,
      50,
      75,
      100,
    ].where((goal) => count >= goal).length;
    bonus += const [200, 300, 500, 1000].where((goal) => count >= goal).length;
    for (var scale = 1000; scale < count; scale *= 10) {
      bonus += const [
        15,
        25,
        50,
        75,
        100,
      ].where((goal) => count >= scale * goal ~/ 10).length;
    }
    _milestonePurchaseCount = purchases;
    return _pigmentMultiplier = 1 + bonus;
  }

  Iterable<({ColoredBall? ball, int weight})> get physicalFleet sync* {
    final group = fleet;
    if (coloredBalls.isEmpty) return;
    final color = coloredBalls.first;
    for (var index = 0; index < group.count; index++) {
      yield (ball: color, weight: group.weight);
    }
  }

  void _produce(int pixels) {
    // Keep the completed fruit visible until the next production bounce.
    final total = (_productionPixels ?? 0) % art.canvasCells + pixels;
    stock += total ~/ art.canvasCells;
    _productionPixels = (total - 1) % art.canvasCells + 1;
  }

  Map<String, Object> toJson() => {
    'art': art.id,
    'whiteBalls': whiteBalls,
    'stock': stock,
    'totalSold': totalSold,
    'speedLevel': speedLevel,
    'valueLevel': valueLevel,
    'productionPixels': ?_productionPixels,
    'openingReference': ?_openingReference,
    'coloredBalls': [
      for (final ball in coloredBalls) {'pigment': ball.pigment.name},
    ],
  };
}

typedef QueuedCustomerOrder = ({String artId, int quantity});

enum MarketOrderKind {
  retail,
  truck,
  ship,
  train,
  plane,
  cruise,
  rocket,
  spaceship,
}

typedef MarketTicket = ({
  String artId,
  int quantity,
  MarketOrderKind kind,
  List<QueuedCustomerOrder> remaining,
  String? priorityArtId,
  int failedAttempts,
  int payout,
});

const maxWholesaleTrucks = 4;
const maxWholesaleShips = 4;
const maxRetailCustomers = 4;

class Progress {
  // Stored atomically with the game inventory. Null means no reservation.
  Map<String, dynamic>? communityReservation;
  final Map<String, int> _homeConstruction = {};

  int homeConstruction(String id) => _homeConstruction[id] ?? 0;

  void creditHomeConstruction(String id, int value, int total) {
    if (value <= 0 || total <= 0) return;
    _homeConstruction[id] = homeConstruction(id) + value;
  }

  // White balls are currently decorative in Home.
  static bool get whiteBallProductionEnabled => false;

  Progress({
    GameBalance balance = const GameBalance.defaults(),
    FloorCatalog? catalog,
  }) : catalog = catalog ?? defaultFloorCatalog,
       _balance = balance,
       whiteBalls = 1,
       _levels = List.filled(Upgrade.values.length, 0),
       _canvasProgress = 0,
       _completedArtworkIds = {},
       _currentArt = (catalog ?? defaultFloorCatalog).products.first {
    _stands.add(_newStand(_currentArt!));
  }

  Progress._(
    this.coins,
    this.earned,
    this._levels,
    List<ColoredBall> balls,
    this._canvasProgress,
    this._completedArtworkIds,
    this.legacyCompletedArt,
    this.classicCompletedArt,
    this.language,
    this._currentArt,
    this.whiteBalls,
    this._balance,
    this.catalog, [
    Map<String, FruitStand> savedStands = const {},
    bool restoreLegacyPrices = false,
  ]) {
    final frontier = currentArt;
    for (final art in artworks) {
      if (isArtworkComplete(art) || art == frontier) {
        final saved = savedStands[art.id];
        final stand =
            saved ??
            (art == frontier && savedStands.isEmpty
                ? FruitStand(
                    art,
                    balls.isEmpty ? _newStand(art).coloredBalls : balls,
                    whiteBalls: whiteBalls,
                    speedLevel: _levels[Upgrade.speed.index],
                    valueLevel: _levels[Upgrade.value.index],
                  )
                : _newStand(art));
        if (_stands.isNotEmpty &&
            ((saved == null && (art == frontier || !restoreLegacyPrices)) ||
                (art == frontier && restoreLegacyPrices))) {
          final previous = _stands.last;
          stand._openingReference ??=
              _colorBallPrice(previous, legacy: restoreLegacyPrices) ~/ 10;
        }
        if (saved == null && isArtworkComplete(art)) stand.stock = 1;
        _stands.add(stand);
      }
    }
  }

  static const maxSpeed = 20.0;
  static const _cargoPricingVersion = 3;
  static const _maxCurrency = 9007199254740991;
  static const _maxOpeningMultiplier = 12;
  final FloorCatalog catalog;

  // Currency uses integer tenths, including prices and saved balances.
  // Runtime-only boost state; permanent balance and save format stay unchanged.
  int incomeMultiplier = 1;
  double productiveSpeedMultiplier = 1;
  double normalIncomeCounter = 0;

  int coins = 0;
  int earned = 0;
  int legacyCompletedArt = 0;
  int classicCompletedArt = 0;
  String? language;
  Appearance appearance = Appearance.dark;
  int whiteBalls;
  final _whiteBallsByFloor = <FloorDefinition, int>{};
  final _queueUpgrades = <FloorDefinition, int>{};
  final _arrivalUpgrades = <FloorDefinition, int>{};
  final _truckArrivalUpgrades = <FloorDefinition, int>{};
  final _shipArrivalUpgrades = <FloorDefinition, int>{};
  final _backgroundCells = <FloorDefinition, int>{};
  final List<int> _levels;
  final _stands = <FruitStand>[];
  late final List<FruitStand> fruitStands = UnmodifiableListView(_stands);
  int _canvasProgress;
  final Set<String> _completedArtworkIds;
  PixelArt? _currentArt;
  GameBalance _balance;
  GameBalance get balance => _balance;

  FruitStand _newStand(PixelArt art) =>
      FruitStand(art, [ColoredBall(art.mainPigment)], whiteBalls: 0);
  FruitStand get currentStand => _stands.last;
  List<ColoredBall> get coloredBalls => currentStand.coloredBalls;

  int paintedBackgroundCells(FloorDefinition floor) =>
      _backgroundCells[floor] ?? 0;
  bool backgroundReady(FloorDefinition floor) =>
      paintedBackgroundCells(floor) >= floor.backgroundCells;

  Iterable<({PixelArt art, Pigment pigment, int weight})> specialBalls(
    FloorDefinition floor,
  ) sync* {
    for (final stand in _stands) {
      if (catalog.floorOf(stand.art) != floor) continue;
      var weight = 100;
      for (var tier = 0; tier < stand.fleet.specialTiers; tier++) {
        yield (art: stand.art, pigment: stand.art.mainPigment, weight: weight);
        weight *= 10;
      }
    }
  }

  bool creditBackgroundBounce(
    FloorDefinition floor, {
    required int weight,
    required bool white,
  }) {
    if (white) {
      if (!whiteBallProductionEnabled) return false;
      final stand = _stands.firstWhere(
        (stand) => catalog.floorOf(stand.art) == floor,
      );
      final base = rewardAt(stand);
      normalIncomeCounter += base;
      _creditBoostedGold(base);
    }
    if (backgroundReady(floor)) return false;
    _backgroundCells[floor] = math.min(
      floor.backgroundCells,
      paintedBackgroundCells(floor) + weight,
    );
    if (backgroundReady(floor) && _currentArt == null) _advanceProduct();
    return true;
  }

  int get totalWhiteBalls => catalog.floors
      .take(arenaLevel)
      .fold(0, (sum, floor) => sum + activeFloorWhiteBalls(floor));

  int level(Upgrade upgrade, {FruitStand? stand}) => switch (upgrade) {
    Upgrade.speed => (stand ?? currentStand).speedLevel,
    Upgrade.value => (stand ?? currentStand).valueLevel,
    _ => _levels[upgrade.index],
  };
  int get ballCount => _stands.fold(0, (sum, stand) => sum + stand.ballCount);
  int pigmentCount(Pigment pigment) =>
      currentArt?.pigmentInPrefix(pigment, _canvasProgress) ?? 0;

  /// The first drawing uses pigments. Established stands draw their next fruit
  /// independently as they produce stock.
  int paintedCells(PixelArt art) {
    if (isArtworkComplete(art)) {
      return _stands
              .firstWhere((stand) => stand.art == art)
              ._productionPixels ??
          art.canvasCells;
    }
    return art == currentArt ? _canvasProgress : 0;
  }

  // Frozen order for converting saves made before stable artwork IDs.
  static final _originalArtworks = [
    'golden-retriever',
    'cat',
    'parrot',
    'mouse',
    'turtle',
    'moon-jellyfish',
    'midnight-reef',
  ];
  // Pigment IDs and original pixel totals used by the two replaced sprites.
  static const _oldFruitPalettes = {
    'cherry': {
      'cherryRed': (id: 'red', pixels: 120),
      'burgundy': (id: 'wine', pixels: 82),
      'cherryHighlight': (id: 'stem', pixels: 11),
    },
    'lemon': {
      'yellow': (id: 'yellow', pixels: 318),
      'ochre': (id: 'shadow', pixels: 138),
      'cream': (id: 'leaf', pixels: 101),
    },
  };
  List<PixelArt> get artworks => catalog.products;
  PixelArt? get currentArt => _currentArt;
  int get completedArt =>
      _completedArtworkIds.where(catalog.byId.containsKey).length;
  ({PixelArt art, List<Pigment?> balls})? _lastCompletion;
  ({PixelArt art, List<Pigment?> balls})? get lastCompletion => _lastCompletion;
  bool isArtworkComplete(PixelArt art) => _completedArtworkIds.contains(art.id);
  int get sides => (currentArt ?? artworks.last).sides;
  FloorDefinition get activeFloor => catalog.floorOf(currentStand.art);
  int get arenaLevel => catalog.floors.indexOf(activeFloor) + 1;

  Iterable<Pigment> get availableColors =>
      currentArt?.requirements.keys ?? arenaPalette;

  int get reward => rewardAt(currentStand);
  int rewardAt(FruitStand stand) {
    // Keep small purchase increments until the payout is converted to tenths.
    final base =
        balance[BalanceField.reward] +
        balance[BalanceField.rewardIncrease] * stand.valueLevel;
    final multiplier = math.pow(
      balance[BalanceField.productRewardGrowth],
      catalog.tierOf(stand.art),
    );
    final catalogPrice = _catalogColorBallPrice(stand);
    final openingRatio =
        _openingColorBallPrice(stand, catalogPrice) / catalogPrice;
    final openingPremium =
        1 +
        (openingRatio - 1) *
            balance[BalanceField.openingPremiumGoldPercent] /
            100;
    final milestone =
        1 +
        (stand.pigmentMultiplier - 1) *
            balance[BalanceField.milestoneGoldBonusPercent] /
            100;
    return math
        .min(_maxCurrency, base * multiplier * openingPremium * milestone * 10)
        .round();
  }

  final _customerQueues = <FloorDefinition, List<QueuedCustomerOrder>>{};
  final _wholesaleOrders = <FloorDefinition, List<QueuedCustomerOrder>>{};
  final _marketTimeline = <FloorDefinition, List<MarketTicket>>{};
  final _lastTruckFruit = <FloorDefinition, String>{};

  String? lastTruckFruit(FloorDefinition floor) => _lastTruckFruit[floor];

  void recordTruckFruit(FloorDefinition floor, PixelArt art) {
    _lastTruckFruit[floor] = art.id;
  }

  List<MarketTicket> marketTimeline(FloorDefinition floor) =>
      _marketTimeline[floor] ??
      [
        for (final order in wholesaleOrdersAt(floor))
          (
            artId: order.artId,
            quantity: order.quantity,
            kind: MarketOrderKind.truck,
            remaining: const <QueuedCustomerOrder>[],
            priorityArtId: null,
            failedAttempts: 0,
            payout: 0,
          ),
        for (final order in customerOrdersAt(floor))
          (
            artId: order.artId,
            quantity: order.quantity,
            kind: MarketOrderKind.retail,
            remaining: const <QueuedCustomerOrder>[],
            priorityArtId: null,
            failedAttempts: 0,
            payout: 0,
          ),
      ];

  void saveMarketTimeline(
    FloorDefinition floor,
    Iterable<MarketTicket> orders,
  ) {
    final timeline = List<MarketTicket>.unmodifiable(orders);
    saveCustomerQueue(floor, [
      for (final o in timeline)
        if (o.kind == MarketOrderKind.retail)
          (artId: o.artId, quantity: o.quantity),
    ]);
    saveWholesaleQueue(floor, [
      for (final o in timeline)
        if (o.kind == MarketOrderKind.truck)
          (artId: o.artId, quantity: o.quantity),
    ]);
    _marketTimeline[floor] = timeline;
  }

  int get minimumTruckStock =>
      balance[BalanceField.customerWholesaleUnlockStock].toInt();

  bool truckArrivalUnlocked(FloorDefinition floor) =>
      (_truckArrivalUpgrades[floor] ?? 0) > 0;

  bool shipArrivalUnlocked(FloorDefinition floor) =>
      (_shipArrivalUpgrades[floor] ?? 0) > 0;

  List<QueuedCustomerOrder> wholesaleOrdersAt(FloorDefinition floor) =>
      _wholesaleOrders[floor] ?? const [];

  void saveWholesaleQueue(
    FloorDefinition floor,
    Iterable<QueuedCustomerOrder> orders,
  ) {
    _wholesaleOrders[floor] = List.unmodifiable(orders);
    _marketTimeline.remove(floor);
  }

  List<QueuedCustomerOrder> customerOrdersAt(FloorDefinition floor) =>
      _customerQueues[floor] ?? const [];

  void saveCustomerQueue(
    FloorDefinition floor,
    Iterable<QueuedCustomerOrder> orders,
  ) {
    _customerQueues[floor] = List.unmodifiable(orders);
    _marketTimeline.remove(floor);
  }

  void _restoreCustomerQueues(Object? saved, {bool wholesale = false}) {
    if (saved is! List) return;
    for (final item in saved) {
      if (item is! Map<String, dynamic>) continue;
      final art = catalog.byId[item['art']];
      final quantity = item['quantity'];
      if (art == null ||
          quantity is! int ||
          quantity < 1 ||
          quantity > 3072000 ||
          !_stands.any((stand) => stand.art == art)) {
        continue;
      }
      final floor = catalog.floorOf(art);
      if (wholesale) {
        saveWholesaleQueue(floor, [
          ...wholesaleOrdersAt(floor),
          (artId: art.id, quantity: quantity),
        ]);
        continue;
      }
      final orders = customerOrdersAt(floor);
      saveCustomerQueue(floor, [
        ...orders,
        (artId: art.id, quantity: quantity),
      ]);
    }
  }

  /// Whole coins per fruit, based on the reward for one unfused ball's bounce.
  double saleMultiplierAt(FruitStand stand) =>
      balance[BalanceField.fruitSaleMultiplier] +
      (stand.pigmentMultiplier - 1) *
          balance[BalanceField.fruitSaleMilestoneStep];

  int fruitSalePrice(FruitStand stand) => math
      .min(_maxCurrency ~/ 10, rewardAt(stand) * saleMultiplierAt(stand) / 10)
      .ceil();

  /// Exchanges whole harvested fruits for gold in a single state transition.
  int sellFruit(FruitStand stand, int quantity) {
    if (!_stands.contains(stand) ||
        !isArtworkComplete(stand.art) ||
        quantity < 1 ||
        quantity > stand.stock) {
      return 0;
    }

    final unitPrice = fruitSalePrice(stand) * 10;

    final gold = quantity > _maxCurrency ~/ unitPrice
        ? _maxCurrency
        : unitPrice * quantity;

    stand.stock -= quantity;

    // Registrar las unidades vendidas históricamente.
    stand.totalSold += quantity;

    normalIncomeCounter += gold;
    return _creditBoostedGold(gold);
  }

  // Keep collision work bounded even when speed upgrades compound.
  double get speed => speedAt(currentStand);
  double speedAt(FruitStand stand) => math.min(
    maxSpeed,
    balance[BalanceField.speed] +
        balance[BalanceField.speedIncrement] * stand.speedLevel,
  );
  int floorWhiteBalls(FloorDefinition floor) => _whiteBallsByFloor[floor] ?? 1;

  int activeFloorWhiteBalls(FloorDefinition floor) =>
      whiteBallProductionEnabled ? floorWhiteBalls(floor) : 0;

  bool whiteBallUnlockedFor(FloorDefinition floor) =>
      floor.products.where(isArtworkComplete).length >= floorWhiteBalls(floor);

  bool get whiteBallUnlocked => whiteBallUnlockedFor(activeFloor);

  int queueCapacity(FloorDefinition floor) => maxRetailCustomers;

  int queueUpgradePrice(FloorDefinition floor) =>
      _floorUpgradePrice(floor, 500000, 1.25, _queueUpgrades[floor] ?? 0);

  bool canUpgradeQueue(FloorDefinition floor) =>
      queueCapacity(floor) < maxRetailCustomers &&
      _stands.any((stand) => catalog.floorOf(stand.art) == floor) &&
      coins >= queueUpgradePrice(floor);

  bool upgradeQueue(FloorDefinition floor) {
    if (!canUpgradeQueue(floor)) return false;
    coins -= queueUpgradePrice(floor);
    _queueUpgrades.update(floor, (level) => level + 1, ifAbsent: () => 1);
    return true;
  }

  double customerArrivalSeconds(FloorDefinition floor, {bool next = false}) {
    final level = (_arrivalUpgrades[floor] ?? 0) + (next ? 1 : 0);
    return math.max(
      2,
      balance[BalanceField.customerInterval] -
          balance[BalanceField.customerIntervalReduction] * level,
    );
  }

  int arrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance[BalanceField.customerArrivalUpgradeBase].toInt(),
    balance[BalanceField.customerArrivalUpgradeGrowth],
    _arrivalUpgrades[floor] ?? 0,
  );

  int _floorUpgradePrice(
    FloorDefinition floor,
    int base,
    double growth,
    int level,
  ) =>
      10 *
      math
          .min(
            _maxCurrency ~/ 10,
            base *
                math.pow(growth, level) *
                math.pow(2.2, catalog.floors.indexOf(floor)),
          )
          .round();

  bool canUpgradeArrival(FloorDefinition floor) =>
      catalog.floors.take(arenaLevel).contains(floor) &&
      customerArrivalSeconds(floor) >
          customerArrivalSeconds(floor, next: true) &&
      coins >= arrivalUpgradePrice(floor);

  bool upgradeArrival(FloorDefinition floor) {
    if (!canUpgradeArrival(floor)) return false;
    coins -= arrivalUpgradePrice(floor);
    _arrivalUpgrades.update(floor, (level) => level + 1, ifAbsent: () => 1);
    return true;
  }

  double truckArrivalSeconds(FloorDefinition floor, {bool next = false}) {
    final level = (_truckArrivalUpgrades[floor] ?? 0) + (next ? 1 : 0);
    return math.max(
      5,
      balance[BalanceField.truckInterval] -
          balance[BalanceField.truckIntervalReduction] * level,
    );
  }

  int truckArrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance[BalanceField.truckArrivalUpgradeBase].toInt(),
    balance[BalanceField.truckArrivalUpgradeGrowth],
    _truckArrivalUpgrades[floor] ?? 0,
  );

  bool canUpgradeTruckArrival(FloorDefinition floor) =>
      catalog.floors.take(arenaLevel).contains(floor) &&
      (!truckArrivalUnlocked(floor) ||
          truckArrivalSeconds(floor) >
              truckArrivalSeconds(floor, next: true)) &&
      coins >= truckArrivalUpgradePrice(floor);

  bool upgradeTruckArrival(FloorDefinition floor) {
    if (!canUpgradeTruckArrival(floor)) return false;
    coins -= truckArrivalUpgradePrice(floor);
    _truckArrivalUpgrades.update(
      floor,
      (level) => level + 1,
      ifAbsent: () => 1,
    );
    return true;
  }

  double shipArrivalSeconds(FloorDefinition floor, {bool next = false}) =>
      math.max(
        15,
        balance[BalanceField.shipInterval] -
            balance[BalanceField.shipIntervalReduction] *
                ((_shipArrivalUpgrades[floor] ?? 0) + (next ? 1 : 0)),
      );

  int shipArrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance[BalanceField.shipArrivalUpgradeBase].toInt(),
    balance[BalanceField.shipArrivalUpgradeGrowth],
    _shipArrivalUpgrades[floor] ?? 0,
  );

  bool canUpgradeShipArrival(FloorDefinition floor) =>
      truckArrivalUnlocked(floor) &&
      catalog.floors.take(arenaLevel).contains(floor) &&
      (!shipArrivalUnlocked(floor) ||
          shipArrivalSeconds(floor) > shipArrivalSeconds(floor, next: true)) &&
      coins >= shipArrivalUpgradePrice(floor);

  bool upgradeShipArrival(FloorDefinition floor) {
    if (!canUpgradeShipArrival(floor)) return false;
    coins -= shipArrivalUpgradePrice(floor);
    _shipArrivalUpgrades.update(floor, (level) => level + 1, ifAbsent: () => 1);
    return true;
  }

  final _extraArrival = <FloorDefinition, Map<MarketOrderKind, int>>{};
  int extraLevel(FloorDefinition floor, MarketOrderKind kind) =>
      _extraArrival[floor]?[kind] ?? 0;
  bool marketUnlocked(FloorDefinition floor, MarketOrderKind kind) =>
      switch (kind) {
        MarketOrderKind.retail => true,
        MarketOrderKind.truck => truckArrivalUnlocked(floor),
        MarketOrderKind.ship => shipArrivalUnlocked(floor),
        _ => extraLevel(floor, kind) > 0,
      };
  double extraSeconds(
    FloorDefinition floor,
    MarketOrderKind kind, {
    bool next = false,
  }) => math.max(
    30.0,
    240.0 +
        120.0 * (kind.index - 3) -
        15.0 * math.max(0, extraLevel(floor, kind) + (next ? 1 : 0) - 1),
  );
  int extraPrice(FloorDefinition floor, MarketOrderKind kind) =>
      _floorUpgradePrice(
        floor,
        const [
          10000000,
          1000000000,
          100000000000,
          10000000000000,
          100000000000000,
        ][kind.index - 3],
        1.8,
        extraLevel(floor, kind),
      );
  bool canUpgradeExtra(FloorDefinition floor, MarketOrderKind kind) =>
      catalog.floors.take(arenaLevel).contains(floor) &&
      marketUnlocked(floor, MarketOrderKind.values[kind.index - 1]) &&
      (!marketUnlocked(floor, kind) ||
          extraSeconds(floor, kind) > extraSeconds(floor, kind, next: true)) &&
      coins >= extraPrice(floor, kind);
  bool upgradeExtra(FloorDefinition floor, MarketOrderKind kind) {
    if (!canUpgradeExtra(floor, kind)) return false;
    coins -= extraPrice(floor, kind);
    _extraArrival
        .putIfAbsent(floor, () => {})
        .update(kind, (v) => v + 1, ifAbsent: () => 1);
    return true;
  }

  void applyBalance(GameBalance updated) => _balance = updated;

  num _catalogColorBallPrice(FruitStand stand) => math.min(
    _maxCurrency ~/ 10,
    balance[BalanceField.colorPrice] *
        math.pow(
          balance[BalanceField.productPriceGrowth],
          catalog.tierOf(stand.art),
        ),
  );

  // Stop unusually expensive purchases in one stand from compounding forever.
  num _openingColorBallPrice(FruitStand stand, num catalogPrice) => math.max(
    catalogPrice,
    math.min(
      stand._openingReference ?? 0,
      catalogPrice * _maxOpeningMultiplier,
    ),
  );

  int _colorBallPrice(FruitStand stand, {bool legacy = false}) {
    final purchases = math.max(0, stand.coloredBalls.length - 1);
    final catalogPrice = _catalogColorBallPrice(stand);
    final opening = legacy
        ? catalogPrice
        : _openingColorBallPrice(stand, catalogPrice);
    final growth = balance[BalanceField.colorPriceGrowth];
    // Later purchases keep getting dearer at a slower exponential rate.
    final steps = legacy || purchases <= 10
        ? purchases
        : 10 + .45 * (purchases - 10);
    final price = opening * math.pow(growth, steps);
    return 10 * math.min(_maxCurrency ~/ 10, price).ceil();
  }

  int price(Upgrade upgrade, {FruitStand? stand}) {
    if (upgrade == Upgrade.ball) {
      return _colorBallPrice(stand ?? currentStand);
    }
    if (upgrade == Upgrade.whiteBall) {
      final initial = balance[BalanceField.whitePrice].toInt();
      final multiplier = balance[BalanceField.whitePriceMultiplier];
      final coins =
          initial *
          math.pow(
            multiplier,
            floorWhiteBalls(catalog.floorOf((stand ?? currentStand).art)) - 1,
          );
      // Keep the result in the exact integer range even for long campaigns.
      return math.min(coins * 10, _maxCurrency).round();
    }
    throw ArgumentError.value(upgrade, 'upgrade', 'Not sold separately');
  }

  bool canBuy(Upgrade upgrade, {FruitStand? stand}) =>
      upgrade == Upgrade.ball && coins >= price(upgrade, stand: stand);

  bool buy(Upgrade upgrade, {FruitStand? stand}) {
    final target = stand ?? currentStand;
    if (!canBuy(upgrade, stand: target)) return false;
    coins -= price(upgrade, stand: target);
    if (upgrade == Upgrade.ball) {
      target.coloredBalls.add(ColoredBall(target.art.mainPigment));
      target.valueLevel++;
      target.speedLevel++;
    } else {
      final floor = catalog.floorOf(target.art);
      final count = floorWhiteBalls(floor) + 1;
      _whiteBallsByFloor[floor] = count;
      whiteBalls++;
    }
    return true;
  }

  int bounceReward(FruitStand stand, {int weight = 1}) =>
      math.min(_maxCurrency, rewardAt(stand) * weight.toDouble()).round();

  bool creditBounce(Pigment? pigment, {FruitStand? stand, int weight = 1}) {
    final source = stand ?? currentStand;

    // Acreditar todos los ingresos del rebote.
    final base = bounceReward(source, weight: weight);

    normalIncomeCounter += base / productiveSpeedMultiplier;

    _creditBoostedGold(base);

    // Calcular todos los píxeles generados.
    final pixels = (pigment == null ? 1 : source.pigmentMultiplier) * weight;

    // Producción recurrente.
    if (isArtworkComplete(source.art)) {
      source._produce(pixels);
      return false;
    }

    // Solamente construir el producto correspondiente.
    if (source.art != currentArt) return false;

    _canvasProgress += pixels;

    // Todavía no se completa la primera fruta.
    if (_canvasProgress < source.art.canvasCells) {
      return false;
    }

    // Conservar los píxeles excedentes.
    final overflow = _canvasProgress - source.art.canvasCells;

    // Completar la primera fruta y desbloquear la siguiente.
    final completed = _completeArt();

    // Aplicar los excedentes a la producción recurrente.
    if (completed && overflow > 0) {
      source._produce(overflow);
    }

    return completed;
  }

  int _creditBoostedGold(int base, {int extraMultiplier = 1}) {
    final multiplier = incomeMultiplier * extraMultiplier;
    final amount = base > _maxCurrency ~/ multiplier
        ? _maxCurrency
        : base * multiplier;
    final before = coins;
    _creditGold(amount);
    return coins - before;
  }

  /// Advertising rewards never count as ordinary income or real fruit sales.
  int creditExpressOrder(
    FruitStand stand,
    int quantity, {
    required int multiplier,
  }) {
    if (!_stands.contains(stand) ||
        !isArtworkComplete(stand.art) ||
        quantity < 1) {
      return 0;
    }
    final unit = fruitSalePrice(stand) * 10;
    final base = quantity > _maxCurrency ~/ unit
        ? _maxCurrency
        : quantity * unit;
    return _creditBoostedGold(base, extraMultiplier: multiplier);
  }

  void creditBoostReward(int gold) {
    if (gold > 0) _creditGold(gold.clamp(0, _maxCurrency).toInt());
  }

  void _creditGold(int gold) {
    coins = math.min(_maxCurrency, coins + gold);
    earned = math.min(_maxCurrency, earned + gold);
  }

  bool _completeArt() {
    final art = currentArt;
    if (art == null || _canvasProgress < art.canvasCells) {
      return false;
    }
    _canvasProgress = 0;
    final finished = currentStand;
    _lastCompletion = (
      art: art,
      balls: List<Pigment?>.unmodifiable([
        for (final entry in finished.physicalFleet) entry.ball?.pigment,
      ]),
    );
    finished.stock++;
    _completedArtworkIds.add(art.id);
    _advanceProduct();
    return true;
  }

  void _advanceProduct() {
    final previous = currentStand;
    _currentArt = catalog.nextProduct(
      _completedArtworkIds,
      backgroundReady: backgroundReady,
    );
    if (_currentArt case final next?) {
      final stand = _newStand(next);
      // Freeze the comparison at unlock time; old purchases cannot move it.
      stand._openingReference = _colorBallPrice(previous) ~/ 10;
      _stands.add(stand);
    }
  }

  Map<String, Object> toJson() => {
    'homeConstruction': Map<String, int>.of(_homeConstruction),
    if (communityReservation != null)
      'communityReservation': communityReservation!,
    'coins': coins,
    'earned': earned,
    'levels': {
      for (final upgrade in Upgrade.values)
        if (upgrade != Upgrade.ball && upgrade != Upgrade.whiteBall)
          upgrade.name: level(upgrade),
    },
    'whiteBalls': whiteBalls,
    'floorUpgrades': {
      for (final floor in catalog.floors)
        floor.id: {
          'whiteBalls': floorWhiteBalls(floor),
          'queue': _queueUpgrades[floor] ?? 0,
          'arrival': _arrivalUpgrades[floor] ?? 0,
          'truckArrival': _truckArrivalUpgrades[floor] ?? 0,
          'shipArrival': _shipArrivalUpgrades[floor] ?? 0,
          'extraArrival': {
            for (final k in MarketOrderKind.values.skip(3))
              k.name: extraLevel(floor, k),
          },
        },
    },
    'customerOrders': [
      for (final orders in _customerQueues.values)
        for (final order in orders)
          {'art': order.artId, 'quantity': order.quantity},
    ],
    'wholesaleOrders': [
      for (final orders in _wholesaleOrders.values)
        for (final order in orders)
          {'art': order.artId, 'quantity': order.quantity},
    ],
    'backgroundCells': {
      for (final entry in _backgroundCells.entries) entry.key.id: entry.value,
    },
    'marketTimeline': [
      for (final orders in _marketTimeline.values)
        for (final order in orders)
          {
            'art': order.artId,
            'quantity': order.quantity,
            'kind': order.kind.name,
            'remaining': [
              for (final line in order.remaining)
                {'art': line.artId, 'quantity': line.quantity},
            ],
            'priorityArtId': order.priorityArtId,
            'failedAttempts': order.failedAttempts,
            'payout': order.payout,
          },
    ],
    'lastTruckFruit': {
      for (final entry in _lastTruckFruit.entries) entry.key.id: entry.value,
    },
    'fruitStands': [for (final stand in _stands) stand.toJson()],
    'balance': balance.toJson(),
    'cargoPricingVersion': _cargoPricingVersion,
    'coloredBalls': [
      for (final ball in coloredBalls) {'pigment': ball.pigment.name},
    ],
    'canvasProgress': _canvasProgress,
    'pigments': {
      for (final pigment in availableColors)
        pigment.name: pigmentCount(pigment),
    },
    'completedArtworkIds': _completedArtworkIds.toList(),
    'currentArtworkId': currentArt?.id ?? '',
    'legacyCompletedArt': legacyCompletedArt,
    'classicCompletedArt': classicCompletedArt,
    'language': ?language,
    'appearance': appearance.name,
  };

  factory Progress.fromJson(
    Map<String, dynamic> json, {
    required int version,
    FloorCatalog? catalog,
  }) {
    final campaign = catalog ?? defaultFloorCatalog;
    final rawBalance = json['balance'];
    final savedCargoPricing = json['cargoPricingVersion'];
    final cargoPricingVersion = savedCargoPricing is int
        ? savedCargoPricing
        : 0;
    final legacyTruckStep =
        version == 21 &&
        (rawBalance is! Map ||
            rawBalance['truckIntervalReduction'] == null ||
            rawBalance['truckIntervalReduction'] == 60);
    final balance = version >= 8 && rawBalance is Map<String, dynamic>
        ? GameBalance.fromJson({
            ...rawBalance,
            if (cargoPricingVersion < 3 &&
                rawBalance['truckArrivalUpgradeBase'] == 15000)
              'truckArrivalUpgradeBase':
                  BalanceField.truckArrivalUpgradeBase.initial,
            if (cargoPricingVersion < 3 &&
                rawBalance['shipArrivalUpgradeBase'] == 1500000)
              'shipArrivalUpgradeBase':
                  BalanceField.shipArrivalUpgradeBase.initial,
            if (cargoPricingVersion < 3 && rawBalance['customerInterval'] == 45)
              'customerInterval': BalanceField.customerInterval.initial,
            if (cargoPricingVersion < 3 &&
                rawBalance['customerIntervalReduction'] == 1)
              'customerIntervalReduction':
                  BalanceField.customerIntervalReduction.initial,
            if (cargoPricingVersion < 3 && rawBalance['truckInterval'] == 120)
              'truckInterval': BalanceField.truckInterval.initial,
            if (cargoPricingVersion < 3 &&
                rawBalance['truckIntervalReduction'] == 5)
              'truckIntervalReduction':
                  BalanceField.truckIntervalReduction.initial,
            if (cargoPricingVersion < 1 &&
                rawBalance['truckArrivalUpgradeBase'] == 3000)
              'truckArrivalUpgradeBase':
                  BalanceField.truckArrivalUpgradeBase.initial,
            if (cargoPricingVersion < 2 &&
                rawBalance['shipArrivalUpgradeBase'] == 150000)
              'shipArrivalUpgradeBase':
                  BalanceField.shipArrivalUpgradeBase.initial,
            if (version < 23 && rawBalance['milestoneGoldBonusPercent'] == 0)
              'milestoneGoldBonusPercent':
                  BalanceField.milestoneGoldBonusPercent.initial,
            if (legacyTruckStep)
              'truckIntervalReduction':
                  BalanceField.truckIntervalReduction.initial,
            if (version < 21 && rawBalance['customerRetailMax'] == 10)
              'customerRetailMax': BalanceField.customerRetailMax.initial,
            if (version < 21 && rawBalance['customerWholesaleMax'] == 60)
              'customerWholesaleMax': BalanceField.customerWholesaleMax.initial,
            // The settings screen used to persist these defaults as edits.
            if (version < 10 && rawBalance['speed'] == 0.72)
              'speed': BalanceField.speed.initial,
            if (version < 10 && rawBalance['whitePrice'] == 1000)
              'whitePrice': BalanceField.whitePrice.initial,
            if (version < 11 && rawBalance['speedIncrement'] == 0.01)
              'speedIncrement': BalanceField.speedIncrement.initial,
            if ((version < 13 && rawBalance['colorPrice'] == 9) ||
                (version < 14 && rawBalance['colorPrice'] == 25))
              'colorPrice': BalanceField.colorPrice.initial,
          })
        : const GameBalance.defaults();
    final coins = json['coins'];
    final earned = json['earned'];
    final levels = json['levels'];
    if (coins is! int ||
        earned is! int ||
        coins < 0 ||
        earned < coins ||
        levels is! Map<String, dynamic>) {
      throw const FormatException('Partida inválida');
    }

    int readLevel(Upgrade upgrade) {
      if (upgrade == Upgrade.whiteBall ||
          version >= 3 && upgrade == Upgrade.ball) {
        return 0;
      }
      final level = levels[upgrade.name];
      if (level is int && level >= 0) return level;
      throw const FormatException('Nivel inválido');
    }

    final parsedLevels = Upgrade.values.map(readLevel).toList();
    if (version == 1) {
      return Progress._(
        coins * 10,
        earned * 10,
        parsedLevels,
        [
          for (
            var index = 0;
            index <= parsedLevels[Upgrade.ball.index];
            index++
          )
            ColoredBall(arenaPalette[index % arenaPalette.length]),
        ],
        0,
        {},
        0,
        0,
        null,
        campaign.products.first,
        1,
        balance,
        campaign,
      ).._limitColors();
    }

    final pigments = json['pigments'];
    final completed = version < 9 ? json['completedArt'] : 0;
    if (pigments is! Map<String, dynamic> ||
        completed is! int ||
        completed < 0) {
      throw const FormatException('Colección inválida');
    }

    final legacyCompleted = version < 4
        ? completed
        : json['legacyCompletedArt'];
    final classicCompleted = switch (version) {
      4 => completed,
      >= 5 => json['classicCompletedArt'],
      _ => 0,
    };
    final language = json['language'];
    // Older versions saved the cherry's insertion point as part of their order.
    final cherryPosition = version >= 9
        ? 0
        : version >= 6
        ? json['cherryPosition']
        : version < 5
        ? 1
        : math.min(completed + 1, _originalArtworks.length);
    final whiteBalls = version >= 7 ? json['whiteBalls'] : 1;
    if (legacyCompleted is! int ||
        legacyCompleted < 0 ||
        legacyCompleted > 3 ||
        classicCompleted is! int ||
        classicCompleted < 0 ||
        classicCompleted > 3 ||
        cherryPosition is! int ||
        cherryPosition < 0 ||
        cherryPosition > _originalArtworks.length ||
        whiteBalls is! int ||
        whiteBalls < 1 ||
        (version >= 5 &&
            version < 9 &&
            completed > _originalArtworks.length + (version >= 6 ? 1 : 0)) ||
        (language != null && language != 'en' && language != 'es')) {
      throw const FormatException('Invalid settings');
    }

    final completedIds = <String>{};
    String? savedArtworkId;
    if (version >= 9) {
      final ids = json['completedArtworkIds'];
      final active = json['currentArtworkId'];
      if (ids is! List ||
          ids.any((id) => id is! String || id.isEmpty) ||
          active is! String) {
        throw const FormatException('Invalid artwork progress');
      }
      completedIds.addAll(ids.cast<String>());
      savedArtworkId = active;
    } else {
      final oldOrder = [..._originalArtworks]..insert(cherryPosition, 'cherry');
      final oldIndex = version >= 5 ? completed : 0;
      completedIds.addAll(oldOrder.take(oldIndex));
      savedArtworkId = oldIndex < oldOrder.length ? oldOrder[oldIndex] : null;
    }
    final savedArtwork = campaign.byId[savedArtworkId];
    final savedBackgrounds = json['backgroundCells'];
    final backgrounds = <FloorDefinition, int>{
      for (final floor in campaign.floors)
        if (savedBackgrounds is Map && savedBackgrounds[floor.id] is int)
          floor: (savedBackgrounds[floor.id] as int).clamp(
            0,
            floor.backgroundCells,
          ),
    };
    final currentArtwork =
        savedArtwork != null && !completedIds.contains(savedArtwork.id)
        ? savedArtwork
        : campaign.nextProduct(
            completedIds,
            backgroundReady: (floor) =>
                (backgrounds[floor] ?? 0) >= floor.backgroundCells,
          );
    final colors = currentArtwork?.requirements.keys ?? arenaPalette;
    final knownColors = {
      for (final pigment in Pigment.legacy) pigment.name: pigment,
      for (final pigment in colors) pigment.name: pigment,
    };
    final oldPalette = version < 12 && savedArtworkId == currentArtwork?.id
        ? _oldFruitPalettes[savedArtworkId]
        : null;

    ColoredBall readBall(Object? name, [Map<String, Pigment>? standColors]) {
      final pigment = standColors == null
          ? knownColors[oldPalette?[name]?.id ?? name] ??
                (version >= 9 && name is String ? colors.first : null)
          : standColors[name] ??
                (name is String ? standColors.values.firstOrNull : null);
      if (pigment == null) throw const FormatException('Bola inválida');
      return ColoredBall(pigment);
    }

    final savedStands = <String, FruitStand>{};
    if (version >= 13) {
      final data = json['fruitStands'];
      if (data is! List) throw const FormatException('Puestos inválidos');
      var hasRetiredFrontier = false;
      for (final item in data) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Puesto inválido');
        }
        final art = campaign.byId[item['art']];
        final count = item['whiteBalls'];
        final stock = item['stock'];
        final totalSold = item['totalSold'] ?? 0;
        final speedLevel = item['speedLevel'];
        final valueLevel = item['valueLevel'];
        final productionPixels = item['productionPixels'];
        final openingReference = version >= 15
            ? item['openingReference']
            : null;
        final fleet = item['coloredBalls'];
        if (art == null) {
          if (savedArtworkId != null &&
              savedArtworkId.isNotEmpty &&
              item['art'] == savedArtworkId) {
            hasRetiredFrontier = true;
          }
          continue;
        }
        if (savedStands.containsKey(art.id) ||
            (art != currentArtwork && !completedIds.contains(art.id)) ||
            count is! int ||
            count < 0 ||
            fleet is! List ||
            stock is! int ||
            stock < 0 ||
            totalSold is! int ||
            totalSold < 0 ||
            speedLevel is! int ||
            speedLevel < 0 ||
            valueLevel is! int ||
            valueLevel < 0 ||
            (openingReference != null &&
                (openingReference is! int ||
                    openingReference < 1 ||
                    openingReference > _maxCurrency ~/ 10)) ||
            (productionPixels != null &&
                (productionPixels is! int || productionPixels < 1))) {
          throw const FormatException('Puesto inválido');
        }
        final palette = {
          for (final pigment in art.requirements.keys) pigment.name: pigment,
        };
        savedStands[art.id] = FruitStand(
          art,
          [
            for (final ball in fleet)
              if (ball is Map<String, dynamic>)
                readBall(ball['pigment'], palette)
              else
                throw const FormatException('Bola inválida'),
          ],
          whiteBalls: count,
          // Older saves stored individual bounces instead of whole harvests.
          stock: version >= 16
              ? stock
              : completedIds.contains(art.id)
              ? 1 + stock ~/ artworkBeforeFullCanvas(art).pixelCount
              : 0,
          openingReference: openingReference as int?,
          totalSold: totalSold,
          speedLevel: speedLevel,
          valueLevel: valueLevel,
          productionPixels: productionPixels is int
              ? version < 19
                    ? _rescaleCanvas(productionPixels, art)
                    : math.min(productionPixels, art.canvasCells)
              : null,
        );
      }
      final lastSavedIndex = campaign.products.lastIndexWhere(
        (art) => savedStands.containsKey(art.id),
      );
      for (final (index, art) in campaign.products.indexed) {
        if (savedStands.containsKey(art.id)) continue;
        if (completedIds.contains(art.id)) {
          // A retired floor could leave completion flags for fruits added after
          // the last saved stand. The constructor restores their initial stock.
          if (hasRetiredFrontier &&
              lastSavedIndex >= 0 &&
              index > lastSavedIndex) {
            continue;
          }
          throw const FormatException('Producción incompleta');
        }
        if (art == currentArtwork && savedArtwork == currentArtwork) {
          throw const FormatException('Producción incompleta');
        }
      }
    }

    final List<ColoredBall> balls;
    if (json['ballColors'] case final List colors
        when version == 2 &&
            colors.length == 1 + parsedLevels[Upgrade.ball.index]) {
      balls = [for (final name in colors) readBall(name)];
    } else if (json['coloredBalls'] case final List colored when version >= 3) {
      balls = [
        for (final ball in colored)
          if (ball is Map<String, dynamic>)
            readBall(ball['pigment'])
          else
            throw const FormatException('Bola inválida'),
      ];
    } else {
      throw const FormatException('Bolas inválidas');
    }

    final savedPigments = <String, int>{};
    if (savedArtworkId == currentArtwork?.id) {
      final oldColorsByNewId = {
        if (oldPalette != null)
          for (final entry in oldPalette.entries) entry.value.id: entry,
      };
      for (final pigment in colors) {
        final old = oldColorsByNewId[pigment.name];
        final key = old?.key ?? pigment.name;
        final amount = pigments[key];
        if (amount is int && amount >= 0) {
          savedPigments[pigment.name] = old == null
              ? amount
              : math.min(amount, old.value.pixels) *
                    artworkBeforeFullCanvas(
                      currentArtwork!,
                    ).requirements[pigment]! ~/
                    old.value.pixels;
        } else if (pigments.containsKey(key)) {
          throw const FormatException('Pigmento inválido');
        }
      }
    }

    final restored = Progress._(
      coins,
      earned,
      parsedLevels,
      balls,
      switch (json['canvasProgress']) {
        final int cells
            when version >= 19 && savedArtworkId == currentArtwork?.id =>
          cells.clamp(0, currentArtwork?.canvasCells ?? 0),
        _ when currentArtwork != null => _rescaleCanvas(
          savedPigments.values.fold(0, (sum, count) => sum + count),
          currentArtwork,
        ),
        _ => 0,
      },
      completedIds,
      legacyCompleted,
      classicCompleted,
      language as String?,
      currentArtwork,
      whiteBalls,
      balance,
      campaign,
      savedStands,
      version < 15,
    );
    restored._restoreFloorUpgrades(
      version >= 18 ? json['floorUpgrades'] : null,
      legacyTruckStep: legacyTruckStep,
    );
    restored._backgroundCells.addAll(backgrounds);
    restored._restoreCurrentArt();
    restored.appearance = switch (json['appearance']) {
      'light' => Appearance.light,
      'system' => Appearance.system,
      _ => Appearance.dark,
    };
    if (version >= 17) restored._restoreCustomerQueues(json['customerOrders']);
    if (version >= 20) {
      restored._restoreCustomerQueues(json['wholesaleOrders'], wholesale: true);
    }
    if (json['marketTimeline'] case final List entries when version >= 23) {
      final queues = <FloorDefinition, List<MarketTicket>>{};
      for (final entry in entries) {
        if (entry is! Map) continue;
        final art = campaign.byId[entry['art']];
        final quantity = entry['quantity'];
        final kind = MarketOrderKind.values
            .where((kind) => kind.name == entry['kind'])
            .firstOrNull;
        if (art == null ||
            quantity is! int ||
            quantity < 1 ||
            quantity > 3072000 ||
            kind == null ||
            !restored._stands.any((stand) => stand.art == art)) {
          continue;
        }
        final remaining = <QueuedCustomerOrder>[];
        final seen = <String>{art.id};

        if (entry['remaining'] case final List lines) {
          for (final line in lines) {
            if (line is! Map) continue;

            final product = campaign.byId[line['art']];
            final count = line['quantity'];

            if (product == null ||
                count is! int ||
                count < 1 ||
                count > 3072000 ||
                campaign.floorOf(product) != campaign.floorOf(art) ||
                !restored._stands.any((stand) => stand.art == product) ||
                !seen.add(product.id)) {
              continue;
            }

            remaining.add((artId: product.id, quantity: count));
          }
        }

        final priority = entry['priorityArtId'];
        final attempts = entry['failedAttempts'];
        final payout = entry['payout'];

        queues.putIfAbsent(campaign.floorOf(art), () => []).add((
          artId: art.id,
          quantity: quantity,
          kind: kind,
          remaining: List.unmodifiable(remaining),

          priorityArtId: priority is String && seen.contains(priority)
              ? priority
              : null,

          failedAttempts: attempts is int && attempts >= 0
              ? attempts.clamp(0, remaining.length).toInt()
              : 0,

          payout: payout is int && payout >= 0 ? payout : 0,
        ));
      }
      for (final entry in queues.entries) {
        restored.saveMarketTimeline(entry.key, entry.value);
      }
    }
    if (json['lastTruckFruit'] case final Map ids) {
      for (final floor in campaign.floors) {
        final art = campaign.byId[ids[floor.id]];
        if (art != null && campaign.floorOf(art) == floor) {
          restored.recordTruckFruit(floor, art);
        }
      }
    }
    final reservation = json['communityReservation'];
    if (reservation is Map<String, dynamic>) {
      restored.communityReservation = reservation;
    }
    final construction = json['homeConstruction'];
    if (construction is Map) {
      for (final entry in construction.entries) {
        if (entry.key is String && entry.value is int && entry.value >= 0) {
          restored._homeConstruction[entry.key as String] = entry.value as int;
        }
      }
    }
    return restored;
  }

  void _restoreFloorUpgrades(Object? saved, {required bool legacyTruckStep}) {
    for (final floor in catalog.floors) {
      final stands = _stands.where(
        (stand) => catalog.floorOf(stand.art) == floor,
      );
      final entry = saved is Map ? saved[floor.id] : null;
      final oldExtras = stands.fold(
        0,
        (sum, stand) => sum + math.max(0, stand.whiteBalls - 1),
      );
      final savedWhite = entry is Map ? entry['whiteBalls'] : null;
      final savedQueue = entry is Map ? entry['queue'] : null;
      final savedArrival = entry is Map ? entry['arrival'] : null;
      final extra = entry is Map ? entry['extraArrival'] : null;
      if (extra is Map) {
        for (final k in MarketOrderKind.values.skip(3)) {
          final v = extra[k.name];
          if (v is int && v >= 0) {
            _extraArrival.putIfAbsent(floor, () => {})[k] = v;
          }
        }
      }
      final savedTruckArrival = entry is Map ? entry['truckArrival'] : null;
      final savedShipArrival = entry is Map ? entry['shipArrival'] : null;
      final white = savedWhite is int && savedWhite >= 1
          ? savedWhite
          : oldExtras + 1;
      _whiteBallsByFloor[floor] = white;
      _queueUpgrades[floor] = savedQueue is int && savedQueue >= 0
          ? savedQueue
          : 0;
      _arrivalUpgrades[floor] = savedArrival is int && savedArrival >= 0
          ? savedArrival
          : 0;
      _shipArrivalUpgrades[floor] =
          savedShipArrival is int && savedShipArrival >= 0
          ? savedShipArrival
          : 0;
      final truckLevel = savedTruckArrival is int && savedTruckArrival >= 0
          ? savedTruckArrival
          : 0;
      final startingInterval = balance[BalanceField.truckInterval];
      _truckArrivalUpgrades[floor] = legacyTruckStep
          ? (math.min(startingInterval - 60, truckLevel * 60.0) /
                    balance[BalanceField.truckIntervalReduction])
                .ceil()
          : truckLevel;
      for (final stand in stands) {
        stand.whiteBalls = 0;
      }
    }
    whiteBalls =
        1 + _whiteBallsByFloor.values.fold(0, (sum, count) => sum + count - 1);
  }

  void _restoreCurrentArt() {
    _completeArt();
    _limitColors();
  }

  void _limitColors() {
    for (final stand in _stands) {
      for (final ball in stand.coloredBalls) {
        ball.pigment = stand.art.mainPigment;
      }
    }
  }

  static int _rescaleCanvas(int cells, PixelArt art) {
    final oldCells = artworkBeforeFullCanvas(art).pixelCount;
    return math.min(cells, oldCells) * art.canvasCells ~/ oldCells;
  }
}
