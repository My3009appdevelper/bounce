import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'artwork_panel.dart';
import 'pixel_art.dart';
import 'progress.dart';

class CollectionPage extends StatelessWidget {
  const CollectionPage(this.progress, {super.key});

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    bool collected(PixelArt art) => progress.isArtworkComplete(art);

    return CustomScrollView(
      key: const PageStorageKey('collection'),
      slivers: [
        for (final (index, floor) in progress.catalog.floors.indexed) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(0, 22, 0, 10),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 34,
                    child: CustomPaint(
                      painter: _ArenaIcon(floor.products.first.sides, colors),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${spanish ? 'Nivel' : 'Level'} ${index + 1}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '${floor.products.where(collected).length}/${floor.products.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverGrid.builder(
            itemCount: floor.products.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 136,
              mainAxisExtent: 108,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final art = floor.products[index];
              final unlocked = collected(art);
              int pixels(Pigment pigment) => art.requirements[pigment]!;
              final name = art.name(spanish);
              return Semantics(
                label: unlocked
                    ? name
                    : (spanish ? 'Obra por descubrir' : 'Undiscovered artwork'),
                excludeSemantics: true,
                button: unlocked,
                onTap: unlocked
                    ? () => ArtworkDialog.showPreview(context, art, pixels)
                    : null,
                child: Material(
                  borderRadius: BorderRadius.circular(14),
                  color: colors.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: unlocked
                        ? () => ArtworkDialog.showPreview(context, art, pixels)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Center(
                              child: SizedBox.square(
                                dimension: 58,
                                child: PixelPicture(
                                  art,
                                  pixels,
                                  silhouette: unlocked
                                      ? null
                                      : Color.lerp(
                                          colors.outlineVariant,
                                          colors.outline,
                                          .34,
                                        ),
                                ),
                              ),
                            ),
                          ),
                          if (unlocked)
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }
}

class _ArenaIcon extends CustomPainter {
  const _ArenaIcon(this.sides, this.colors);

  final int sides;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .37;
    final path = Path()
      ..addPolygon([
        for (var i = 0; i < sides; i++)
          center +
              Offset.fromDirection(
                i * 2 * math.pi / sides - math.pi / 2,
                radius,
              ),
      ], true);
    canvas.drawPath(path, Paint()..color = colors.primaryContainer);
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_ArenaIcon oldDelegate) =>
      oldDelegate.sides != sides || oldDelegate.colors != colors;
}
