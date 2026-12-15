import 'package:flutter/material.dart';

import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_text.dart';
import '../../shared/widgets/progress/factory_progress_bar.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/cards/community_artwork_card.dart';
import '../factory/domain/progress.dart';
import '../../shared/widgets/indicators/circular_indicator.dart';

import 'community_artwork_construction.dart';
import 'models/community_room.dart';

class CommunityRoomCard extends StatelessWidget {
  static const double headerWidth = 48.0 * 3 + 112.0 + 12.0;
  static const double headerHeight = 64.0;
  // Posición ajustable para unir la barra al borde visible de la placa.
  static const double _progressBarTop = 46.0;

  const CommunityRoomCard({
    super.key,
    required this.room,
    required this.progress,
    this.constructionPlaqueVariant = WoodPlaqueConfig.communityRoomConstruction,
    this.onPlayersTap,
    this.onPetsTap,
    this.onTap,
  });

  final CommunityRoom room;
  final double progress;
  final WoodPlaqueVariant constructionPlaqueVariant;
  final VoidCallback? onPlayersTap;
  final VoidCallback? onPetsTap;
  final VoidCallback? onTap;

  Widget _construction(double fraction) {
    final petCount = room.petCount ?? 0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        WoodPlaque(
          size: WoodPlaqueSize.medium,
          variant: constructionPlaqueVariant,
          contentInsets: const EdgeInsets.all(4),
          fitChild: false,
          child: CommunityArtworkConstruction(
            imagePath: room.artwork.imagePath,
            width: room.artwork.width,
            height: room.artwork.height,
            progress: fraction,
          ),
        ),
        if (petCount > 0)
          Positioned(
            right: 1,
            bottom: 1,
            child: _CommunityWorkingIndicator(size: 18, count: petCount),
          ),
      ],
    );
  }

  Widget _information(BuildContext context) {
    final theme = Theme.of(context);

    return WoodPlaque(
      size: WoodPlaqueSize.medium,
      contentInsets: EdgeInsets.zero,
      variant: WoodPlaqueConfig.communityRoomInformation,
      fitChild: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: WoodPlaqueText.content(
              type: WoodPlaqueTextType.primaryTitle,
              text: room.artwork.name,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                color: FactoryPalette.plaqueText,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _indicatorPlaque(Widget indicator, {VoidCallback? onTap}) =>
      SizedBox.square(
        dimension: WoodPlaqueSize.medium.squareSide,
        child: InkWell(
          onTap: onTap,
          child: WoodPlaque(
            size: WoodPlaqueSize.medium,
            variant: WoodPlaqueConfig.communityRoomIndicator,
            contentInsets: EdgeInsets.zero,
            fitChild: false,
            child: Center(child: indicator),
          ),
        ),
      );

  Widget _metricBadge(
    BuildContext context,
    IconData icon,
    String value,
    double size,
    String label,
  ) =>
      _CommunityMetricBadge(icon: icon, value: value, size: size, label: label);

  @override
  Widget build(BuildContext context) {
    final fraction = progress.isFinite
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;

    final indicatorSize = 32.0;
    final playerIndicator = _metricBadge(
      context,
      Icons.groups_rounded,
      room.playerCount == null ? '—' : formatCompactQuantity(room.playerCount!),
      indicatorSize,
      'Players / Jugadores',
    );
    final petIndicator = _CommunityMetricBadge(
      icon: Icons.pets_rounded,
      value: room.petCount == null
          ? '—'
          : formatCompactQuantity(room.petCount!),
      size: indicatorSize,
      label: Localizations.localeOf(context).languageCode == 'es'
          ? 'Mascotas'
          : 'Pets',
    );

    return SizedBox(
      width: headerWidth,
      height: headerHeight,
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: WoodPlaqueSize.medium.squareSide,
              child: _construction(fraction),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: WoodPlaqueSize.medium.rectangleWidth,
              height: headerHeight,
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: WoodPlaqueSize.medium.rectangleHeight,
                    child: _information(context),
                  ),
                  if (room.status != 'completed' && fraction < 1)
                    Positioned(
                      top: _progressBarTop,
                      left: 0,
                      right: 0,
                      child: FactoryProgressBar(
                        value: fraction,
                        height: 8,
                        decimals: 0,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            _indicatorPlaque(playerIndicator, onTap: onPlayersTap),
            const SizedBox(width: 4),
            _indicatorPlaque(petIndicator, onTap: onPetsTap),
          ],
        ),
      ),
    );
  }
}

class CommunityCatalogRoomCard extends StatelessWidget {
  const CommunityCatalogRoomCard({
    super.key,
    required this.room,
    required this.progress,
    this.constructionPlaqueVariant =
        WoodPlaqueConfig.communityCatalogConstruction,
    this.showProgress = true,
    this.onTap,
  });

  final CommunityRoom room;
  final double progress;
  final WoodPlaqueVariant constructionPlaqueVariant;
  final bool showProgress;
  final VoidCallback? onTap;

  Widget _construction(double fraction) {
    final petCount = room.petCount ?? 0;
    return WoodPlaque(
      size: WoodPlaqueSize.mega,
      variant: constructionPlaqueVariant,
      contentInsets: EdgeInsets.zero,
      fitChild: false,
      child: LayoutBuilder(
        builder: (context, bounds) => Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: bounds.maxWidth * .13,
              right: bounds.maxWidth * .13,
              top: bounds.maxHeight * .13,
              bottom: bounds.maxHeight * .13,
              child: CommunityArtworkConstruction(
                imagePath: room.artwork.imagePath,
                width: room.artwork.width,
                height: room.artwork.height,
                progress: fraction,
              ),
            ),
            if (petCount > 0)
              Positioned(
                right: bounds.maxWidth * .09,
                bottom: bounds.maxHeight * .09,
                child: _CommunityWorkingIndicator(
                  size: bounds.maxWidth * .20,
                  count: petCount,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fraction = progress.isFinite
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final badgeSize = CommunityArtworkCard.cardWidth * .31;
    return CommunityArtworkCard(
      title: room.artwork.name,
      progress: fraction,
      construction: _construction(fraction),
      showProgress: showProgress,
      playerIndicator: _CommunityMetricBadge(
        icon: Icons.groups_rounded,
        value: room.playerCount == null
            ? '—'
            : formatCompactQuantity(room.playerCount!),
        size: badgeSize,
        label: 'Players / Jugadores',
      ),
      workerIndicator: _CommunityPetBadge(room: room, size: badgeSize),
      onTap: onTap,
    );
  }
}

class _CommunityMetricBadge extends StatelessWidget {
  const _CommunityMetricBadge({
    required this.icon,
    required this.value,
    required this.size,
    required this.label,
  });

  final IconData icon;
  final String value;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) => CircularIndicator(
    size: size,
    tooltip: '$label: $value',
    child: Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Center(
          child: Icon(icon, size: size * .48, color: FactoryPalette.plaqueText),
        ),
        Positioned(
          top: -3,
          right: -5,
          child: WoodPlaqueText(
            type: WoodPlaqueTextType.smallChip,
            text: value,
            size: WoodPlaqueSize.small,
            dimensions: Size(size * .76, size * .30),
            contentInsets: EdgeInsets.symmetric(
              horizontal: size * .06,
              vertical: size * .015,
            ),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: FactoryPalette.plaqueText,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CommunityPetBadge extends StatelessWidget {
  const _CommunityPetBadge({required this.room, required this.size});

  final CommunityRoom room;
  final double size;

  @override
  Widget build(BuildContext context) => _CommunityMetricBadge(
    icon: Icons.pets_rounded,
    value: room.petCount == null ? '—' : formatCompactQuantity(room.petCount!),
    size: size,
    label: Localizations.localeOf(context).languageCode == 'es'
        ? 'Mascotas'
        : 'Pets',
  );
}

class _CommunityWorkingIndicator extends StatelessWidget {
  const _CommunityWorkingIndicator({required this.size, required this.count});

  final double size;
  final int count;

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';

    final tooltip = es ? '$count mascotas trabajando' : '$count pets working';

    return CircularIndicator(
      size: size,
      tooltip: tooltip,
      child: Icon(
        Icons.construction_rounded,
        size: size * .48,
        color: FactoryPalette.plaqueText,
      ),
    );
  }
}

String formatCommunityRate(double rate) => rate > 0 && rate < .01
    ? "<0.01"
    : rate < 1000
    ? rate.toStringAsFixed(2)
    : formatCompactQuantity(rate.round());
