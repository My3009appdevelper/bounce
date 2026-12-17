import 'dart:collection';
import 'dart:math' as math;

import '../../../core/formatting/economy_amount.dart';
import '../catalog/floor_catalog.dart';
import '../../materials/domain/home_material.dart';
import '../game/planting_bed.dart';
import '../../gacha/domain/floor_orbs.dart';
import '../../gacha/domain/gacha.dart';
import '../../missions/domain/mission.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../shop/domain/building_shop_catalog.dart';
import '../../settings/domain/game_balance.dart';
import '../../../shared/artwork/pixel_art.dart';
import 'retired_artworks.dart';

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

const _namedSuffixes = ['', 'k', 'm', 'b', 't', 'qa', 'qi'];

/// Después de los nombres van pares de letras (aa, ab… zz), sin repetir los
/// que ya se usaron.
final _moneySuffixes = <String>[
  ..._namedSuffixes,
  for (var first = 0; first < 26; first++)
    for (var second = 0; second < 26; second++)
      if (String.fromCharCodes([97 + first, 97 + second]) case final pair
          when !_namedSuffixes.contains(pair))
        pair,
];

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

  /// Medio píxel que le sobró al bono de la cosecha (no se guarda).
  int _halfPixel = 0;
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
    // Hitos: 10, 25, 50, 100, 200, 500, 1000 y luego 2500, 5000, 10000…
    var bonus = const [
      10,
      25,
      50,
      100,
      200,
      500,
      1000,
    ].where((goal) => count >= goal).length;
    for (var scale = 1000; scale < count; scale *= 10) {
      bonus += const [
        25,
        50,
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
  bool express,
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

  /// Diamantes (por `HomeMaterial.id`).
  final Map<String, int> _materials = {};

  int material(HomeMaterial material) => _materials[material.id] ?? 0;

  /// Copias compradas de cada construcción de la Tienda (por id de catálogo).
  final Map<String, int> _boughtBuildings = {};

  Map<String, int> get boughtBuildings => Map.unmodifiable(_boughtBuildings);

  int get diamonds => material(HomeMaterial.diamante);

  set diamonds(int value) =>
      _materials[HomeMaterial.diamante.id] = math.max(0, value);

  bool canAfford(ShopBuilding building) => diamonds >= building.cost;

  /// Paga con diamantes y suma una copia. Devuelve `false`, sin cobrar nada,
  /// si no alcanza.
  bool buyBuilding(ShopBuilding building) {
    if (!canAfford(building)) return false;
    _materials[HomeMaterial.diamante.id] = diamonds - building.cost;
    _boughtBuildings[building.assetId] =
        (_boughtBuildings[building.assetId] ?? 0) + 1;
    return true;
  }

  /// Segundos que le faltan a cada mascota u objeto de Home para dejar listo su
  /// siguiente material. Se guardan para que cerrar el juego no reinicie la
  /// cuenta.
  final Map<String, double> _materialTimers = {};

  double? materialTimer(String sourceId) => _materialTimers[sourceId];

  void setMaterialTimer(String sourceId, double? seconds) {
    if (seconds == null) {
      _materialTimers.remove(sourceId);
    } else {
      _materialTimers[sourceId] = seconds;
    }
  }

  void removeMaterialTimersWhere(bool Function(String sourceId) test) =>
      _materialTimers.removeWhere((id, _) => test(id));

  /// Material que cada mascota (por id) tiene listo para recoger en Home.
  final Map<String, PendingMaterial> _pendingMaterials = {};

  Map<String, PendingMaterial> get pendingMaterials =>
      Map.unmodifiable(_pendingMaterials);

  PendingMaterial? pendingMaterial(String petId) => _pendingMaterials[petId];

  void setPendingMaterial(String petId, PendingMaterial? pending) {
    if (pending == null) {
      _pendingMaterials.remove(petId);
    } else {
      _pendingMaterials[petId] = pending;
    }
  }

  void addMaterial(HomeMaterial material, int amount) {
    if (amount <= 0) return;
    _materials[material.id] = this.material(material) + amount;
  }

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

  /// Tope tranquilo: se alcanza con unas 360 compras y cuida el teléfono.
  static const maxSpeed = 2.0;
  static const _cargoPricingVersion = 6;
  static const _maxMarketOrderQuantity = 9007199254740991;
  static const _maxOpeningMultiplier = 12;
  final FloorCatalog catalog;
  int _balanceRevision = 0;

  // Currency uses exact integer tenths. Saves store these values as strings.
  int incomeMultiplier = 1;
  double productiveSpeedMultiplier = 1;

  /// Estado guardado de los boosts (`BoostManager.toJson`). Es local del
  /// dispositivo: no forma parte del guardado en la nube.
  Map<String, Object>? boostState;

  /// Última vez que se jugó, para las ganancias sin estar.
  int? lastSeenMs;

  /// Misiones reclamadas en cada piso (van en orden).
  final missionClaims = <String, int>{};

  /// Boletos de gacha guardados.
  int gachaTickets = 0;

  /// Pedazos juntados de cada mascota (por id), de los boletos.
  final petShards = <String, int>{};

  /// Veces que se ha sacado el orbe de cada piso.
  final floorOrbs = <String, int>{};

  /// Lo juntado por cada piso mientras se estaba fuera para la siguiente
  /// unidad extra de su lluvia, en centésimas.
  final orbCharge = <String, int>{};

  /// El azar de los milagros.
  math.Random orbLuck = math.Random();

  /// Segundos de juego, para saber cuándo llueve.
  double orbClock = 0;

  /// Lo que los orbes han hecho y el edificio todavía no ha dibujado.
  final orbEvents = <OrbEvent>[];
  static const _maxOrbEvents = 24;

  /// Los píxeles sueltos (menos de uno) que un orbe le debe a cada parcela.
  final _orbDrops = <FruitStand, double>{};

  ({OrbEffect effect, int percent})? _orbOf(FloorDefinition floor) {
    final copies = floorOrbs[floor.id] ?? 0;
    final orb = floorOrbById(floor.id);
    if (copies == 0 || orb == null) return null;
    return (
      effect: orb.effectKind,
      percent: OrbBalance.extraPercent(OrbBalance.tierFor(copies)),
    );
  }

  bool isRaining(FloorDefinition floor) {
    final orb = _orbOf(floor);
    return orb != null &&
        orb.effect == OrbEffect.rain &&
        orbClock % OrbBalance.rainCycle >=
            OrbBalance.rainCycle * (100 - orb.percent) / 100;
  }

  /// Produce [pixels] en el puesto, con lo que añade el orbe de su piso.
  void _produceAt(FruitStand stand, int pixels, {bool away = false}) {
    final before = stand.stock;
    stand._produce(pixels);
    _orbHarvest(stand, stand.stock - before, away: away);
  }

  void _orbHarvest(FruitStand stand, int harvests, {bool away = false}) {
    if (harvests <= 0) return;
    final floor = catalog.floorOf(stand.art);
    final orb = _orbOf(floor);
    if (orb == null) return;
    switch (orb.effect) {
      case OrbEffect.rain:
        // Estando fuera no hay reloj que mirar: cuenta el promedio.
        if (away) {
          final charge = (orbCharge[floor.id] ?? 0) + harvests * orb.percent;
          stand.stock += charge ~/ 100;
          orbCharge[floor.id] = charge % 100;
        } else if (isRaining(floor)) {
          stand.stock += harvests;
          _emit(OrbEvent(orb.effect, floor.id, stand.art.id), away);
        }
      case OrbEffect.sprout:
      case OrbEffect.irrigation:
        _spread(stand, harvests, orb, away);
      case OrbEffect.miracle:
        _miracle(stand, harvests, orb.percent, away);
    }
  }

  /// Brote y riego adelantan una parte q de lo que costó cada cosecha. Como lo
  /// adelantado vuelve a cosechar, con q = p / (1 + p) el total es p de más.
  void _spread(
    FruitStand source,
    int harvests,
    ({OrbEffect effect, int percent}) orb,
    bool away,
  ) {
    final share = orb.percent / (100 + orb.percent);
    var pending = {source: harvests};
    while (pending.isNotEmpty) {
      final next = <FruitStand, int>{};
      for (final MapEntry(key: from, value: count) in pending.entries) {
        var targets = orb.effect == OrbEffect.irrigation
            ? _neighbors(from)
            : const <FruitStand>[];
        if (targets.isEmpty) targets = [from];
        final each = share * from.art.canvasCells * count / targets.length;
        for (final target in targets) {
          final drops = (_orbDrops[target] ?? 0) + each;
          final pixels = drops.floor();
          _orbDrops[target] = drops - pixels;
          if (pixels == 0) continue;
          final before = target.stock;
          target._produce(pixels);
          final more = target.stock - before;
          if (more > 0) next[target] = (next[target] ?? 0) + more;
        }
        _emit(
          OrbEvent(orb.effect, catalog.floorOf(from.art).id, from.art.id, [
            for (final target in targets) target.art.id,
          ]),
          away,
        );
      }
      pending = next;
    }
  }

  /// La probabilidad pesa el tamaño de la parcela frente a todo el piso: así
  /// las chicas, que cosechan más seguido, no disparan más de la cuenta.
  void _miracle(FruitStand source, int harvests, int percent, bool away) {
    final floor = catalog.floorOf(source.art);
    final plots = [
      for (final stand in _stands)
        if (catalog.floorOf(stand.art) == floor && isArtworkComplete(stand.art))
          stand,
    ];
    final cells = plots.fold(0, (sum, stand) => sum + stand.art.canvasCells);
    if (cells == 0) return;
    final chance = percent / 100 * source.art.canvasCells / cells;
    var miracles = 0;
    for (var i = 0; i < harvests; i++) {
      if (orbLuck.nextDouble() < chance) miracles++;
    }
    if (miracles == 0) return;
    for (final stand in plots) {
      stand.stock += miracles;
    }
    _emit(OrbEvent(OrbEffect.miracle, floor.id, source.art.id), away);
  }

  /// Las parcelas completas pegadas a la de [source], arriba, abajo o al lado.
  List<FruitStand> _neighbors(FruitStand source) {
    final floor = catalog.floorOf(source.art);
    final plot = catalog.plotOf(source.art);
    bool touches(BedPlot other) =>
        (other.row - plot.row).abs() + (other.column - plot.column).abs() == 1;
    return [
      for (final stand in _stands)
        if (catalog.floorOf(stand.art) == floor &&
            isArtworkComplete(stand.art) &&
            touches(catalog.plotOf(stand.art)))
          stand,
    ];
  }

  void _emit(OrbEvent event, bool away) {
    if (away) return;
    if (orbEvents.length >= _maxOrbEvents) orbEvents.removeAt(0);
    orbEvents.add(event);
  }

  /// Boletos de frutas ya gastados.
  int fruitTicketsUsed = 0;

  /// Cosechas nuevas hechas.
  int harvests = 0;

  /// El bono en medios puntos. Cada piso abierto encima lo triplica; las
  /// cosechas que ya no abren piso suman medio a lo que se tenga.
  int _harvestHalves(FloorDefinition floor, int count) {
    final open = catalog.floors
        .where((other) => other.requiredHarvests <= count)
        .length;
    final int extra = math.max(0, count - (open - 1));
    var halves = 2 + extra;
    for (var i = catalog.floors.indexOf(floor); i < open - 1; i++) {
      halves *= 3;
    }
    return halves;
  }

  /// Por cuánto se multiplican el oro y los píxeles de [floor], hoy o tras
  /// [count] cosechas. El piso más nuevo no tiene bono.
  double harvestMultiplier(FloorDefinition floor, {int? count}) =>
      _harvestHalves(floor, count ?? harvests) / 2;

  /// El piso más alto que ya se puede alcanzar.
  FloorDefinition get topFloor =>
      catalog.floors.lastWhere((floor) => floor.requiredHarvests <= harvests);

  BigInt _withHarvestBonus(BigInt gold, FruitStand stand) =>
      gold *
      BigInt.from(_harvestHalves(catalog.floorOf(stand.art), harvests)) ~/
      BigInt.two;

  int _harvestPixels(FruitStand stand, int pixels) {
    final halves =
        pixels * _harvestHalves(catalog.floorOf(stand.art), harvests) +
        stand._halfPixel;
    stand._halfPixel = halves % 2;
    return halves ~/ 2;
  }

  /// Si [floor] ya se recorrió antes de la última cosecha.
  bool isReplay(FloorDefinition floor) =>
      catalog.floors.indexOf(floor) < harvests;

  /// Las misiones que tocan hoy en [floor].
  List<Mission> missionsAt(FloorDefinition floor) {
    final missions = missionsFor(floor.id);
    if (missions.isEmpty || harvests == 0) return missions;
    return isReplay(floor) ? replayMissions : missions;
  }

  /// Se puede al reclamar todas las misiones del piso más alto.
  bool canStartNewHarvest(FloorDefinition floor) =>
      floor == topFloor &&
      missionsAt(floor).isNotEmpty &&
      currentMission(floor) == null;

  /// Nueva cosecha: la fábrica vuelve a empezar (oro, bolas, frutas, clientes,
  /// vehículos y misiones) y queda un bono. Lo de mascotas y Home no se toca.
  bool startNewHarvest(FloorDefinition floor) {
    if (!canStartNewHarvest(floor)) return false;
    // Las bolas especiales se quedan.
    for (final art in artworks) {
      final units = _currentUnits(art);
      if (units > 0) specialUnits[art.id] = (specialUnits[art.id] ?? 0) + units;
    }
    // Los boletos de frutas sin usar se guardan antes de borrar las frutas.
    gachaTickets += fruitTickets;
    fruitTicketsUsed = 0;
    harvests++;

    coins = 0;
    normalIncomeCounter = BigInt.zero;
    missionClaims.clear();
    _levels.fillRange(0, _levels.length, 0);
    _completedArtworkIds.clear();
    _backgroundCells.clear();
    _canvasProgress = 0;
    _lastCompletion = null;
    _currentArt = artworks.first;
    _stands
      ..clear()
      ..add(_newStand(artworks.first));
    _queueUpgrades.clear();
    _arrivalLevel = 0;
    _fleet.clear();
    _customerQueues.clear();
    _wholesaleOrders.clear();
    _marketTimeline.clear();
    _lastTruckFruit.clear();
    return true;
  }

  /// Bolas especiales ganadas en cosechas anteriores, por producto.
  final specialUnits = <String, int>{};

  /// Las de ahora: la de haber completado [art] y las de comprar muchas bolas.
  int _currentUnits(PixelArt art) {
    var units = isArtworkComplete(art) ? 1 : 0;
    for (final stand in _stands) {
      if (stand.art == art) units += stand.fleet.specialTiers;
    }
    return units;
  }

  /// Todas las de [art]: con ellas se arma su nivel.
  int specialUnitsOf(PixelArt art) =>
      (specialUnits[art.id] ?? 0) + _currentUnits(art);

  int missionsClaimed(FloorDefinition floor) => missionClaims[floor.id] ?? 0;

  /// La misión que toca, o `null` si ya no quedan.
  Mission? currentMission(FloorDefinition floor) {
    final missions = missionsAt(floor);
    final claimed = missionsClaimed(floor);
    return claimed < missions.length ? missions[claimed] : null;
  }

  /// Cuánto lleva el jugador de lo que pide [mission].
  int missionValue(FloorDefinition floor, Mission mission) {
    final stands = _stands.where(
      (stand) => catalog.floorOf(stand.art) == floor,
    );
    int fruits() => floor.products.where(isArtworkComplete).length;
    return switch (mission.goal) {
      MissionGoal.fruits => fruits(),
      MissionGoal.sold => stands.fold(0, (sum, s) => sum + s.totalSold),
      MissionGoal.balls => stands.fold(0, (sum, s) => sum + s.ballCount),
      MissionGoal.fruitBalls => stands.fold(
        0,
        (best, s) => math.max(best, s.ballCount),
      ),
      MissionGoal.pets => homePets.where(ownsPet).length,
    };
  }

  /// Oro que da hoy [mission]; las monedas se guardan en décimas.
  BigInt missionGold(FloorDefinition floor, Mission mission) {
    if (!mission.scaledGold) return BigInt.from(mission.gold * 10);
    return price(
          Upgrade.ball,
          stand: _stands.lastWhere(
            (stand) => catalog.floorOf(stand.art) == floor,
            orElse: () => currentStand,
          ),
        ) *
        BigInt.from(missionGoldBalls);
  }

  /// Lo que da hoy un globito de oro: la bola más barata que se puede comprar.
  BigInt get bubbleGold => _stands
      .map((stand) => price(Upgrade.ball, stand: stand))
      .reduce((a, b) => a < b ? a : b);

  void collectBubbleGold() => _creditGold(bubbleGold);

  /// Cobra la misión actual si está cumplida.
  bool claimMission(FloorDefinition floor) {
    final mission = currentMission(floor);
    if (mission == null || missionValue(floor, mission) < mission.target) {
      return false;
    }
    if (mission.givesGold) _creditGold(missionGold(floor, mission));
    if (mission.diamonds > 0) {
      addMaterial(HomeMaterial.diamante, mission.diamonds);
    }
    if (mission.building case final id?) {
      _boughtBuildings[id] = (_boughtBuildings[id] ?? 0) + 1;
    }
    if (mission.ticket) gachaTickets++;
    missionClaims[floor.id] = missionsClaimed(floor) + 1;
    return true;
  }

  /// Número (desde 1) de la misión que falta reclamar para poder comprar por
  /// primera vez [kind], o `null` si no hay candado. Lo ya comprado se queda.
  /// La flota es de todo el edificio: mandan las misiones de la Frutería.
  int? missionLocking(FloorDefinition floor, MarketOrderKind kind) {
    if (marketUnlocked(floor, kind)) return null;
    final first = catalog.floors.first;
    final index = missionsAt(first).indexWhere((m) => m.unlocks == kind);
    return index < 0 || missionsClaimed(first) > index ? null : index + 1;
  }

  /// Cosechas que hay que haber hecho para comprar cada vehículo; los que no
  /// salen aquí se pueden comprar desde el principio.
  static const vehicleHarvests = {
    MarketOrderKind.ship: 1,
    MarketOrderKind.train: 3,
    MarketOrderKind.plane: 4,
    MarketOrderKind.cruise: 6,
    MarketOrderKind.rocket: 7,
    MarketOrderKind.spaceship: 8,
  };

  /// La cosecha que falta para poder comprar por primera vez [kind], o `null`.
  int? harvestLocking(MarketOrderKind kind) {
    final needed = vehicleHarvests[kind] ?? 0;
    return harvests >= needed || marketUnlocked(catalog.floors.first, kind)
        ? null
        : needed;
  }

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

  /// Nivel de la llegada de clientes. Se compra una vez para todo el edificio.
  var _arrivalLevel = 0;

  /// Nivel de cada vehículo. Se compran una vez y sirven en todos los pisos.
  final _fleet = <MarketOrderKind, int>{};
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
      return _withHarvestBonus(stand._rewardCache!, stand);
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
    return _withHarvestBonus(reward, stand);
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
            express: false,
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
            express: false,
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
      extraLevel(floor, MarketOrderKind.truck) > 0;

  bool shipArrivalUnlocked(FloorDefinition floor) =>
      extraLevel(floor, MarketOrderKind.ship) > 0;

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
    final level = _arrivalLevel + (next ? 1 : 0);
    return math.max(
      2,
      balance[BalanceField.customerInterval] -
          balance[BalanceField.customerIntervalReduction] * level,
    );
  }

  /// Como la flota: un precio para todo el edificio, el de la planta baja.
  BigInt arrivalUpgradePrice(FloorDefinition floor) => _floorUpgradePrice(
    catalog.floors.first,
    balance.money(BalanceField.customerArrivalUpgradeBase),
    balance[BalanceField.customerArrivalUpgradeGrowth],
    _arrivalLevel,
  );

  BigInt _floorUpgradePrice(
    FloorDefinition floor,
    DecimalRatio base,
    double growth,
    int level,
  ) =>
      (base *
              DecimalRatio.power(growth, level.toDouble()) *
              // Lo mismo que sube la ganancia hasta el primer producto.
              DecimalRatio.power(
                balance[BalanceField.productRewardGrowth],
                catalog.tierOf(floor.products.first).toDouble(),
              ))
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
    _arrivalLevel++;
    return true;
  }

  double truckArrivalSeconds(FloorDefinition floor, {bool next = false}) {
    final level = extraLevel(floor, MarketOrderKind.truck) + (next ? 1 : 0);
    return math.max(
      5,
      balance[BalanceField.truckInterval] -
          balance[BalanceField.truckIntervalReduction] * level,
    );
  }

  /// El precio de la flota es uno para todo el edificio: el de la planta baja.
  BigInt _fleetPrice(MarketOrderKind kind, DecimalRatio base, double growth) =>
      _floorUpgradePrice(
        catalog.floors.first,
        base,
        growth,
        extraLevel(catalog.floors.first, kind),
      );

  BigInt truckArrivalUpgradePrice(FloorDefinition floor) => _fleetPrice(
    MarketOrderKind.truck,
    balance.money(BalanceField.truckArrivalUpgradeBase),
    balance[BalanceField.truckArrivalUpgradeGrowth],
  );

  bool canUpgradeTruckArrival(FloorDefinition floor) =>
      catalog.floors.take(arenaLevel).contains(floor) &&
      missionLocking(floor, MarketOrderKind.truck) == null &&
      (!truckArrivalUnlocked(floor) ||
          truckArrivalSeconds(floor) >
              truckArrivalSeconds(floor, next: true)) &&
      coins >= truckArrivalUpgradePrice(floor);

  bool upgradeTruckArrival(FloorDefinition floor) {
    if (!canUpgradeTruckArrival(floor)) return false;
    coins -= truckArrivalUpgradePrice(floor);
    _raise(MarketOrderKind.truck);
    return true;
  }

  void _raise(MarketOrderKind kind) =>
      _fleet.update(kind, (level) => level + 1, ifAbsent: () => 1);

  double shipArrivalSeconds(FloorDefinition floor, {bool next = false}) =>
      math.max(
        15,
        balance[BalanceField.shipInterval] -
            balance[BalanceField.shipIntervalReduction] *
                (extraLevel(floor, MarketOrderKind.ship) + (next ? 1 : 0)),
      );

  BigInt shipArrivalUpgradePrice(FloorDefinition floor) => _fleetPrice(
    MarketOrderKind.ship,
    balance.money(BalanceField.shipArrivalUpgradeBase),
    balance[BalanceField.shipArrivalUpgradeGrowth],
  );

  bool canUpgradeShipArrival(FloorDefinition floor) =>
      truckArrivalUnlocked(floor) &&
      catalog.floors.take(arenaLevel).contains(floor) &&
      missionLocking(floor, MarketOrderKind.ship) == null &&
      harvestLocking(MarketOrderKind.ship) == null &&
      (!shipArrivalUnlocked(floor) ||
          shipArrivalSeconds(floor) > shipArrivalSeconds(floor, next: true)) &&
      coins >= shipArrivalUpgradePrice(floor);

  bool upgradeShipArrival(FloorDefinition floor) {
    if (!canUpgradeShipArrival(floor)) return false;
    coins -= shipArrivalUpgradePrice(floor);
    _raise(MarketOrderKind.ship);
    return true;
  }

  /// Nivel del vehículo [kind]; el mismo en cualquier piso.
  int extraLevel(FloorDefinition floor, MarketOrderKind kind) =>
      _fleet[kind] ?? 0;
  bool marketUnlocked(FloorDefinition floor, MarketOrderKind kind) =>
      switch (kind) {
        MarketOrderKind.retail => true,
        MarketOrderKind.truck => truckArrivalUnlocked(floor),
        MarketOrderKind.ship => shipArrivalUnlocked(floor),
        _ => extraLevel(floor, kind) > 0,
      };

  /// Si [kind] ya se compró o ya se puede comprar. Los que esperan una misión,
  /// un Florecer o el vehículo anterior todavía no se enseñan.
  bool marketOnSale(FloorDefinition floor, MarketOrderKind kind) =>
      kind == MarketOrderKind.retail ||
      marketUnlocked(floor, kind) ||
      (missionLocking(floor, kind) == null &&
          harvestLocking(kind) == null &&
          marketUnlocked(floor, MarketOrderKind.values[kind.index - 1]));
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
    return _fleetPrice(
      kind,
      base,
      balance[BalanceField.advancedUpgradePriceGrowth],
    );
  }

  bool canUpgradeExtra(FloorDefinition floor, MarketOrderKind kind) =>
      catalog.floors.take(arenaLevel).contains(floor) &&
      marketUnlocked(floor, MarketOrderKind.values[kind.index - 1]) &&
      missionLocking(floor, kind) == null &&
      harvestLocking(kind) == null &&
      (!marketUnlocked(floor, kind) ||
          extraSeconds(floor, kind) > extraSeconds(floor, kind, next: true)) &&
      coins >= extraPrice(floor, kind);
  bool upgradeExtra(FloorDefinition floor, MarketOrderKind kind) {
    if (!canUpgradeExtra(floor, kind)) return false;
    coins -= extraPrice(floor, kind);
    _raise(kind);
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

  /// Igual que [buy] para una bola, pero con el precio ya calculado por quien
  /// llama (calcularlo es caro). [cost] debe ser `price(Upgrade.ball)`.
  bool buyBallPaying(FruitStand stand, BigInt cost) {
    if (coins < cost) return false;
    coins -= cost;
    stand.coloredBalls.add(ColoredBall(stand.art.mainPigment));
    stand.valueLevel++;
    stand.speedLevel++;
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
    final pixels = _harvestPixels(source, source.pigmentMultiplier * weight);

    // Producción recurrente.
    if (isArtworkComplete(source.art)) {
      _produceAt(source, pixels);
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
      _produceAt(source, overflow);
    }

    return completed;
  }

  /// Rebotes de un puesto mientras el jugador no estaba: oro y frutas sin
  /// ningún boost. [bounces] ya viene multiplicado por el peso de cada bola. Si
  /// la fruta nueva se termina, la siguiente no avanza.
  ({BigInt gold, int harvested, String? completedArtId}) creditAwayBounces(
    FruitStand stand,
    int bounces,
  ) {
    if (bounces <= 0 || !_stands.contains(stand)) {
      return (gold: BigInt.zero, harvested: 0, completedArtId: null);
    }
    final gold = rewardAt(stand) * BigInt.from(bounces);
    _creditGold(gold);
    final pixels = _harvestPixels(stand, stand.pigmentMultiplier * bounces);
    // El riego y el milagro dejan unidades también en otras parcelas.
    int totalStock() => _stands.fold(0, (sum, other) => sum + other.stock);
    final stockBefore = totalStock();
    String? completedArtId;
    if (isArtworkComplete(stand.art)) {
      _produceAt(stand, pixels, away: true);
    } else if (stand.art == currentArt) {
      _canvasProgress += pixels;
      if (_canvasProgress >= stand.art.canvasCells) {
        final overflow = _canvasProgress - stand.art.canvasCells;
        _canvasProgress = stand.art.canvasCells;
        if (_completeArt()) {
          completedArtId = stand.art.id;
          if (overflow > 0) _produceAt(stand, overflow, away: true);
        }
      }
    }
    return (
      gold: gold,
      harvested: totalStock() - stockBefore,
      completedArtId: completedArtId,
    );
  }

  /// Venta a clientes que llegaron mientras el jugador no estaba: el mismo
  /// precio de siempre, sin boosts.
  BigInt sellFruitAway(FruitStand stand, int quantity) {
    if (!_stands.contains(stand) ||
        !isArtworkComplete(stand.art) ||
        quantity < 1 ||
        quantity > stand.stock) {
      return BigInt.zero;
    }
    final gold =
        fruitSalePrice(stand) * BigInt.from(10) * BigInt.from(quantity);
    stand.stock -= quantity;
    stand.totalSold += quantity;
    _creditGold(gold);
    return gold;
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
    _orbHarvest(finished, 1);
    _advanceProduct();
    return true;
  }

  void _advanceProduct() {
    final previous = currentStand;
    _currentArt = catalog.nextProduct(
      _completedArtworkIds,
      backgroundReady: backgroundReady,
      harvests: harvests,
    );
    if (_currentArt case final next?) {
      final stand = _newStand(next);
      // Freeze the comparison at unlock time; old purchases cannot move it.
      stand._openingReference = _colorBallPrice(previous) ~/ BigInt.from(10);
      _stands.add(stand);
    }
  }

  Map<String, Object> toJson() => {
    'lastSeenMs': ?lastSeenMs,
    if (missionClaims.isNotEmpty)
      'missionClaims': Map<String, int>.of(missionClaims),
    if (gachaTickets > 0) 'gachaTickets': gachaTickets,
    if (harvests > 0) 'harvests': harvests,
    if (specialUnits.isNotEmpty)
      'specialUnits': Map<String, int>.of(specialUnits),
    if (petShards.isNotEmpty) 'petShards': Map<String, int>.of(petShards),
    if (floorOrbs.isNotEmpty) 'floorOrbs': Map<String, int>.of(floorOrbs),
    if (orbCharge.isNotEmpty) 'orbCharge': Map<String, int>.of(orbCharge),
    if (fruitTicketsUsed > 0) 'fruitTicketsUsed': fruitTicketsUsed,
    'homeConstruction': Map<String, int>.of(_homeConstruction),
    'homeObjectConstruction': Map<String, int>.of(_homeObjectConstruction),
    if (_materials.isNotEmpty) 'materials': Map<String, int>.of(_materials),
    if (_boughtBuildings.isNotEmpty)
      'boughtBuildings': Map<String, int>.of(_boughtBuildings),
    if (_materialTimers.isNotEmpty)
      'materialTimers': {
        for (final entry in _materialTimers.entries)
          entry.key: (entry.value * 10).round() / 10,
      },
    if (_pendingMaterials.isNotEmpty)
      'pendingMaterials': {
        for (final entry in _pendingMaterials.entries)
          entry.key: {
            'material': entry.value.material.id,
            'amount': entry.value.amount,
          },
      },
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
          // Lo del edificio se escribe en cada piso: mismo formato de siempre.
          'arrival': _arrivalLevel,
          'truckArrival': _fleet[MarketOrderKind.truck] ?? 0,
          'shipArrival': _fleet[MarketOrderKind.ship] ?? 0,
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
      for (final MapEntry(key: floor, value: orders) in _marketTimeline.entries)
        for (final order in orders)
          {
            'floor': floor.id,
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
            if (order.express) 'express': true,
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
    'boosts': ?boostState,
  };

  factory Progress.fromJson(
    Map<String, dynamic> json, {
    required int version,
    FloorCatalog? catalog,
  }) {
    json = renameRetiredArtworks(json) as Map<String, dynamic>;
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
            // Los precios de la flota de todo el edificio.
            for (final (field, old) in const [
              (BalanceField.shipArrivalUpgradeBase, 100000),
              (BalanceField.trainUpgradePriceBase, 100000000),
              (BalanceField.cruiseUpgradePriceBase, 1000000000000),
              (BalanceField.rocketUpgradePriceBase, 10000000000000),
              (BalanceField.spaceshipUpgradePriceBase, 100000000000000),
            ])
              if (cargoPricingVersion < 6 &&
                  num.tryParse('${rawBalance[field.name]}') == old)
                field.name: field.initial,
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
            // El edificio creció más despacio a partir de la versión 5.
            if (cargoPricingVersion < 5)
              for (final (field, old) in const [
                (BalanceField.productPriceGrowth, 1.6),
                (BalanceField.productRewardGrowth, 1.4),
                (BalanceField.colorPriceGrowth, 1.2),
                (BalanceField.milestoneGoldBonusPercent, 30),
                (BalanceField.openingPremiumGoldPercent, 50),
                (BalanceField.fruitSaleMultiplier, 20),
                (BalanceField.fruitSaleMilestoneStep, 10),
              ])
                if (rawBalance[field.name] == old) field.name: field.initial,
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
    final savedHarvests = switch (json['harvests']) {
      final int count when count > 0 => count,
      _ => 0,
    };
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
            harvests: savedHarvests,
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
    restored.harvests = savedHarvests;
    restored._restoreFloorUpgrades(
      version >= 18 ? json['floorUpgrades'] : null,
      legacyTruckStep: legacyTruckStep,
    );
    restored._backgroundCells.addAll(backgrounds);
    restored._restoreCurrentArt();
    if (json['boosts'] case final Map<dynamic, dynamic> boosts) {
      restored.boostState = Map<String, Object>.from(
        boosts.map((key, value) => MapEntry('$key', value as Object)),
      );
    }
    restored.appearance = switch (json['appearance']) {
      'light' => Appearance.light,
      'system' => Appearance.system,
      _ => Appearance.dark,
    };
    // Las filas sueltas son de partidas sin línea de tiempo: con ella, sobran.
    final hasTimeline =
        version >= 23 &&
        json['marketTimeline'] is List &&
        (json['marketTimeline'] as List).isNotEmpty;
    if (version >= 17 && !hasTimeline) {
      restored._restoreCustomerQueues(json['customerOrders']);
    }
    if (version >= 20 && !hasTimeline) {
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

        final floor =
            campaign.floors
                .where((floor) => floor.id == entry['floor'])
                .firstOrNull ??
            campaign.floorOf(art);
        queues.putIfAbsent(floor, () => []).add((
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
          express: entry['express'] == true && kind != MarketOrderKind.retail,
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
    if (json['lastSeenMs'] case final int seen when seen >= 0) {
      restored.lastSeenMs = seen;
    }
    if (json['missionClaims'] case final Map claims) {
      for (final entry in claims.entries) {
        if (entry.key case final String id) {
          if (entry.value case final int count when count > 0) {
            restored.missionClaims[id] = count;
          }
        }
      }
    }
    if (json['gachaTickets'] case final int tickets when tickets > 0) {
      restored.gachaTickets = tickets;
    }
    if (json['petShards'] case final Map shards) {
      for (final entry in shards.entries) {
        if (entry.key case final String id) {
          if (entry.value case final int count when count > 0) {
            restored.petShards[id] = count;
          }
        }
      }
    }
    if (json['floorOrbs'] case final Map orbs) {
      for (final entry in orbs.entries) {
        if (entry.key case final String id) {
          if (entry.value case final int count when count > 0) {
            restored.floorOrbs[id] = count;
          }
        }
      }
    }
    if (json['orbCharge'] case final Map charges) {
      for (final entry in charges.entries) {
        if (entry.key case final String id) {
          if (entry.value case final int charge when charge > 0) {
            restored.orbCharge[id] = charge;
          }
        }
      }
    }
    if (json['specialUnits'] case final Map units) {
      for (final entry in units.entries) {
        if (entry.key case final String id) {
          if (entry.value case final int count when count > 0) {
            restored.specialUnits[id] = count;
          }
        }
      }
    } else {
      // Partidas cosechadas antes de que las bolas se guardaran: se reponen
      // las de cada piso ya recorrido.
      for (final (index, floor) in restored.catalog.floors.indexed) {
        if (index >= restored.harvests) break;
        for (final art in floor.products) {
          restored.specialUnits[art.id] = restored.harvests - index;
        }
      }
    }
    if (json['fruitTicketsUsed'] case final int used when used > 0) {
      restored.fruitTicketsUsed = used;
    }
    final materials = json['materials'];
    if (materials is Map) {
      for (final entry in materials.entries) {
        final material = entry.key is String
            ? HomeMaterial.byId(entry.key as String)
            : null;
        if (material != null && entry.value is int && entry.value >= 0) {
          restored._materials[material.id] = entry.value as int;
        }
      }
      var old = 0;
      for (final id in HomeMaterial.oldIds) {
        if (materials[id] case final int amount when amount > 0) old += amount;
      }
      restored.addMaterial(HomeMaterial.diamante, old);
    }
    final boughtBuildings = json['boughtBuildings'];
    if (boughtBuildings is Map) {
      for (final entry in boughtBuildings.entries) {
        final count = entry.value;
        if (entry.key is String && count is int && count > 0) {
          restored._boughtBuildings[entry.key as String] = count;
        }
      }
    }
    final materialTimers = json['materialTimers'];
    if (materialTimers is Map) {
      for (final entry in materialTimers.entries) {
        final seconds = entry.value;
        if (entry.key is String &&
            seconds is num &&
            seconds.isFinite &&
            seconds >= 0) {
          restored._materialTimers[entry.key as String] = seconds.toDouble();
        }
      }
    }
    final pendingMaterials = json['pendingMaterials'];
    if (pendingMaterials is Map) {
      for (final entry in pendingMaterials.entries) {
        final value = entry.value;
        if (entry.key is! String || value is! Map) continue;
        final material = value['material'] is String
            ? HomeMaterial.byId(value['material'] as String)
            : null;
        final amount = value['amount'];
        if (material != null && amount is int && amount > 0) {
          restored._pendingMaterials[entry.key as String] = PendingMaterial(
            material,
            amount,
          );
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
          if (v is int) _keepHighest(k, v);
        }
      }
      final savedTruckArrival = entry is Map ? entry['truckArrival'] : null;
      final savedShipArrival = entry is Map ? entry['shipArrival'] : null;
      _queueUpgrades[floor] = savedQueue is int && savedQueue >= 0
          ? savedQueue
          : 0;
      // Una partida vieja tenía uno por piso: queda el más alto.
      if (savedArrival is int && savedArrival > _arrivalLevel) {
        _arrivalLevel = savedArrival;
      }
      if (savedShipArrival is int) {
        _keepHighest(MarketOrderKind.ship, savedShipArrival);
      }
      final truckLevel = savedTruckArrival is int && savedTruckArrival >= 0
          ? savedTruckArrival
          : 0;
      final startingInterval = balance[BalanceField.truckInterval];
      _keepHighest(
        MarketOrderKind.truck,
        legacyTruckStep
            ? (math.min(startingInterval - 60, truckLevel * 60.0) /
                      balance[BalanceField.truckIntervalReduction])
                  .ceil()
            : truckLevel,
      );
    }
  }

  void _keepHighest(MarketOrderKind kind, int level) {
    if (level > (_fleet[kind] ?? 0)) _fleet[kind] = level;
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
