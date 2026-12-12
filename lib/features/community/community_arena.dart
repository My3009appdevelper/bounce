import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../fruit_palette.dart';
import '../../home_bounces.dart';
import '../../home_simulation.dart';
import '../../pixel_art.dart';
import 'models/community_room.dart';

class CommunityArena extends StatefulWidget {
  const CommunityArena({super.key, required this.room, this.serverNow});
  final CommunityRoom room;
  final DateTime? serverNow;
  @override
  State<CommunityArena> createState() => _CommunityArenaState();
}

class _CommunityArenaState extends State<CommunityArena>
    with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double>(0);
  late final Ticker _ticker;
  @override
  void initState() {
    super.initState();
    _ticker = createTicker(
      (elapsed) => _seconds.value = elapsed.inMicroseconds / 1000000,
    )..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final balls = <_VisualBall>[];
    final arts = {for (final art in campaignArtwork) art.id: art};
    if (room.status == 'active') {
      for (final group in room.activeBalls) {
        if (widget.serverNow != null &&
            !group.returnAt.isAfter(widget.serverNow!))
          continue;
        final art = arts[group.fruitId];
        if (art == null) continue;
        for (var i = 0; i < group.quantity && balls.length < 500; i++) {
          balls.add(_VisualBall(group, i, art));
        }
        if (balls.length >= 500) break;
      }
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: AspectRatio(
          aspectRatio: room.arenaWidth / room.arenaHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: FactoryPalette.woodShadow,
              border: Border.all(color: FactoryPalette.woodShadow, width: 3),
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: FactoryPalette.grass,
                  border: Border.all(
                    color: FactoryPalette.plaqueMuted,
                    width: 2,
                  ),
                ),
                child: ClipRect(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: Flow(
                        delegate: _ArenaFlow(
                          balls,
                          room.arenaWidth,
                          room.arenaHeight,
                          _seconds,
                          MediaQuery.disableAnimationsOf(context),
                        ),
                        children: [
                          for (final ball in balls)
                            RepaintBoundary(
                              key: ValueKey(ball.id),
                              child: SpecialFruitBall(ball.art),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VisualBall {
  _VisualBall(this.group, int index, this.art) : id = '${group.id}:$index' {
    final random = math.Random(id.hashCode);
    start = Offset(random.nextDouble(), random.nextDouble());
    velocity = Offset.fromDirection(
      random.nextDouble() * 2 * math.pi,
      group.speed,
    );
  }
  final CommunityBallGroup group;
  final PixelArt art;
  final String id;
  late final Offset start, velocity;
}

class _ArenaFlow extends FlowDelegate {
  _ArenaFlow(
    this.balls,
    this.width,
    this.height,
    this.seconds,
    this.reducedMotion,
  ) : super(repaint: seconds);
  final List<_VisualBall> balls;
  final double width, height;
  final ValueNotifier<double> seconds;
  final bool reducedMotion;
  double scale(Size size) => math.min(size.width / width, size.height / height);
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) {
    final d = balls[i].group.diameter * scale(constraints.biggest);
    return BoxConstraints.tightFor(width: d, height: d);
  }

  @override
  void paintChildren(FlowPaintingContext context) {
    final s = scale(context.size);
    final t = reducedMotion ? 0.0 : seconds.value;
    for (var i = 0; i < balls.length; i++) {
      final ball = balls[i];
      final d = ball.group.diameter;
      final w = width - d, h = height - d;
      context.paintChild(
        i,
        transform: Matrix4.translationValues(
          (context.size.width - width * s) / 2 +
              s *
                  HomeSimulation.reflect(
                    ball.start.dx * w + ball.velocity.dx * t,
                    w,
                  ),
          (context.size.height - height * s) / 2 +
              s *
                  HomeSimulation.reflect(
                    ball.start.dy * h + ball.velocity.dy * t,
                    h,
                  ),
          0,
        ),
      );
    }
  }

  @override
  bool shouldRelayout(_ArenaFlow oldDelegate) => true;
  @override
  bool shouldRepaint(_ArenaFlow oldDelegate) => true;
}
