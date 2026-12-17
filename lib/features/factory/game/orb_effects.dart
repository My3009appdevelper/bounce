import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../gacha/domain/floor_orbs.dart';
import '../catalog/floor_catalog.dart';
import '../domain/progress.dart';

/// Lo que se ve de los orbes en las parcelas: el agua que pasa a las vecinas,
/// los brotes y el destello del milagro. La lluvia es de toda la pantalla
/// (`rain_overlay.dart`).
class OrbEffects {
  static const _duration = .8;
  static const _pixel = 4.0;

  final _active = <({OrbEvent event, double age})>[];

  void advance(double dt, Progress progress, FloorDefinition floor) {
    for (var i = _active.length - 1; i >= 0; i--) {
      final age = _active[i].age + dt;
      if (age >= _duration) {
        _active.removeAt(i);
      } else {
        _active[i] = (event: _active[i].event, age: age);
      }
    }
    for (final event in progress.orbEvents) {
      // Una animación por parcela a la vez: con muchas cosechas no se apilan.
      // La lluvia se dibuja sola mientras dure.
      if (event.effect == OrbEffect.rain ||
          event.floorId != floor.id ||
          _active.any(
            (other) =>
                other.event.effect == event.effect &&
                other.event.from == event.from,
          )) {
        continue;
      }
      _active.add((event: event, age: 0));
    }
    progress.orbEvents.clear();
  }

  /// [plots] es dónde está en pantalla la parcela de cada dibujo.
  void render(Canvas canvas, Map<String, Rect> plots) {
    for (final (:event, :age) in _active) {
      final from = plots[event.from];
      if (from == null) continue;
      final t = age / _duration;
      switch (event.effect) {
        case OrbEffect.irrigation:
          for (final id in event.to) {
            final target = plots[id];
            if (target == null) continue;
            // Tres gotas seguidas hacia la vecina.
            for (var i = 0; i < 3; i++) {
              final along = t * 1.3 - i * .12;
              if (along < 0 || along > 1) continue;
              final at = Offset.lerp(from.center, target.center, along)!;
              final lift = math.sin(along * math.pi) * 18;
              _dot(canvas, at.translate(0, -lift), const Color(0xff5ec8ff), 2);
            }
          }
        case OrbEffect.sprout:
          final at = from.bottomCenter.translate(0, -10 - 24 * t);
          final green = const Color(0xff8ee05a).withValues(alpha: 1 - t * t);
          _dot(canvas, at, green, 1);
          _dot(canvas, at.translate(-_pixel, -_pixel), green, 1);
          _dot(canvas, at.translate(_pixel, -_pixel), green, 1);
          _dot(canvas, at.translate(0, _pixel), green, 1);
        case OrbEffect.miracle:
          final glow = Paint()
            ..color = const Color(0xffffe27a).withValues(alpha: .55 * (1 - t));
          for (final plot in plots.values) {
            canvas.drawRect(plot, glow);
          }
        case OrbEffect.rain:
          break;
      }
    }
  }

  void _dot(Canvas canvas, Offset center, Color color, int scale) {
    canvas.drawRect(
      Rect.fromCenter(
        center: center,
        width: _pixel * scale,
        height: _pixel * scale,
      ),
      Paint()..color = color,
    );
  }
}
