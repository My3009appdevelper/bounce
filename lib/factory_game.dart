import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'arena_simulation.dart';
import 'bancal_layout.dart';
import 'customer_market.dart';
import 'bounce_theme.dart';
import 'floor_catalog.dart';
import 'game_balance.dart';
import 'planting_bed.dart';
import 'progress.dart';

class FactoryGame extends FlameGame {
  FactoryGame(Progress progress, {required this.onEconomyChanged})
    : _simulation = ArenaSimulation(progress) {
    // The screen coordinates lifecycle, dialogs and the balance editor.
    pauseWhenBackgrounded = false;
    selectedStand = progress.currentStand;
  }

  static const _productionWindow = 10.0;

  final ArenaSimulation _simulation;
  late final _market = CustomerMarket(
    progress,
    harvestsPerMinute: _simulation.harvestsPerMinute,
  );
  int customerRevision = 0;
  bool holdCustomers = false;
  List<CustomerOrder> get displayedCustomers =>
      _market.ordersAt(displayedFloor);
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

  final _income = Queue<({double time, int coins})>();
  var _windowCoins = 0;
  var _time = 0.0;

  int get wholeCoinsPerSecond =>
      _windowCoins ~/ (10 * _time.clamp(1, _productionWindow));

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

  void _recordBounceIncome(StandArena arena, int _, MovingBall ball) {
    final reward = progress.bounceReward(arena.stand, weight: ball.weight);
    _income.add((time: _time, coins: reward));
    _windowCoins += reward;
  }

  void applyBalance(GameBalance balance) {
    _simulation.applyBalance(balance);
    onEconomyChanged();
  }

  bool buy(Upgrade upgrade) {
    if (!_simulation.buy(upgrade, stand: selectedStand)) return false;
    onEconomyChanged();
    return true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final displayedRate = wholeCoinsPerSecond;
    final startingCoins = progress.coins;
    final wasOnActiveFloor = displayedFloor == progress.activeFloor;
    final startingFloor = progress.activeFloor;
    var completed = false;
    var backgroundChanged = false;
    _simulation.syncArena();
    // Split slow frames and limit catch-up after a long stall.
    final elapsed = math.min(dt, 0.25);
    final steps = (elapsed / ArenaSimulation.maxStep).ceil();
    for (var step = 0; step < steps && !completed; step++) {
      final seconds = elapsed / steps;
      _time += seconds;
      final result = _simulation.step(seconds, onBounce: _recordBounceIncome);
      completed = result.completed;
      if (result.backgroundChanged) backgroundChanged = true;
      if (result.floorGold > 0) {
        _income.add((time: _time, coins: result.floorGold));
        _windowCoins += result.floorGold;
      }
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
    if (market.gold > 0) {
      _income.add((time: _time, coins: market.gold));
      _windowCoins += market.gold;
    }
    if (market.queueChanged) customerRevision++;
    if (completed ||
        backgroundChanged ||
        market.changed ||
        progress.coins != startingCoins ||
        wholeCoinsPerSecond != displayedRate) {
      onEconomyChanged();
    }
  }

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
      final paint = Paint()..filterQuality = FilterQuality.none;
      for (final (index, _) in visible.indexed) {
        canvas.drawImageRect(
          sprite,
          source,
          layout.plotBounds(layout.plotAt(index)),
          paint,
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
        Paint()..color = _colors.primary.withValues(alpha: .10),
      );
    }

    for (final ball in arena.balls) {
      final radius = ball.radius * worldScale;
      final position = screen(ball.position);
      final color = _ballColor(ball);
      canvas.drawCircle(
        position,
        radius * 1.7,
        Paint()
          ..color = color.withValues(alpha: 0.65)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawCircle(position, radius, Paint()..color = color);
      if (ball.weight > 1) {
        canvas.drawCircle(
          position,
          radius * .82,
          Paint()
            ..color = const Color(0xfff9cc6a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
      if (ball.colored == null && _colors.brightness == Brightness.light) {
        canvas.drawCircle(
          position,
          radius,
          Paint()
            ..color = _colors.outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
      canvas.drawCircle(
        position - Offset(radius * 0.25, radius * 0.25),
        radius * 0.28,
        Paint()..color = Colors.white70,
      );
    }

    canvas.restore();
  }
}
