import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'arena_simulation.dart';
import '../../home/domain/home_simulation.dart';
import '../../boosts/domain/boost_balance.dart';
import '../../boosts/domain/boost_manager.dart';
import '../../../core/formatting/economy_amount.dart';
import 'bancal_layout.dart';
import '../../market/domain/customer_market.dart';
import '../../../core/theme/bounce_theme.dart';
import '../catalog/floor_catalog.dart';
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
  final boosts = BoostManager();
  double _boostRefresh = 0;
  bool _rushEligible = false;
  double _nextRushCheck = 0;
  void claimBoost(BoostKind kind) {
    if (boosts.offer != kind) return;
    progress.creditBoostReward(boosts.claim(kind));
    _applyBoosts();
    onEconomyChanged();
  }

  void prepareFirstArrival(FloorDefinition floor, MarketOrderKind kind) {
    _market.prepareFirstArrival(floor, kind);
    _arrivalClock.value++;
  }

  void dismissBoost() {
    boosts.dismiss();
    onEconomyChanged();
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

  ui.Image? _bedSprite;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _bedSprite = await images.load(PlantingBed.asset);
  }

  void selectStand(FruitStand stand) {
    if (stand == selectedStand) return;
    selectedStand = stand;
    onEconomyChanged();
  }

  Color _ballColor(MovingBall ball) =>
      ball.colored == null ? Colors.white : Color(ball.colored!.pigment.argb);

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
    home.advance(elapsed);
    final steps =
        (elapsed * progress.productiveSpeedMultiplier / ArenaSimulation.maxStep)
            .ceil();
    for (var step = 0; step < steps && !completed; step++) {
      final seconds = elapsed / steps;
      _time += seconds;
      final result = _simulation.step(seconds);
      completed = result.completed;
      if (result.backgroundChanged) backgroundChanged = true;
      if (completed && wasOnActiveFloor) selectedStand = progress.currentStand;
    }
    if (startingFloor != progress.activeFloor && wasOnActiveFloor) {
      selectedStand = progress.currentStand;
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
    boosts.advance(
      elapsed,
      normalGold: progress.normalIncomeCounter - startingNormal,
      unlocked: progress.fruitStands.any(
        (s) => progress.isArtworkComplete(s.art),
      ),
      rushEligible: _rushEligible,
    );
    _applyBoosts();
    _boostRefresh += elapsed;
    final boostChanged = oldOffer != boosts.offer || _boostRefresh >= 1;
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
  final _ballPaint = Paint();
  final _highlightPaint = Paint()..color = Colors.white70;
  final _rimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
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
    final sprite = _bedSprite;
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

    for (final ball in arena.balls) {
      final radius = ball.radius * worldScale;
      final position = screen(ball.position);
      final color = _ballColor(ball);
      canvas.drawCircle(position, radius, _ballPaint..color = color);
      if (ball.weight > 1) {
        canvas.drawCircle(
          position,
          radius * .82,
          _rimPaint..color = const Color(0xfff9cc6a),
        );
      }
      if (ball.colored == null && _colors.brightness == Brightness.light) {
        canvas.drawCircle(position, radius, _rimPaint..color = _colors.outline);
      }
      canvas.drawCircle(
        position - Offset(radius * 0.25, radius * 0.25),
        radius * 0.28,
        _highlightPaint,
      );
    }

    canvas.restore();
  }
}
