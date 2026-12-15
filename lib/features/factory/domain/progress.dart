import 'dart:collection';
import 'dart:math' as math;

import '../../../core/formatting/economy_amount.dart';
import '../catalog/floor_catalog.dart';
import '../../settings/domain/game_balance.dart';
import '../../../shared/artwork/pixel_art.dart';

enum Upgrade {
  ball,
  // Preserve the saved names and ordering used by older progress files.
  speed,
  value,
}

enum Appearance { system, light, dark }

final _thousandsSeparator = RegExp(r'\B(?=(\d{3})+(?!\d))');

String formatWholeNumber(Object value) =>
    value.toString().replaceAll(_thousandsSeparator, ',');

const _moneySuffixes = ['', 'k', 'm', 'b', 't', 'qa', 'qi'];

String formatCompactMoney(Object wholeCoins) {
  final value = requireGameAmount(wholeCoins);
  var amount = value.abs();
  var group = 0;
  var decimal = 0;
  while (amount >= BigInt.from(1000) && group < _moneySuffixes.length - 1) {
    decimal = (amount.remainder(BigInt.from(1000)) ~/ BigInt.from(100)).toInt();
    amount ~/= BigInt.from(1000);
    group++;
  }
  if (amount >= BigInt.from(1000)) return _formatScientific(value);
  final fraction = decimal == 0 ? '' : '.$decimal';
  final sign = value.isNegative ? '-' : '';
  return '$sign$amount$fraction${_moneySuffixes[group]}';
}

String _formatScientific(BigInt value) {
  final digits = value.abs().toString();
  final significant = digits.length > 3 ? digits.substring(0, 3) : digits;
  final fraction = significant.length == 1
      ? ''
      : '.${significant.substring(1)}'.replaceFirst(RegExp(r'\.?0+$'), '');
  final sign = value.isNegative ? '-' : '';
  return '$sign${significant[0]}$fraction'
      'e${digits.length - 1}';
}

String formatCoins(Object tenths) =>
    formatCompactMoney(requireGameAmount(tenths) ~/ BigInt.from(10));

/// Formats a price compactly without hiding the fractional part of a suffix.
/// Rounding up ensures the displayed amount never understates the cost.
String formatCoinsForPrice(Object tenths, {int decimalPlaces = 3}) {
  if (decimalPlaces < 0 || decimalPlaces > 6) {
    throw RangeError.range(decimalPlaces, 0, 6, 'decimalPlaces');
  }
  final coins = requireGameAmount(tenths) ~/ BigInt.from(10);
  final amount = coins.abs();
  if (amount < BigInt.from(1000)) return formatWholeNumber(coins);

  var group = 0;
  var divisor = BigInt.one;
  while (amount >= divisor * BigInt.from(1000) &&
      group < _moneySuffixes.length - 1) {
    divisor *= BigInt.from(1000);
    group++;
  }
  if (amount >= divisor * BigInt.from(1000)) return _formatScientific(coins);

  final precision = BigInt.from(10).pow(decimalPlaces);
  final scaled = (amount * precision + divisor - BigInt.one) ~/ divisor;
  final whole = scaled ~/ precision;
  final fraction = decimalPlaces == 0
      ? ''
      : (scaled % precision)
            .toString()
            .padLeft(decimalPlaces, '0')
            .replaceFirst(RegExp(r'0+$'), '');
  final decimal = fraction.isEmpty ? '' : '.$fraction';
  final sign = coins.isNegative ? '-' : '';
  return '$sign$whole$decimal${_moneySuffixes[group]}';
}

String formatRewardCoins(BigInt tenths) {
  final whole = tenths ~/ BigInt.from(10);
  if (whole.abs() >= BigInt.from(1000)) return formatCompactMoney(whole);
  final fraction = tenths.remainder(BigInt.from(10)).abs();
  return '$whole.$fraction';
}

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
    this.stock = 0,
    this.totalSold = 0,
    this.speedLevel = 0,
    this.valueLevel = 0,
    int? productionPixels,
    BigInt? openingReference,
  }) : _productionPixels = productionPixels,
       _openingReference = openingReference;

  final PixelArt art;
  final List<ColoredBall> coloredBalls;
  int stock;
  int totalSold;
  bool get truckMarketUnlocked => totalSold >= 30;
  bool get shipMarketUnlocked => totalSold >= 100;
  int speedLevel;
  int valueLevel;
  int? _productionPixels;
  BigInt? _openingReference;
  int _milestonePurchaseCount = -1;
  int _pigmentMultiplier = 1;
  int _catalogPriceRevision = -1;
  DecimalRatio? _catalogPriceCache;
  int _rewardRevision = -1;
  int _rewardValueLevel = -1;
  int _rewardPigmentMultiplier = -1;
  BigInt? _rewardOpeningReference;
  BigInt? _rewardCache;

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

  Iterable<({ColoredBall ball, int weight})> get physicalFleet sync* {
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
    'stock': stock,
    'totalSold': totalSold,
    'speedLevel': speedLevel,
    'valueLevel': valueLevel,
    'productionPixels': ?_productionPixels,
    'openingReference': ?_openingReference?.toString(),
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
  BigInt payout,
});

const maxWholesaleTrucks = 4;
const maxWholesaleShips = 4;
const maxRetailCustomers = 4;

class Progress {
  static const homeLandProgressVersion = 2;

  // Legacy data from saves created before community construction used pets.
  // CommunityInventory clears it after the next successful player-state sync.
  final List<Map<String, dynamic>> communityReservations = [];
  final Set<String> communityUnlockedArtworkIds = <String>{};
  String? communityPetStateUserId;
  List<Map<String, dynamic>> communityPetAssignments = [];

  bool isCommunityArtworkUnlocked(String artworkId) =>
      communityUnlockedArtworkIds.contains(artworkId);

  bool unlockCommunityArtwork(String artworkId) {
    if (artworkId.isEmpty) return false;
    return communityUnlockedArtworkIds.add(artworkId);
  }

  final Map<String, int> _homeConstruction = {};
  final Map<String, int> _homeObjectConstruction = {};

  int homeConstruction(String id) => _homeConstruction[id] ?? 0;

  int homeObjectConstruction(String assetId) =>
      _homeObjectConstruction[assetId] ?? 0;

  void creditHomeConstruction(String id, int value, int total) {
    if (value <= 0 || total <= 0) return;
    _homeConstruction[id] = homeConstruction(id) + value;
  }

  void creditHomeObjectConstruction(String assetId, int value, int total) {
    if (value <= 0 || total <= 0) return;
    final current = homeObjectConstruction(assetId);
    if (current >= total) return;
    _homeObjectConstruction[assetId] = math.min(total, current + value).toInt();
  }

  Progress({
    GameBalance balance = const GameBalance.defaults(),
    FloorCatalog? catalog,
  }) : catalog = catalog ?? defaultFloorCatalog,
       _balance = balance,
       _levels = List.filled(Upgrade.values.length, 0),
       _canvasProgress = 0,
       _completedArtworkIds = {},
       _currentArt = (catalog ?? defaultFloorCatalog).products.first {
    _stands.add(_newStand(_currentArt!));
  }

  Progress._(
    Object coins,
    Object earned,
    this._levels,
    List<ColoredBall> balls,
    this._canvasProgress,
    this._completedArtworkIds,
    this.legacyCompletedArt,
    this.classicCompletedArt,
    this.language,
    this._currentArt,
    this._balance,
    this.catalog, [
    Map<String, FruitStand> savedStands = const {},
    bool restoreLegacyPrices = false,
  ]) {
    this.coins = coins;
    this.earned = earned;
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
                    speedLevel: _levels[Upgrade.speed.index],
                    valueLevel: _levels[Upgrade.value.index],
                  )
                : _newStand(art));
        if (_stands.isNotEmpty &&
            ((saved == null && (art == frontier || !restoreLegacyPrices)) ||
                (art == frontier && restoreLegacyPrices))) {
          final previous = _stands.last;
          stand._openingReference ??=
              _colorBallPrice(previous, legacy: restoreLegacyPrices) ~/
              BigInt.from(10);
        }
        if (saved == null && isArtworkComplete(art)) stand.stock = 1;
        _stands.add(stand);
      }
    }
  }

  static const maxSpeed = 20.0;
  static const _cargoPricingVersion = 4;
  static const _maxMarketOrderQuantity = 9007199254740991;
  static const _maxOpeningMultiplier = 12;
  final FloorCatalog catalog;
  int _balanceRevision = 0;

  // Currency uses exact integer tenths. Saves store these values as strings.
  int incomeMultiplier = 1;
  double productiveSpeedMultiplier = 1;
  BigInt normalIncomeCounter = BigInt.zero;

  BigInt _coins = BigInt.zero;
  BigInt get coins => _coins;
  set coins(Object value) => _coins = requireGameAmount(value);

  int? _homeLandExpansionLevel;
  int get homeLandExpansionLevel => _homeLandExpansionLevel ?? 0;
  bool get hasHomeLandProgress => _homeLandExpansionLevel != null;
  int? _homeLandExpansionPurchaseCount;
  int get homeLandExpansionPurchaseCount =>
      _homeLandExpansionPurchaseCount ?? 0;
  int _homeLandProgressVersion = 0;
  bool get needsHomeLandProgressMigration =>
      hasHomeLandProgress && _homeLandProgressVersion < homeLandProgressVersion;

  BigInt get nextHomeLandExpansionPrice {
    final base = _balance.money(BalanceField.homeLandExpansionPriceBase);
    final growth = _balance[BalanceField.homeLandExpansionPriceGrowth];
    return (base *
                DecimalRatio.power(
                  growth,
                  homeLandExpansionPurchaseCount.toDouble(),
                ))
            .toBigInt(AmountRounding.ceil) *
        BigInt.from(10);
  }

  void initializeHomeLandProgress(int level) {
    if (_homeLandExpansionLevel != null) return;
    _homeLandExpansionLevel = math.max(0, level);
    _homeLandExpansionPurchaseCount = 0;
    _homeLandProgressVersion = homeLandProgressVersion;
  }

  void migrateHomeLandProgress({
    required int level,
    required int purchasedExpansionCount,
  }) {
    _homeLandExpansionLevel = math.max(0, level);
    _homeLandExpansionPurchaseCount = math.max(0, purchasedExpansionCount);
    _homeLandProgressVersion = homeLandProgressVersion;
  }

  bool buyHomeLandExpansion({required int maxLevel}) {
    if (homeLandExpansionLevel >= maxLevel) return false;
    final price = nextHomeLandExpansionPrice;
    if (coins < price) return false;
    coins -= price;
    _homeLandExpansionLevel = homeLandExpansionLevel + 1;
    _homeLandExpansionPurchaseCount = homeLandExpansionPurchaseCount + 1;
    _homeLandProgressVersion = homeLandProgressVersion;
    return true;
  }

  BigInt _earned = BigInt.zero;
  BigInt get earned => _earned;
  set earned(Object value) => _earned = requireGameAmount(value);
  int legacyCompletedArt = 0;
  int classicCompletedArt = 0;
  String? language;
  Appearance appearance = Appearance.dark;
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
      FruitStand(art, [ColoredBall(art.mainPigment)]);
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

  bool creditBackgroundBounce(FloorDefinition floor, {required int weight}) {
    if (backgroundReady(floor)) return false;
    _backgroundCells[floor] = math.min(
      floor.backgroundCells,
      paintedBackgroundCells(floor) + weight,
    );
    if (backgroundReady(floor) && _currentArt == null) _advanceProduct();
    return true;
  }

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

  BigInt get reward => rewardAt(currentStand);
  BigInt rewardAt(FruitStand stand) {
    final pigmentMultiplier = stand.pigmentMultiplier;
    final openingReference = stand._openingReference;
    if (stand._rewardCache != null &&
        stand._rewardRevision == _balanceRevision &&
        stand._rewardValueLevel == stand.valueLevel &&
        stand._rewardPigmentMultiplier == pigmentMultiplier &&
        stand._rewardOpeningReference == openingReference) {
      return stand._rewardCache!;
    }

    // Keep small purchase increments until the payout is converted to tenths.
    final base =
        balance.money(BalanceField.reward) +
        balance.money(BalanceField.rewardIncrease) *
            DecimalRatio.fromBigInt(BigInt.from(stand.valueLevel));
    final multiplier = DecimalRatio.power(
      balance[BalanceField.productRewardGrowth],
      catalog.tierOf(stand.art).toDouble(),
    );
    final catalogPrice = _catalogColorBallPrice(stand);
    final openingRatio =
        _openingColorBallPrice(stand, catalogPrice) / catalogPrice;
    final openingPremium =
        DecimalRatio.one +
        (openingRatio - DecimalRatio.one) *
            DecimalRatio.fromNum(
              balance[BalanceField.openingPremiumGoldPercent],
            ) /
            DecimalRatio.fromBigInt(BigInt.from(100));
    final milestone =
        DecimalRatio.one +
        DecimalRatio.fromBigInt(BigInt.from(pigmentMultiplier - 1)) *
            DecimalRatio.fromNum(
              balance[BalanceField.milestoneGoldBonusPercent],
            ) /
            DecimalRatio.fromBigInt(BigInt.from(100));
    final reward =
        (base *
                multiplier *
                openingPremium *
                milestone *
                DecimalRatio.fromBigInt(BigInt.from(10)))
            .toBigInt(AmountRounding.nearest);
    stand
      .._rewardRevision = _balanceRevision
      .._rewardValueLevel = stand.valueLevel
      .._rewardPigmentMultiplier = pigmentMultiplier
      .._rewardOpeningReference = openingReference
      .._rewardCache = reward;
    return reward;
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
            payout: BigInt.zero,
          ),
        for (final order in customerOrdersAt(floor))
          (
            artId: order.artId,
            quantity: order.quantity,
            kind: MarketOrderKind.retail,
            remaining: const <QueuedCustomerOrder>[],
            priorityArtId: null,
            failedAttempts: 0,
            payout: BigInt.zero,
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
          quantity > _maxMarketOrderQuantity ||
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
  DecimalRatio saleMultiplierAt(FruitStand stand) =>
      DecimalRatio.fromNum(balance[BalanceField.fruitSaleMultiplier]) +
      DecimalRatio.fromBigInt(BigInt.from(stand.pigmentMultiplier - 1)) *
          DecimalRatio.fromNum(balance[BalanceField.fruitSaleMilestoneStep]);

  BigInt fruitSalePrice(FruitStand stand) =>
      (DecimalRatio.fromBigInt(rewardAt(stand)) *
              saleMultiplierAt(stand) /
              DecimalRatio.fromBigInt(BigInt.from(10)))
          .toBigInt(AmountRounding.ceil);

  /// Exchanges whole harvested fruits for gold in a single state transition.
  BigInt sellFruit(FruitStand stand, int quantity) {
    if (!_stands.contains(stand) ||
        !isArtworkComplete(stand.art) ||
        quantity < 1 ||
        quantity > stand.stock) {
      return BigInt.zero;
    }

    final unitPrice = fruitSalePrice(stand) * BigInt.from(10);
    final gold = unitPrice * BigInt.from(quantity);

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
  int queueCapacity(FloorDefinition floor) => maxRetailCustomers;

  BigInt queueUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    DecimalRatio.fromBigInt(BigInt.from(100000)),
    1.15,
    _queueUpgrades[floor] ?? 0,
  );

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

  BigInt arrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance.money(BalanceField.customerArrivalUpgradeBase),
    balance[BalanceField.customerArrivalUpgradeGrowth],
    _arrivalUpgrades[floor] ?? 0,
  );

  BigInt _floorUpgradePrice(
    FloorDefinition floor,
    DecimalRatio base,
    double growth,
    int level,
  ) =>
      (base *
              DecimalRatio.power(growth, level.toDouble()) *
              DecimalRatio.power(2.2, catalog.floors.indexOf(floor).toDouble()))
          .toBigInt(AmountRounding.nearest) *
      BigInt.from(10);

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

  BigInt truckArrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance.money(BalanceField.truckArrivalUpgradeBase),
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

  BigInt shipArrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    floor,
    balance.money(BalanceField.shipArrivalUpgradeBase),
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
  }) {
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
      _ => 15.0,
    };
    final base = switch (kind) {
      MarketOrderKind.train => balance[BalanceField.advancedTrainInterval],
      MarketOrderKind.plane => balance[BalanceField.advancedPlaneInterval],
      MarketOrderKind.cruise => balance[BalanceField.advancedCruiseInterval],
      MarketOrderKind.rocket => balance[BalanceField.advancedRocketInterval],
      MarketOrderKind.spaceship =>
        balance[BalanceField.advancedSpaceshipInterval],
      _ => 240.0 + 120.0 * (kind.index - 3),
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
      _ => balance[BalanceField.advancedMinimumInterval],
    };
    final level = extraLevel(floor, kind) + (next ? 1 : 0);
    return math
        .max(minimum, base - reduction * math.max(0, level - 1))
        .toDouble();
  }

  BigInt extraPrice(FloorDefinition floor, MarketOrderKind kind) {
    final base = switch (kind) {
      MarketOrderKind.train => balance.money(
        BalanceField.trainUpgradePriceBase,
      ),
      MarketOrderKind.plane => balance.money(
        BalanceField.planeUpgradePriceBase,
      ),
      MarketOrderKind.cruise => balance.money(
        BalanceField.cruiseUpgradePriceBase,
      ),
      MarketOrderKind.rocket => balance.money(
        BalanceField.rocketUpgradePriceBase,
      ),
      MarketOrderKind.spaceship => balance.money(
        BalanceField.spaceshipUpgradePriceBase,
      ),
      _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
    };
    return _floorUpgradePrice(
      floor,
      base,
      balance[BalanceField.advancedUpgradePriceGrowth],
      extraLevel(floor, kind),
    );
  }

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

  void applyBalance(GameBalance updated) {
    _balance = updated;
    _balanceRevision++;
  }

  DecimalRatio _catalogColorBallPrice(FruitStand stand) {
    if (stand._catalogPriceCache != null &&
        stand._catalogPriceRevision == _balanceRevision) {
      return stand._catalogPriceCache!;
    }
    final price =
        balance.money(BalanceField.colorPrice) *
        DecimalRatio.power(
          balance[BalanceField.productPriceGrowth],
          catalog.tierOf(stand.art).toDouble(),
        );
    stand
      .._catalogPriceRevision = _balanceRevision
      .._catalogPriceCache = price;
    return price;
  }

  // Preserve the configured opening premium while keeping it as a ratio.
  DecimalRatio _openingColorBallPrice(
    FruitStand stand,
    DecimalRatio catalogPrice,
  ) {
    final reference = stand._openingReference;
    if (reference == null) return catalogPrice;
    final saved = DecimalRatio.fromBigInt(reference);
    if (saved.compareTo(catalogPrice) <= 0) return catalogPrice;
    final maximum =
        catalogPrice *
        DecimalRatio.fromBigInt(BigInt.from(_maxOpeningMultiplier));
    return saved.compareTo(maximum) >= 0 ? maximum : saved;
  }

  BigInt _colorBallPrice(FruitStand stand, {bool legacy = false}) {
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
    final price = opening * DecimalRatio.power(growth, steps.toDouble());
    return price.toBigInt(AmountRounding.ceil) * BigInt.from(10);
  }

  BigInt price(Upgrade upgrade, {FruitStand? stand}) {
    if (upgrade == Upgrade.ball) {
      return _colorBallPrice(stand ?? currentStand);
    }
    throw ArgumentError.value(upgrade, 'upgrade', 'Not sold separately');
  }

  bool canBuy(Upgrade upgrade, {FruitStand? stand}) =>
      upgrade == Upgrade.ball && coins >= price(upgrade, stand: stand);

  bool buy(Upgrade upgrade, {FruitStand? stand}) {
    final target = stand ?? currentStand;
    if (upgrade != Upgrade.ball || !canBuy(upgrade, stand: target)) {
      return false;
    }
    coins -= price(upgrade, stand: target);
    target.coloredBalls.add(ColoredBall(target.art.mainPigment));
    target.valueLevel++;
    target.speedLevel++;
    return true;
  }

  BigInt bounceReward(FruitStand stand, {int weight = 1}) =>
      rewardAt(stand) * BigInt.from(weight);

  bool creditBounce(Pigment pigment, {FruitStand? stand, int weight = 1}) {
    final source = stand ?? currentStand;

    // Acreditar todos los ingresos del rebote.
    final base = bounceReward(source, weight: weight);

    normalIncomeCounter += DecimalRatio.fromBigInt(base)
        .divideBy(DecimalRatio.fromNum(productiveSpeedMultiplier))
        .toBigInt(AmountRounding.nearest);

    _creditBoostedGold(base);

    // Calcular todos los píxeles generados.
    final pixels = source.pigmentMultiplier * weight;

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

  BigInt _creditBoostedGold(BigInt base, {int extraMultiplier = 1}) {
    final multiplier = incomeMultiplier * extraMultiplier;
    final amount = base * BigInt.from(multiplier);
    final before = coins;
    _creditGold(amount);
    return coins - before;
  }

  /// Advertising rewards never count as ordinary income or real fruit sales.
  BigInt creditExpressOrder(
    FruitStand stand,
    int quantity, {
    required int multiplier,
  }) {
    if (!_stands.contains(stand) ||
        !isArtworkComplete(stand.art) ||
        quantity < 1) {
      return BigInt.zero;
    }
    final unit = fruitSalePrice(stand) * BigInt.from(10);
    final base = BigInt.from(quantity) * unit;
    return _creditBoostedGold(base, extraMultiplier: multiplier);
  }

  void creditBoostReward(Object gold) {
    final amount = parseGameAmount(gold);
    if (amount != null && amount > BigInt.zero) _creditGold(amount);
  }

  void _creditGold(BigInt gold) {
    if (gold <= BigInt.zero) return;
    coins += gold;
    earned += gold;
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
        for (final entry in finished.physicalFleet) entry.ball.pigment,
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
      stand._openingReference = _colorBallPrice(previous) ~/ BigInt.from(10);
      _stands.add(stand);
    }
  }

  Map<String, Object> toJson() => {
    'homeConstruction': Map<String, int>.of(_homeConstruction),
    'homeObjectConstruction': Map<String, int>.of(_homeObjectConstruction),
    ...?(_homeLandExpansionLevel == null
        ? null
        : {
            'homeLandExpansionLevel': _homeLandExpansionLevel!,
            'homeLandExpansionPurchaseCount': homeLandExpansionPurchaseCount,
            'homeLandProgressVersion': homeLandProgressVersion,
          }),
    if (communityReservations.isNotEmpty)
      'communityReservations': [
        for (final reservation in communityReservations)
          Map<String, dynamic>.from(reservation),
      ],
    if (communityUnlockedArtworkIds.isNotEmpty)
      'communityUnlockedArtworkIds': communityUnlockedArtworkIds.toList(),
    if (communityPetStateUserId case final userId?)
      'communityPetState': {
        'user_id': userId,
        'pet_assignments': [
          for (final assignment in communityPetAssignments)
            Map<String, dynamic>.from(assignment),
        ],
      },
    'coins': coins.toString(),
    'earned': earned.toString(),
    'levels': {
      for (final upgrade in Upgrade.values)
        if (upgrade != Upgrade.ball) upgrade.name: level(upgrade),
    },
    'floorUpgrades': {
      for (final floor in catalog.floors)
        floor.id: {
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
            'payout': order.payout.toString(),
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
            if (cargoPricingVersion < 4 &&
                rawBalance['shipArrivalUpgradeBase'] == 25000)
              'shipArrivalUpgradeBase':
                  BalanceField.shipArrivalUpgradeBase.initial,
            if (cargoPricingVersion < 4 &&
                rawBalance['trainUpgradePriceBase'] == 1000000)
              'trainUpgradePriceBase':
                  BalanceField.trainUpgradePriceBase.initial,
            if (cargoPricingVersion < 4 &&
                rawBalance['planeUpgradePriceBase'] == 100000000)
              'planeUpgradePriceBase':
                  BalanceField.planeUpgradePriceBase.initial,
            if (cargoPricingVersion < 4 &&
                rawBalance['cruiseUpgradePriceBase'] == 10000000000)
              'cruiseUpgradePriceBase':
                  BalanceField.cruiseUpgradePriceBase.initial,
            if (cargoPricingVersion < 4 &&
                rawBalance['rocketUpgradePriceBase'] == 100000000000)
              'rocketUpgradePriceBase':
                  BalanceField.rocketUpgradePriceBase.initial,
            if (cargoPricingVersion < 4 &&
                rawBalance['spaceshipUpgradePriceBase'] == 1000000000000)
              'spaceshipUpgradePriceBase':
                  BalanceField.spaceshipUpgradePriceBase.initial,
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
            if (version < 11 && rawBalance['speedIncrement'] == 0.01)
              'speedIncrement': BalanceField.speedIncrement.initial,
            if ((version < 13 && rawBalance['colorPrice'] == 9) ||
                (version < 14 && rawBalance['colorPrice'] == 25))
              'colorPrice': BalanceField.colorPrice.initial,
          })
        : const GameBalance.defaults();
    final coins = parseGameAmount(json['coins']);
    final earned = parseGameAmount(json['earned']);
    final levels = json['levels'];
    if (coins == null ||
        earned == null ||
        coins < BigInt.zero ||
        earned < coins ||
        levels is! Map<String, dynamic>) {
      throw const FormatException('Partida inválida');
    }

    int readLevel(Upgrade upgrade) {
      if (version >= 3 && upgrade == Upgrade.ball) {
        return 0;
      }
      final level = levels[upgrade.name];
      if (level is int && level >= 0) return level;
      throw const FormatException('Nivel inválido');
    }

    final parsedLevels = Upgrade.values.map(readLevel).toList();
    if (version == 1) {
      return Progress._(
        coins * BigInt.from(10),
        earned * BigInt.from(10),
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
    if (legacyCompleted is! int ||
        legacyCompleted < 0 ||
        legacyCompleted > 3 ||
        classicCompleted is! int ||
        classicCompleted < 0 ||
        classicCompleted > 3 ||
        cherryPosition is! int ||
        cherryPosition < 0 ||
        cherryPosition > _originalArtworks.length ||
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
        final stock = item['stock'];
        final totalSold = item['totalSold'] ?? 0;
        final speedLevel = item['speedLevel'];
        final valueLevel = item['valueLevel'];
        final productionPixels = item['productionPixels'];
        final rawOpeningReference = version >= 15
            ? item['openingReference']
            : null;
        final openingReference = rawOpeningReference == null
            ? null
            : parseGameAmount(rawOpeningReference);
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
            fleet is! List ||
            stock is! int ||
            stock < 0 ||
            totalSold is! int ||
            totalSold < 0 ||
            speedLevel is! int ||
            speedLevel < 0 ||
            valueLevel is! int ||
            valueLevel < 0 ||
            (rawOpeningReference != null &&
                (openingReference == null || openingReference < BigInt.one)) ||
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
          // Older saves stored individual bounces instead of whole harvests.
          stock: version >= 16
              ? stock
              : completedIds.contains(art.id)
              ? 1 + stock ~/ artworkBeforeFullCanvas(art).pixelCount
              : 0,
          openingReference: openingReference,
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
            quantity > _maxMarketOrderQuantity ||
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
                count > _maxMarketOrderQuantity ||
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
        final savedPayout = parseGameAmount(entry['payout']);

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

          payout: savedPayout != null && savedPayout >= BigInt.zero
              ? savedPayout
              : BigInt.zero,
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
    final reservations = json['communityReservations'];
    if (reservations is List) {
      for (final reservation in reservations) {
        if (reservation is Map) {
          restored.communityReservations.add(
            Map<String, dynamic>.from(reservation),
          );
        }
      }
    } else if (json['communityReservation'] is Map) {
      // Migrate the previous single-reservation save format in memory.
      restored.communityReservations.add(
        Map<String, dynamic>.from(json['communityReservation'] as Map),
      );
    }
    final unlocked = json['communityUnlockedArtworkIds'];
    if (unlocked is List) {
      for (final artworkId in unlocked) {
        if (artworkId is String && artworkId.isNotEmpty) {
          restored.communityUnlockedArtworkIds.add(artworkId);
        }
      }
    }
    final communityPets = json['communityPetState'];
    if (communityPets is Map &&
        communityPets['user_id'] is String &&
        (communityPets['user_id'] as String).isNotEmpty &&
        communityPets['pet_assignments'] is List &&
        (communityPets['pet_assignments'] as List).every(
          (assignment) => assignment is Map,
        )) {
      restored.communityPetStateUserId = communityPets['user_id'] as String;
      restored.communityPetAssignments = [
        for (final Map assignment in communityPets['pet_assignments'] as List)
          Map<String, dynamic>.from(assignment),
      ];
    }
    final construction = json['homeConstruction'];
    if (construction is Map) {
      for (final entry in construction.entries) {
        if (entry.key is String && entry.value is int && entry.value >= 0) {
          restored._homeConstruction[entry.key as String] = entry.value as int;
        }
      }
    }
    final objectConstruction = json['homeObjectConstruction'];
    if (objectConstruction is Map) {
      for (final entry in objectConstruction.entries) {
        if (entry.key is String && entry.value is int && entry.value >= 0) {
          restored._homeObjectConstruction[entry.key as String] =
              entry.value as int;
        }
      }
    }
    final homeLandLevel = json['homeLandExpansionLevel'];
    if (homeLandLevel is int && homeLandLevel >= 0) {
      restored._homeLandExpansionLevel = homeLandLevel;
      final homeLandVersion = json['homeLandProgressVersion'];
      restored._homeLandProgressVersion =
          homeLandVersion is int && homeLandVersion >= 0 ? homeLandVersion : 1;
      final purchaseCount = json['homeLandExpansionPurchaseCount'];
      restored._homeLandExpansionPurchaseCount =
          purchaseCount is int && purchaseCount >= 0
          ? purchaseCount
          : homeLandLevel.clamp(0, 4).toInt();
    }
    return restored;
  }

  void _restoreFloorUpgrades(Object? saved, {required bool legacyTruckStep}) {
    for (final floor in catalog.floors) {
      final entry = saved is Map ? saved[floor.id] : null;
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
    }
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
