import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/arena_simulation.dart';
import 'package:bounce_ball/features/factory/game/ball_painter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Frutería completa y la primera fruta de la Granja por pintar, con [balls]
/// bolas en el puesto de la Granja.
ArenaSimulation _enLaGranja({int balls = 30}) {
  final progress = Progress()..harvests = 1;
  final farm = progress.catalog.floors[1];
  while (progress.activeFloor != farm) {
    progress.creditAwayBounces(progress.currentStand, 100);
  }
  final stand = progress.currentStand;
  stand.coloredBalls.addAll([
    for (var i = stand.coloredBalls.length; i < balls; i++)
      ColoredBall(stand.art.mainPigment),
  ]);
  stand.speedLevel = 200;
  return ArenaSimulation(progress);
}

void _jugar(ArenaSimulation simulation, int seconds, {FloorDefinition? floor}) {
  for (var i = 0; i < seconds * 20; i++) {
    simulation.step(ArenaSimulation.maxStep, visibleFloor: floor);
  }
}

void main() {
  test('un piso que no se ve gana lo mismo que viéndolo', () {
    final viendo = _enLaGranja();
    final sinVer = _enLaGranja();
    final antes = viendo.progress.coins;
    final fruteria = sinVer.progress.catalog.floors.first;

    _jugar(viendo, 120);
    _jugar(sinVer, 120, floor: fruteria);

    final ganado = (viendo.progress.coins - antes).toDouble();
    expect(
      (sinVer.progress.coins - antes).toDouble(),
      closeTo(ganado, ganado * .02),
    );
    final art = viendo.progress.currentStand.art;
    expect(
      sinVer.progress.paintedCells(art),
      closeTo(viendo.progress.paintedCells(art), art.canvasCells * .02),
    );
  });

  test('las bolas de un piso que no se ve no se mueven', () {
    final simulation = _enLaGranja();
    final farm = simulation.arenas.last;
    final antes = [for (final ball in farm.balls) ball.position];

    _jugar(simulation, 5, floor: simulation.progress.catalog.floors.first);

    expect([for (final ball in farm.balls) ball.position], antes);
  });

  test('una fruta se completa aunque su piso no se vea', () {
    final simulation = _enLaGranja(balls: 99);
    final progress = simulation.progress;
    final art = progress.currentArt!;

    _jugar(simulation, 600, floor: progress.catalog.floors.first);

    expect(progress.isArtworkComplete(art), isTrue);
  });

  test('la velocidad de las bolas tiene un tope tranquilo', () {
    final progress = Progress();
    final stand = progress.currentStand..speedLevel = 100000;

    expect(progress.speedAt(stand), 2);
  });

  test('dibujar muchas bolas no pide más pasadas que dibujar pocas', () {
    int pasadas(int count) {
      final arena = _enLaGranja(balls: count).arenas.last;
      final canvas = TestRecordingCanvas();
      paintBalls(
        canvas,
        arena.balls,
        screen: (point) => Offset(point.x, point.y) * 100,
        scale: 100,
      );
      return canvas.invocations.length;
    }

    expect(pasadas(99), pasadas(5));
    expect(pasadas(99), lessThan(6));
  });
}
