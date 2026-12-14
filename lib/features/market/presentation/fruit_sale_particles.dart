import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../../core/formatting/coin_amount.dart';
import '../../../shared/artwork/fruit_palette.dart';

class FruitSaleParticles extends StatefulWidget {
  const FruitSaleParticles({
    required this.art,
    required this.quantity,
    this.payout,
    this.duration = const Duration(milliseconds: 250),
    super.key,
  });

  final PixelArt art;
  final int quantity;
  final String? payout;
  final Duration duration;

  @override
  State<FruitSaleParticles> createState() => _FruitSaleParticlesState();
}

class _FruitSaleParticlesState extends State<FruitSaleParticles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final List<_FruitParticle> _particles;

  static int particleCount(int quantity) {
    if (quantity <= 0) return 0;

    return (1 + math.log(quantity) / math.log(2)).floor().clamp(1, 10).toInt();
  }

  @override
  void initState() {
    super.initState();

    final random = math.Random();

    _particles = List.generate(
      particleCount(widget.quantity),
      (_) => _FruitParticle(
        angle: -math.pi + random.nextDouble() * math.pi,
        distance: 18 + random.nextDouble() * 30,
        rotation: (random.nextDouble() - .5) * math.pi,
        size: 9 + random.nextDouble() * 7,
        delay: random.nextDouble() * .22,
      ),
    );

    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                for (final (index, particle) in _particles.indexed)
                  _buildParticle(particle, coin: index.isOdd),
                if (widget.payout != null)
                  Transform.translate(
                    offset: Offset(0, -12 - 28 * _controller.value),
                    child: Opacity(
                      opacity: (1 - _controller.value)
                          .clamp(0.0, 1.0)
                          .toDouble(),
                      child: OverflowBox(
                        maxWidth: 110,
                        maxHeight: 22,
                        child: Center(
                          child: DecoratedBox(
                            decoration: FactoryPalette.fruit(widget.art).badge,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: CoinAmount(
                                widget.payout!,
                                color: FactoryPalette.fruit(
                                  widget.art,
                                ).foreground,
                                iconSize: 13,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      shadows: const [
                                        Shadow(
                                          color: Colors.black,
                                          blurRadius: 2,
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
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildParticle(_FruitParticle particle, {required bool coin}) {
    final progress =
        ((_controller.value - particle.delay) / (1 - particle.delay))
            .clamp(0.0, 1.0)
            .toDouble();

    final movement = Curves.easeOut.transform(progress);

    final dx = math.cos(particle.angle) * particle.distance * movement;

    final dy = math.sin(particle.angle) * particle.distance * movement;

    final opacity = progress < .15
        ? progress / .15
        : progress < .65
        ? 1.0
        : (1 - progress) / .35;

    final scale = .6 + movement * .4;

    return Transform.translate(
      offset: Offset(dx, dy),
      child: Transform.rotate(
        angle: particle.rotation * movement,
        child: Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0).toDouble(),
            child: SizedBox.square(
              dimension: particle.size,
              child: coin
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: FactoryPalette.fruit(widget.art).background,
                      ),
                      child: Icon(
                        Icons.monetization_on_rounded,
                        size: particle.size,
                        color: FactoryPalette.fruit(widget.art).foreground,
                      ),
                    )
                  : PixelPicture(
                      widget.art,
                      (pigment) => widget.art.requirements[pigment]!,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FruitParticle {
  const _FruitParticle({
    required this.angle,
    required this.distance,
    required this.rotation,
    required this.size,
    required this.delay,
  });

  final double angle;
  final double distance;
  final double rotation;
  final double size;
  final double delay;
}
