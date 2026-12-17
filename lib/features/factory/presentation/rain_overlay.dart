import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// La lluvia sobre toda la pantalla. Solo se repinta mientras [clock] avanza y
/// no atrapa los toques.
class RainOverlay extends StatelessWidget {
  const RainOverlay(this.clock, {super.key});

  /// Segundos de la animación, o null si no llueve.
  final ValueListenable<double?> clock;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: RainPainter(clock), size: Size.infinite),
    ),
  );
}

/// Lo más barato posible: el tono azulado y todas las gotas de un solo golpe.
class RainPainter extends CustomPainter {
  RainPainter(this.clock) : super(repaint: clock);

  final ValueListenable<double?> clock;

  static const _drops = 90;
  static final _lines = Float32List(_drops * 4);
  static final _sky = Paint()..color = const Color(0x22254a7a);
  static final _water = Paint()
    ..color = const Color(0xaa9fd8ff)
    ..strokeWidth = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final time = clock.value;
    if (time == null || size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, _sky);
    for (var i = 0; i < _drops; i++) {
      // Posiciones repartidas sin azar, para que caigan parejas.
      final x = (i * 97.0 + i * i * 13) % size.width;
      final y = (i * 53.0 + time * 420) % size.height;
      _lines
        ..[i * 4] = x
        ..[i * 4 + 1] = y
        ..[i * 4 + 2] = x - 3
        ..[i * 4 + 3] = y + 12;
    }
    canvas.drawRawPoints(PointMode.lines, _lines, _water);
  }

  @override
  bool shouldRepaint(RainPainter old) => old.clock != clock;
}
