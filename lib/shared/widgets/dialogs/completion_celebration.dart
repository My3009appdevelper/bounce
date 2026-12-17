import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../artwork/completion_backdrop.dart';
import '../../artwork/fruit_palette.dart';
import '../../artwork/pixel_art.dart';
import 'bounce_dialog.dart';
import '../emblems/fruit_emblem.dart';
import '../wood_plaque.dart';
import '../wood_plaque_text.dart';

/// Algo desbloqueado dentro de una celebración de varios.
typedef CelebrationItem = ({
  String name,
  Widget image,
  Widget Function(double side)? badge,
});

/// Shared presentation for fruit, pet, and community completion celebrations.
abstract final class CompletionCelebration {
  /// Se cierra sola si el jugador no la cierra antes.
  static const duration = Duration(seconds: 5);

  static Future<void> show(
    BuildContext context, {
    required String name,
    Widget? image,
    List<Pigment?>? backgroundPigments,
    Widget? details,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      useSafeArea: false,
      animationStyle: reduceMotion ? AnimationStyle.noAnimation : null,
      builder: (_) => _AutoClose(
        child: _CompletionCelebration(
          name: name,
          image: image,
          backgroundPigments: backgroundPigments,
          details: details,
          reduceMotion: reduceMotion,
        ),
      ),
    );
  }

  /// Una sola pantalla para varios logros, acomodados en renglones. [footer]
  /// va debajo de todos.
  static Future<void> showMany(
    BuildContext context, {
    required String title,
    required List<CelebrationItem> items,
    List<Pigment?>? backgroundPigments,
    Widget? footer,
  }) => show(
    context,
    name: title,
    backgroundPigments: backgroundPigments,
    details: _CelebrationGrid(items: items, footer: footer),
  );
}

/// Cierra su diálogo al pasar [CompletionCelebration.duration].
class _AutoClose extends StatefulWidget {
  const _AutoClose({required this.child});

  final Widget child;

  @override
  State<_AutoClose> createState() => _AutoCloseState();
}

class _AutoCloseState extends State<_AutoClose> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(CompletionCelebration.duration, _close);
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    // Si hay algo encima, se quita solo la celebración.
    final navigator = Navigator.of(context);
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _CompletionCelebration extends StatelessWidget {
  const _CompletionCelebration({
    required this.name,
    required this.image,
    required this.backgroundPigments,
    required this.reduceMotion,
    this.details,
  });

  /// Lo que va debajo del emblema.
  final Widget? details;

  final String name;
  final Widget? image;
  final List<Pigment?>? backgroundPigments;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final emblemSize = math.min(
      280.0,
      math.min(
        screen.width * .68,
        screen.height * (details == null ? .55 : .4),
      ),
    );
    final emblem = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BounceDialogTitle(child: Text(name, textAlign: TextAlign.center)),
        if (image case final image?) ...[
          const SizedBox(height: 8),
          SizedBox.square(
            dimension: emblemSize,
            child: FruitEmblem(
              fruit: Semantics(image: true, label: name, child: image),
              showBottomWood: false,
              showChip: false,
            ),
          ),
        ],
        if (details case final details?) ...[
          const SizedBox(height: 8),
          details,
        ],
      ],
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

/// Cuántos van en cada renglón: hasta 10, los acomodos del gacha; con más, de
/// cuatro en cuatro.
List<int> _rows(int count) => switch (count) {
  4 => const [2, 2],
  5 => const [3, 2],
  6 => const [3, 3],
  7 => const [2, 3, 2],
  8 => const [3, 3, 2],
  9 => const [3, 3, 3],
  10 => const [2, 3, 3, 2],
  <= 3 => [count],
  _ => [for (var i = 0; i < count; i += 4) math.min(4, count - i)],
};

class _CelebrationGrid extends StatelessWidget {
  const _CelebrationGrid({required this.items, this.footer});

  final List<CelebrationItem> items;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final rows = _rows(items.length);
    // Que quepan a lo ancho y a lo alto, con el título (y lo de abajo).
    final tile = math.min(
      112.0,
      math.min(
        (screen.width - 24) / rows.reduce(math.max),
        (screen.height - (footer == null ? 200 : 270)) / rows.length / 1.3,
      ),
    );
    var next = 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final count in rows)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < count; i++)
                _CelebrationTile(items[next++], width: tile),
            ],
          ),
        if (footer case final footer?) ...[const SizedBox(height: 12), footer],
      ],
    );
  }
}

class _CelebrationTile extends StatelessWidget {
  const _CelebrationTile(this.item, {required this.width});

  final CelebrationItem item;
  final double width;

  @override
  Widget build(BuildContext context) {
    final plaque = Size(width - 4, (width - 4) * .4);
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: width * .9,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                FruitEmblem(
                  fruit: item.image,
                  showBottomWood: false,
                  showChip: false,
                ),
                if (item.badge case final badge?)
                  Positioned(top: 0, right: 0, child: badge(width * .34)),
              ],
            ),
          ),
          SizedBox.fromSize(
            size: plaque,
            child: WoodPlaque(
              size: WoodPlaqueSize.medium,
              variant: WoodPlaqueVariant.landscape640x256,
              dimensions: plaque,
              child: Text(
                item.name,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: FactoryPalette.plaqueText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Name treatment used inside the fruit details emblem.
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
      child: WoodPlaqueText.content(
        type: WoodPlaqueTextType.smallChip,
        text: text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.foreground,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
          height: 1,
        ),
        maxLines: 1,
        overflow: TextOverflow.clip,
        textAlign: TextAlign.center,
      ),
    ),
  );
}
