import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'pixel_art.dart';

class CompletionBackdrop extends StatefulWidget {
  const CompletionBackdrop(this.pigments, {super.key});

  final List<Pigment?> pigments;

  @override
  State<CompletionBackdrop> createState() => _CompletionBackdropState();
}

class _CompletionBackdropState extends State<CompletionBackdrop>
    with SingleTickerProviderStateMixin {
  final _elapsed = ValueNotifier(0.0);
  double _elapsedBeforePause = 0;
  late final Ticker _ticker = createTicker((time) {
    _elapsed.value =
        _elapsedBeforePause +
        time.inMicroseconds / Duration.microsecondsPerSecond;
  });
  late List<_CelebrationBall> _balls = _makeBalls();

  List<_CelebrationBall> _makeBalls() {
    final random = math.Random(67);
    return widget.pigments.map((pigment) {
      final color = pigment?.argb ?? Colors.white.toARGB32();
      return _CelebrationBall(
        Offset(random.nextDouble(), random.nextDouble()),
        Offset.fromDirection(
          random.nextDouble() * 2 * math.pi,
          38 + random.nextDouble() * 52,
        ),
        Color(color),
      );
    }).toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(CompletionBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.pigments, widget.pigments)) _balls = _makeBalls();
  }

  void _syncTicker() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _elapsedBeforePause = _elapsed.value;
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _BouncingBalls(
          _balls,
          _elapsed,
          Theme.of(context).colorScheme,
        ),
      ),
    ),
  );
}

class _CelebrationBall {
  const _CelebrationBall(this.start, this.velocity, this.color);

  final Offset start;
  final Offset velocity;
  final Color color;
}

class _BouncingBalls extends CustomPainter {
  _BouncingBalls(this.balls, this.elapsed, this.colors)
    : super(repaint: elapsed);

  final List<_CelebrationBall> balls;
  final ValueNotifier<double> elapsed;
  final ColorScheme colors;
  final _paint = Paint();

  // Reflect the unbounded path at each screen edge, even after a long frame.
  double _reflect(double position, double length) {
    if (length <= 0) return 0;
    final folded = position % (2 * length);
    return folded <= length ? folded : 2 * length - folded;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 5.5;
    final width = size.width - radius * 2;
    final height = size.height - radius * 2;
    final paint = _paint;
    canvas.drawRect(
      Offset.zero & size,
      paint..color = colors.surface.withValues(alpha: .87),
    );
    for (final ball in balls) {
      final time = elapsed.value;
      final position = Offset(
        radius +
            _reflect(ball.start.dx * width + ball.velocity.dx * time, width),
        radius +
            _reflect(ball.start.dy * height + ball.velocity.dy * time, height),
      );
      canvas.drawCircle(
        position,
        radius + 3,
        paint..color = ball.color.withValues(alpha: .15),
      );
      canvas.drawCircle(
        position,
        radius,
        paint..color = Color.lerp(colors.outline, ball.color, .8)!,
      );
      canvas.drawCircle(
        position - const Offset(1.5, 1.5),
        1.4,
        paint..color = Colors.white70,
      );
    }
  }

  @override
  bool shouldRepaint(_BouncingBalls oldDelegate) =>
      oldDelegate.balls != balls ||
      oldDelegate.colors != colors ||
      oldDelegate.elapsed != elapsed;
}
