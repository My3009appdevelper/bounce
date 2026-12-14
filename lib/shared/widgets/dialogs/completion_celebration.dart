import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../artwork/completion_backdrop.dart';
import '../../artwork/fruit_palette.dart';
import '../../artwork/pixel_art.dart';
import '../emblems/fruit_emblem.dart';

/// Shared presentation for fruit, pet, and community completion celebrations.
abstract final class CompletionCelebration {
  static Future<void> show(
    BuildContext context, {
    required String name,
    required Widget image,
    FruitColors? plaqueColors,
    List<Pigment?>? backgroundPigments,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      useSafeArea: false,
      animationStyle: reduceMotion ? AnimationStyle.noAnimation : null,
      builder: (_) => _CompletionCelebration(
        name: name,
        image: image,
        plaqueColors: plaqueColors ?? FruitColors(FactoryPalette.purchaseGlow),
        backgroundPigments: backgroundPigments,
        reduceMotion: reduceMotion,
      ),
    );
  }
}

class _CompletionCelebration extends StatelessWidget {
  const _CompletionCelebration({
    required this.name,
    required this.image,
    required this.plaqueColors,
    required this.backgroundPigments,
    required this.reduceMotion,
  });

  final String name;
  final Widget image;
  final FruitColors plaqueColors;
  final List<Pigment?>? backgroundPigments;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final emblemSize = math.min(
      280.0,
      math.min(screen.width * .68, screen.height * .55),
    );
    final emblem = SizedBox.square(
      dimension: emblemSize,
      child: FruitEmblem(
        fruit: Semantics(image: true, label: name, child: image),
        plaque: CelebrationNamePlaque(name, colors: plaqueColors),
        showChip: false,
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: backgroundPigments == null || backgroundPigments!.isEmpty
                  ? ColoredBox(
                      color: Theme.of(
                        context,
                      ).colorScheme.surface.withValues(alpha: .87),
                    )
                  : CompletionBackdrop(backgroundPigments!),
            ),
          ),
          SafeArea(
            child: Center(
              child: reduceMotion
                  ? emblem
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: .94, end: 1),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      child: emblem,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Name treatment used at the bottom of the shared completion emblem.
class CelebrationNamePlaque extends StatelessWidget {
  const CelebrationNamePlaque(
    this.text, {
    required this.colors,
    this.fontSize = 16,
    super.key,
  });

  final String text;
  final FruitColors colors;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: DecoratedBox(
        decoration: colors.badge,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: colors.foreground,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1,
            ),
          ),
        ),
      ),
    ),
  );
}
