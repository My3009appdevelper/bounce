import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'arena_simulation.dart';
import 'ball_painter.dart';
import '../../home/domain/home_simulation.dart';
import '../../away/domain/away_clock.dart';
import '../../away/domain/away_progress.dart';
import '../../boosts/domain/boost_balance.dart';
import '../../boosts/domain/boost_manager.dart';
import '../../../core/formatting/economy_amount.dart';
import 'bancal_layout.dart';
import 'orb_effects.dart';
import '../../market/domain/customer_market.dart';
import '../../../core/theme/bounce_theme.dart';
import '../catalog/floor_catalog.dart';
import '../../floors/game_floor_catalog.dart';
import '../../settings/domain/game_balance.dart';
import 'planting_bed.dart';
import '../domain/progress.dart';

class FactoryGame extends FlameGame {
  FactoryGame(Progress progress, {required this.onEconomyChanged})
    : _simulation = ArenaSimulation(progress) {
    // The screen coordinates lifecycle, dialogs and the balance editor.
    pauseWhenBackgrounded = false;
    selectedStand = progress.currentStand;
  }

  static const _productionWindow = 10.0;
  static const _economyRefreshInterval = .20;

  final ArenaSimulation _simulation;
  late final home = HomeSimulation(progress);
  late final _market = CustomerMarket(
    progress,
    harvestsPerMinute: _simulation.harvestsPerMinute,
  );

  /// Se restaura del guardado y se vuelve a escribir en [Progress.boostState]
  /// al menos una vez por segundo y en cada cambio de oferta.
  late final boosts = BoostManager.fromJson(progress.boostState);
  double _boostRefresh = 0;
  bool _rushEligible = false;
  double _nextRushCheck = 0;
  void claimBoost(BoostKind kind) {
    if (!boosts.isOffered(kind)) return;
    progress.creditBoostReward(boosts.claim(kind));
    _applyBoosts();
    progress.boostState = boosts.toJson();
    onEconomyChanged();
  }

  void prepareFirstArrival(FloorDefinition floor, MarketOrderKind kind) {
    _market.prepareFirstArrival(floor, kind);
    _arrivalClock.value++;
  }

  void dismissPetBoost() {
    boosts.dismissPetOffer();
    progress.boostState = boosts.toJson();
    onEconomyChanged();
  }

  void dismissBoost() {
    boosts.dismiss();
    progress.boostState = boosts.toJson();
    onEconomyChanged();
  }

  /// Compradores especiales (pedido exprés) que esperan ahora mismo, en todos
  /// los pisos desbloqueados.
  List<CustomerOrder> expressOrders() => [
    for (final floor in progress.catalog.floors.take(progress.arenaLevel))
      for (final order in _market.ordersAt(floor))
        if (order.canExpress) order,
  ];

  /// Compra una mejora del mercado y prepara lo que desbloquea (primera
  /// llegada de un vehículo nuevo). Devuelve si se compró.
  bool applyMarketUpgrade(
    FloorDefinition floor,
    bool Function(FloorDefinition) buy,
  ) {
    final previous = {
      for (final kind in MarketOrderKind.values.skip(3))
        kind: progress.marketUnlocked(floor, kind),
    };
    final hadTrucks = progress.truckArrivalUnlocked(floor);
    final hadShips = progress.shipArrivalUnlocked(floor);
    if (!buy(floor)) return false;
    for (final entry in previous.entries) {
      if (!entry.value && progress.marketUnlocked(floor, entry.key)) {
        prepareFirstArrival(floor, entry.key);
      }
    }
    if (!hadTrucks && progress.truckArrivalUnlocked(floor)) {
      prepareFirstArrival(floor, MarketOrderKind.truck);
    }
    if (!hadShips && progress.shipArrivalUnlocked(floor)) {
      prepareFirstArrival(floor, MarketOrderKind.ship);
    }
    return true;
  }

  void claimExpress(CustomerOrder order) {
    if (_market.claimExpress(order)) {
      customerRevision++;
      _arrivalClock.value++;
      onEconomyChanged();
    }
  }

  void _applyBoosts() {
    progress.incomeMultiplier = boosts.goldMultiplier;
    progress.productiveSpeedMultiplier = boosts.speedMultiplier;
    _market.rushActive = boosts.rushActive;
    home.constructionMultiplier = boosts.constructionMultiplier;
  }

  int customerRevision = 0;
  bool holdCustomers = false;
  List<CustomerOrder> get displayedCustomers =>
      _market.ordersAt(displayedFloor);
  final _arrivalClock = ValueNotifier<int>(0);

  ValueListenable<int> get arrivalClock => _arrivalClock;
  double arrivalProgress(MarketOrderKind kind) =>
      _market.arrivalProgressAt(displayedFloor, kind);

  void disposeArrivalClock() {
    pauseEngine();
    _arrivalClock.dispose();
    home.dispose();
  }

  final VoidCallback onEconomyChanged;
  static final _defaultTheme = bounceTheme(Brightness.dark);
  ThemeData visualTheme = _defaultTheme;
  ColorScheme get _colors => visualTheme.colorScheme;
  Progress get progress => _simulation.progress;
  List<ArenaWall> get walls => _simulation.walls;
  List<MovingBall> get balls => _simulation.balls;
  List<StandArena> get arenas => _simulation.arenas;
  late FruitStand selectedStand;
  FloorDefinition get displayedFloor =>
      progress.catalog.floorOf(selectedStand.art);

  List<StandArena> get displayedArenas {
    final floor = displayedFloor;
    return [
      for (final arena in arenas)
        if (progress.catalog.floorOf(arena.stand.art) == floor) arena,
    ];
  }

  void selectFloor(FloorDefinition floor) {
    for (final stand in progress.fruitStands) {
      if (progress.catalog.floorOf(stand.art) == floor) {
        selectStand(stand);
        return;
      }
    }
  }

  final _income = Queue<({double time, BigInt coins})>();
  var _windowCoins = BigInt.zero;
  var _time = 0.0;
  var _nextEconomyRefresh = 0.0;
  var _nextArrivalRefresh = 0.0;
  var _economyDirty = false;

  BigInt get wholeCoinsPerSecond =>
      (DecimalRatio.fromBigInt(_windowCoins) /
              DecimalRatio.fromNum(10 * _time.clamp(1, _productionWindow)))
          .toBigInt(AmountRounding.floor);

  @override
  Color backgroundColor() => Colors.transparent;

  final _orbEffects = OrbEffects();

  /// Segundos de la lluvia en el piso que se ve, o null si no llueve. La dibuja
  /// la pantalla, encima de todo.
  final rain = ValueNotifier<double?>(null);

  /// El bancal de cada piso, cargado la primera vez que se ve.
  final _bedSprites = <String, ui.Image>{};

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await _loadBed(displayedFloor);
  }

  Future<void> _loadBed(FloorDefinition floor) async {
    final asset =
        gameFloorDefinitions
            .where((definition) => definition.id == floor.id)
            .firstOrNull
            ?.bedAsset ??
        defaultBedAsset;
    _bedSprites[floor.id] = await images.load(PlantingBed.imageFor(asset));
  }

  void selectStand(FruitStand stand) {
    if (stand == selectedStand) return;
    selectedStand = stand;
    onEconomyChanged();
  }

  void applyBalance(GameBalance balance) {
    _simulation.applyBalance(balance);
    onEconomyChanged();
  }

  bool buy(Upgrade upgrade, {FruitStand? stand}) {
    if (!_simulation.buy(upgrade, stand: stand ?? selectedStand)) return false;
    onEconomyChanged();
    return true;
  }

  int buyBalls({FruitStand? stand, int maximum = 10}) {
    if (maximum <= 0) return 0;
    final target = stand ?? selectedStand;
    var bought = 0;
    while (bought < maximum && _simulation.buy(Upgrade.ball, stand: target)) {
      bought++;
    }
    if (bought > 0) onEconomyChanged();
    return bought;
  }

  /// Compra una bola de [stand] pagando [cost] (ya calculado con
  /// `progress.price`). Devuelve si se compró.
  bool buyBallPaying(FruitStand stand, BigInt cost) {
    if (!_simulation.buyBallPaying(stand, cost)) return false;
    onEconomyChanged();
    return true;
  }

  /// Suma lo ganado mientras el jugador no estaba y vacía la fila de clientes.
  /// Las mascotas necesitan que [HomeSimulation.area] ya esté medida.
  AwayReport settleAway(Duration away) {
    final report = settleAwayProgress(
      away: away,
      progress: progress,
      arena: _simulation,
      home: home,
    );
    if (awayEffectiveSeconds(away) > 0) {
      _market.clearQueues();
      customerRevision++;
      _arrivalClock.value++;
      onEconomyChanged();
    }
    return report;
  }

  @override
  void update(double dt) {
    super.update(dt);

    // Flame can execute update(0) during widget layout.
    // Do not advance the simulation during Flutter's build phase.
    if (dt <= 0 ||
        SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      return;
    }

    final displayedRate = wholeCoinsPerSecond;
    final startingCoins = progress.coins;
    final startingNormal = progress.normalIncomeCounter;
    _applyBoosts();
    final wasOnActiveFloor = displayedFloor == progress.activeFloor;
    final startingFloor = progress.activeFloor;
    var completed = false;
    var backgroundChanged = false;
    _simulation.syncArena();
    // Split slow frames and limit catch-up after a long stall.
    final elapsed = math.min(dt, 0.25);
    progress.orbClock += elapsed;
    rain.value = progress.isRaining(displayedFloor) ? progress.orbClock : null;
    _orbEffects.advance(elapsed, progress, displayedFloor);
    // La superproducción también acelera las bolas especiales de las mascotas.
    // Las bolas especiales (nivel de las mascotas) van más rápido con la
    // superproducción; las camas las construyen las mascotas en tiempo real.
    home.advance(
      elapsed * progress.productiveSpeedMultiplier,
      workSeconds: elapsed,
    );
    final steps =
        (elapsed * progress.productiveSpeedMultiplier / ArenaSimulation.maxStep)
            .ceil();
    for (var step = 0; step < steps && !completed; step++) {
      final seconds = elapsed / steps;
      _time += seconds;
      final result = _simulation.step(seconds, visibleFloor: displayedFloor);
      completed = result.completed;
      if (result.backgroundChanged) backgroundChanged = true;
      // Al abrirse un piso nuevo no se cambia solo: lo avisa la pantalla.
      if (completed &&
          wasOnActiveFloor &&
          progress.activeFloor == startingFloor) {
        selectedStand = progress.currentStand;
      }
    }
    while (_income.isNotEmpty &&
        _income.first.time <= _time - _productionWindow) {
      _windowCoins -= _income.removeFirst().coins;
    }
    final market = _market.advance(completed || holdCustomers ? 0 : elapsed);
    if (_time >= _nextRushCheck) {
      _nextRushCheck = _time + 5;
      _rushEligible = _market.rushEligible(displayedFloor);
    }
    final oldOffer = boosts.offer;
    final oldPetOffer = boosts.petOffer;
    boosts.advance(
      elapsed,
      normalGold: progress.normalIncomeCounter - startingNormal,
      unlocked: progress.fruitStands.any(
        (s) => progress.isArtworkComplete(s.art),
      ),
      rushEligible: _rushEligible,
      petsEligible: home.hasConstructionUnderway,
    );
    _applyBoosts();
    _boostRefresh += elapsed;
    final boostChanged =
        oldOffer != boosts.offer ||
        oldPetOffer != boosts.petOffer ||
        _boostRefresh >= 1;
    if (boostChanged) progress.boostState = boosts.toJson();
    if (_boostRefresh >= 1) _boostRefresh = 0;
    if (elapsed > 0 &&
        !completed &&
        !holdCustomers &&
        _time >= _nextArrivalRefresh) {
      _nextArrivalRefresh = _time + _economyRefreshInterval;
      _arrivalClock.value++;
    }
    final earnedThisFrame = progress.coins - startingCoins;
    if (earnedThisFrame > BigInt.zero) {
      _income.add((time: _time, coins: earnedThisFrame));
      _windowCoins += earnedThisFrame;
    }
    if (market.queueChanged) customerRevision++;
    // Ball animation keeps its frame rate. Routine money and stock updates
    // only need to reach the Flutter widgets ten times per second.
    final immediate =
        completed ||
        market.changed ||
        boostChanged ||
        startingFloor != progress.activeFloor;
    _economyDirty =
        _economyDirty ||
        backgroundChanged ||
        earnedThisFrame != BigInt.zero ||
        wholeCoinsPerSecond != displayedRate;
    if (immediate || (_economyDirty && _time >= _nextEconomyRefresh)) {
      _economyDirty = false;
      _nextEconomyRefresh = _time + _economyRefreshInterval;
      onEconomyChanged();
    }
  }

  final _bedPaint = Paint()..filterQuality = FilterQuality.none;
  final _selectionPaint = Paint();

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final floor = displayedFloor;
    final visible = displayedArenas;
    final layout = BancalLayout(
      Size(size.x, size.y),
      floor,
      visibleCount: visible.length,
    );
    if (!layout.hasRoom) return;
    final sprite = _bedSprites[floor.id];
    // Mientras llega, el piso se ve sin bancal un instante.
    if (sprite == null) unawaited(_loadBed(floor));
    if (sprite != null) {
      const source = Rect.fromLTRB(
        PlantingBed.left,
        PlantingBed.top,
        PlantingBed.right,
        PlantingBed.bottom,
      );
      for (final (index, _) in visible.indexed) {
        canvas.drawImageRect(
          sprite,
          source,
          layout.plotBounds(layout.plotAt(index)),
          _bedPaint,
        );
      }
    }
    for (final (index, arena) in visible.indexed) {
      _renderStand(canvas, layout, arena, layout.plotAt(index));
    }
    _orbEffects.render(canvas, {
      for (final (index, arena) in visible.indexed)
        arena.stand.art.id: layout.playBounds(layout.plotAt(index)),
    });
  }

  void _renderStand(
    Canvas canvas,
    BancalLayout layout,
    StandArena arena,
    BedPlot plot,
  ) {
    final stand = arena.stand;
    final outline = layout.playBounds(plot);
    final center = outline.center;
    final worldScale = layout.scale * PlantingBed.pixelsPerUnit;
    Offset screen(ArenaPoint point) =>
        center + Offset(point.x, point.y) * worldScale;

    canvas.save();
    canvas.clipRect(outline);
    if (stand == selectedStand) {
      canvas.drawRect(
        outline,
        _selectionPaint..color = _colors.primary.withValues(alpha: .10),
      );
    }

    paintBalls(canvas, arena.balls, screen: screen, scale: worldScale);

    canvas.restore();
  }
}
