import 'package:flutter/material.dart';

import '../../artwork_panel.dart';
import '../../construction_picture.dart';
import '../../factory_progress_bar.dart';
import '../../fruit_palette.dart';
import '../../progress.dart';
import '../../special_ball_badge.dart';
import '../../core/services/supabase_service.dart';

import 'models/community_room.dart';

class CommunityRoomCard extends StatelessWidget {
  const CommunityRoomCard({
    super.key,
    required this.room,
    required this.progress,
    required this.myBalls,
    this.onTap,
  });

  final CommunityRoom room;
  final double progress;
  final int? myBalls;
  final VoidCallback? onTap;

  Widget _image() {
    final path = room.artwork.imagePath;
    if (room.status == 'loading') return const SizedBox.expand();

    Widget error(BuildContext context, Object error, StackTrace? stack) =>
        const Center(child: Icon(Icons.image_not_supported_outlined));

    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
        errorBuilder: error,
      );
    }

    final uri = Uri.tryParse(path);

    const bucket = String.fromEnvironment('COMMUNITY_ARTWORK_BUCKET');

    final url = uri?.scheme == 'https'
        ? path
        : bucket.isNotEmpty && SupabaseService.isReady
        ? SupabaseService.client.storage.from(bucket).getPublicUrl(path)
        : null;

    if (url == null) {
      return const Center(child: Icon(Icons.image_not_supported_outlined));
    }

    return Image.network(
      url,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      errorBuilder: error,
    );
  }

  Widget _construction(double fraction) {
    final w = room.artwork.width;
    final h = room.artwork.height;
    final cells = (w * h * fraction).floor();

    return WoodPlaque(
      square: true,
      child: SizedBox.square(
        dimension: 100,
        child: Center(
          child: AspectRatio(
            aspectRatio: w > 0 && h > 0 ? w / h : 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Sombra de la construcción.
                ColorFiltered(colorFilter: constructionShadow, child: _image()),

                // Construcción de abajo hacia arriba.
                if (w > 0 && h > 0)
                  ClipPath(
                    clipper: ConstructionClipper(w, h, cells),
                    clipBehavior: Clip.hardEdge,
                    child: _image(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _information(BuildContext context, double fraction) {
    final theme = Theme.of(context);
    final done = (room.target * fraction).floor();

    return AspectRatio(
      aspectRatio: 2,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth;
          final h = bounds.maxHeight;
          final badgeSize = h * .36;

          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              // Fondo rectangular de madera.
              Image.asset(
                'assets/images/placa-madera-mediana.png',
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
              ),

              // Título de la construcción.
              Positioned(
                left: w * .10,
                right: w * .10,
                top: h * .32,
                height: h * .18,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      room.artwork.name,
                      maxLines: 1,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: FactoryPalette.plaqueText,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),

              // Emblema de bolas especiales.
              Positioned(
                top: -h * .04,
                right: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _metricBadge(
                      context,
                      Icons.groups_rounded,
                      room.playerCount == null
                          ? '—'
                          : formatCompactQuantity(room.playerCount!),
                      badgeSize,
                      'Players / Jugadores',
                    ),
                    const SizedBox(width: 2),
                    SpecialBallBadge(
                      count: room.ballCount,
                      size: badgeSize,
                      total: true,
                    ),
                  ],
                ),
              ),

              // Barra de progreso y píxeles en la misma línea.
              Positioned(
                left: w * .10,
                right: w * .10,
                top: h * .53,
                height: h * .105,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Barra de progreso.
                    Expanded(
                      flex: 6,
                      child: FactoryProgressBar(
                        value: fraction,
                        height: h * .105,
                      ),
                    ),

                    const SizedBox(width: 6),

                    // Píxeles construidos y requeridos.
                    Expanded(
                      flex: 4,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            room.status == 'loading'
                                ? '—'
                                : '${formatWholeNumber(done)} / '
                                      '${formatWholeNumber(room.target.toInt())} px',
                            maxLines: 1,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: FactoryPalette.plaqueText,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _metricBadge(
    BuildContext context,
    IconData icon,
    String value,
    double size,
    String label,
  ) => Tooltip(
    message: '$label: $value',
    child: SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Image.asset(
            'assets/images/aro-bola-especial.webp',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          Center(
            child: Icon(
              icon,
              size: size * .48,
              color: FactoryPalette.plaqueText,
            ),
          ),
          Positioned(
            bottom: -2,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: FactoryPalette.woodShadow.withValues(alpha: .85),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: FactoryPalette.plaqueText,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fraction = progress.isFinite
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Marco cuadrado de construcción.
            Expanded(flex: 4, child: _construction(fraction)),

            const SizedBox(width: 6),

            // Marco rectangular de información.
            Expanded(flex: 9, child: _information(context, fraction)),
          ],
        ),
      ),
    );
  }
}

String formatCommunityRate(double rate) => rate > 0 && rate < .01
    ? "<0.01"
    : rate < 1000
    ? rate.toStringAsFixed(2)
    : formatCompactQuantity(rate.round());
