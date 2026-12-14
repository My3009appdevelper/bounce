import 'package:flutter/material.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../domain/home_simulation.dart';

class HomeBounces extends StatelessWidget {
  const HomeBounces(this.simulation, {super.key});
  final HomeSimulation simulation;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder<int>(
      valueListenable: simulation.roster,
      builder: (context, _, child) => RepaintBoundary(
        child: Flow(
          delegate: _HomeBounceFlow(
            simulation,
            List.of(simulation.keys),
            MediaQuery.disableAnimationsOf(context),
          ),
          children: [
            for (final (index, ball) in simulation.balls.indexed)
              RepaintBoundary(
                key: ValueKey(simulation.keys[index]),
                child: SpecialFruitBall(ball.art),
              ),
          ],
        ),
      ),
    ),
  );
}

class SpecialFruitBall extends StatelessWidget {
  const SpecialFruitBall(this.art);

  final PixelArt art;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const Image(
        image: ResizeImage(
          AssetImage('assets/images/ui/aro-bola-especial.webp'),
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
  final List<(String, int, int)> keys;
  final bool reducedMotion;
  final List<({Offset start, Offset velocity})> paths;
  @override
  BoxConstraints getConstraintsForChild(int index, BoxConstraints constraints) {
    final diameter = HomeSimulation.diameterFor(
      keys[index].$2,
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
