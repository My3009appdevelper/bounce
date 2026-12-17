import 'package:flutter/material.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../gacha/presentation/orb_view.dart';
import '../domain/home_simulation.dart';

class HomeBounces extends StatelessWidget {
  const HomeBounces(this.simulation, {required this.floorId, super.key});

  final HomeSimulation simulation;
  final String floorId;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder<int>(
      valueListenable: simulation.roster,
      builder: (context, _, child) {
        final balls = simulation.ballsForFloor(floorId);
        final keys = simulation.keysForFloor(floorId);
        return RepaintBoundary(
          child: Flow(
            delegate: _HomeBounceFlow(
              simulation,
              keys,
              MediaQuery.disableAnimationsOf(context),
            ),
            children: [
              for (final (index, ball) in balls.indexed)
                RepaintBoundary(
                  key: ValueKey(keys[index]),
                  child: ball.orb == null
                      ? SpecialArtworkBall(ball.art!)
                      : OrbView(ball.orb!.definition, tier: ball.orb!.tier),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class SpecialArtworkBall extends StatelessWidget {
  const SpecialArtworkBall(this.art, {super.key});

  final PixelArt art;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const Image(
        image: ResizeImage(
          AssetImage('assets/images/bolas/aro-bola-especial.webp'),
          width: 144,
        ),
        filterQuality: FilterQuality.none,
        excludeFromSemantics: true,
      ),
      Center(
        child: FractionallySizedBox(
          widthFactor: .55,
          heightFactor: .55,
          child: PixelPicture(art, (pigment) => art.requirements[pigment]!),
        ),
      ),
    ],
  );
}

class _HomeBounceFlow extends FlowDelegate {
  _HomeBounceFlow(this.simulation, this.keys, this.reducedMotion)
    : paths = keys.map(HomeSimulation.pathFor).toList(growable: false),
      super(repaint: simulation.repaint);
  final HomeSimulation simulation;
  final List<HomeBallKey> keys;
  final bool reducedMotion;
  final List<({Offset start, Offset velocity})> paths;
  @override
  BoxConstraints getConstraintsForChild(int index, BoxConstraints constraints) {
    final diameter = HomeSimulation.diameterFor(
      keys[index].level,
      Size(constraints.maxWidth, constraints.maxHeight),
    );
    return BoxConstraints.tightFor(width: diameter, height: diameter);
  }

  @override
  void paintChildren(FlowPaintingContext context) {
    final seconds = reducedMotion ? 0.0 : simulation.seconds;
    for (var index = 0; index < context.childCount; index++) {
      final childSize = context.getChildSize(index)!;
      final width = context.size.width - childSize.width;
      final height = context.size.height - childSize.height;
      final path = paths[index];
      context.paintChild(
        index,
        transform: Matrix4.translationValues(
          HomeSimulation.reflect(
            path.start.dx * width + path.velocity.dx * seconds,
            width,
          ),
          HomeSimulation.reflect(
            path.start.dy * height + path.velocity.dy * seconds,
            height,
          ),
          0,
        ),
      );
    }
  }

  @override
  bool shouldRelayout(_HomeBounceFlow oldDelegate) =>
      shouldRepaint(oldDelegate);

  @override
  bool shouldRepaint(_HomeBounceFlow oldDelegate) =>
      reducedMotion != oldDelegate.reducedMotion ||
      keys.length != oldDelegate.keys.length ||
      keys.indexed.any((entry) => entry.$2 != oldDelegate.keys[entry.$1]);
}
