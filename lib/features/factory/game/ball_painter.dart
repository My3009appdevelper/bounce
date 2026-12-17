import 'dart:typed_data';
import 'dart:ui';

import 'arena_simulation.dart';

const _rimColor = Color(0xfff9cc6a);
const _highlightColor = Color(0xb3ffffff);

/// Dibuja las bolas de un puesto por capas (cuerpos, aros y brillos): cada capa
/// es una sola pasada para todas las bolas iguales, haya 5 o 99.
void paintBalls(
  Canvas canvas,
  List<MovingBall> balls, {
  required Offset Function(ArenaPoint) screen,
  required double scale,
}) {
  // Las bolas que valen varias son más grandes y llevan aro.
  final groups = <(int, bool), List<Offset>>{};
  for (final ball in balls) {
    groups
        .putIfAbsent((ball.colored.pigment.argb, ball.weight > 1), () => [])
        .add(screen(ball.position));
  }

  final paint = Paint()..strokeCap = StrokeCap.round;
  void layer(
    List<Offset> centers,
    Color color,
    double radius, [
    double? shift,
  ]) {
    final points = Float32List(centers.length * 2);
    for (var i = 0; i < centers.length; i++) {
      points[i * 2] = centers[i].dx - (shift ?? 0);
      points[i * 2 + 1] = centers[i].dy - (shift ?? 0);
    }
    canvas.drawRawPoints(
      PointMode.points,
      points,
      paint
        ..color = color
        ..strokeWidth = radius * 2,
    );
  }

  double radiusOf(bool big) => ArenaSimulation.radius * (big ? 2 : 1) * scale;

  for (final MapEntry(key: (argb, big), value: centers) in groups.entries) {
    final radius = radiusOf(big);
    layer(centers, Color(argb), radius);
    if (big) {
      // Un aro de 1 de grueso: disco dorado y encima otro del color.
      layer(centers, _rimColor, radius * .82 + .5);
      layer(centers, Color(argb), radius * .82 - .5);
    }
  }
  for (final MapEntry(key: (_, big), value: centers) in groups.entries) {
    final radius = radiusOf(big);
    layer(centers, _highlightColor, radius * .28, radius * .25);
  }
}
