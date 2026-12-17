import 'dart:math' as math;

import 'package:bounce_ball/features/away/domain/away_progress.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/arena_simulation.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Partida con la primera fruta ya completada y algo de inventario.
Progress _withFirstFruit() {
  final progress = Progress();
  final first = progress.currentStand;
  progress.creditAwayBounces(first, first.art.canvasCells);
  return progress;
}

AwayReport _settle(Progress progress, Duration away) => settleAwayProgress(
  away: away,
  progress: progress,
  arena: ArenaSimulation(progress),
  home: HomeSimulation(progress, random: math.Random(1))
    ..area = const Size(280, 120),
);

void main() {
  test('el doble de tiempo fuera da el doble de oro por rebote', () {
    final one = _settle(_withFirstFruit(), const Duration(hours: 1));
    final two = _settle(_withFirstFruit(), const Duration(hours: 2));
    final ratio = two.bounceGold.toDouble() / one.bounceGold.toDouble();
    expect(ratio, closeTo(2, .05));
  });

  test('un boost activo no cambia el resultado', () {
    final normal = _settle(_withFirstFruit(), const Duration(hours: 1));
    final boosted = _withFirstFruit()
      ..incomeMultiplier = 2
      ..productiveSpeedMultiplier = 2;
    final report = _settle(boosted, const Duration(hours: 1));
    expect(report.gold, normal.gold);
  });

  test('no vende más fruta de la que hay', () {
    final progress = _withFirstFruit();
    int total(int Function(FruitStand) of) =>
        progress.fruitStands.fold(0, (sum, stand) => sum + of(stand));
    final before = total((stand) => stand.stock);
    final report = _settle(progress, const Duration(hours: 8));
    // Fuera se puede terminar la segunda fruta, que también se vende.
    expect(report.fruitSold, lessThanOrEqualTo(before + report.fruitHarvested));
    expect(total((stand) => stand.totalSold), report.fruitSold);
    for (final stand in progress.fruitStands) {
      expect(stand.stock, greaterThanOrEqualTo(0));
    }
  });

  test('la siguiente fruta no avanza estando fuera', () {
    final progress = Progress();
    final first = progress.currentStand.art;
    final report = _settle(progress, const Duration(hours: 8));
    expect(report.completedArtIds, [first.id]);
    expect(progress.fruitStands.length, 2);
    expect(progress.paintedCells(progress.currentStand.art), 0);
  });

  test('menos de un minuto no cambia nada', () {
    final progress = _withFirstFruit();
    final coins = progress.coins;
    final report = _settle(progress, const Duration(seconds: 59));
    expect(report.gold, BigInt.zero);
    expect(progress.coins, coins);
  });

  test('cada fuente deja como máximo un globito', () {
    final progress = _withFirstFruit();
    final report = _settle(progress, const Duration(hours: 8));
    expect(report.bubbles, progress.pendingMaterials.length);
  });
}
