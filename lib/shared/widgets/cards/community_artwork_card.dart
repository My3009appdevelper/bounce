import 'package:flutter/material.dart';

import '../../artwork/fruit_palette.dart';
import '../progress/factory_progress_bar.dart';
import '../wood_plaque.dart';

/// Shared composition for a community artwork, its indicators and progress.
class CommunityArtworkCard extends StatelessWidget {
  static const double cardWidth = 200;

  static double get cardHeight {
    final plaqueHeight = WoodPlaqueSize.large.rectangleHeight;
    return cardWidth * .31 * .55 +
        cardWidth +
        plaqueHeight -
        plaqueHeight * .42;
  }

  const CommunityArtworkCard({
    super.key,
    required this.title,
    required this.progress,
    required this.construction,
    required this.playerIndicator,
    required this.workerIndicator,
    this.showProgress = true,
    this.onTap,
  });

  final String title;
  final double progress;
  final Widget construction;
  final Widget playerIndicator;
  final Widget workerIndicator;
  final bool showProgress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = progress.isFinite
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final width = cardWidth;
    final badgeSize = width * .31;
    final plaqueWidth = WoodPlaqueSize.large.rectangleWidth;
    final plaqueHeight = WoodPlaqueSize.large.rectangleHeight;
    final badgeInset = badgeSize * .55;
    final plaqueOverlap = plaqueHeight * .42;
    return SizedBox(
      width: cardWidth,
      height: cardHeight,
      child: Padding(
        padding: EdgeInsets.only(top: badgeInset),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox.square(dimension: width, child: construction),
              Positioned(
                top: -badgeSize * .15,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    playerIndicator,
                    const SizedBox(width: 4),
                    workerIndicator,
                  ],
                ),
              ),
              Positioned(
                left: (width - plaqueWidth) / 2,
                right: (width - plaqueWidth) / 2,
                top: width - plaqueOverlap,
                child: _information(title: title, progress: fraction),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _information({required String title, required double progress}) {
    return WoodPlaque(
      size: WoodPlaqueSize.large,
      contentInsets: EdgeInsets.zero,
      fitChild: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth;
          final h = bounds.maxHeight;

          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                left: w * .10,
                right: w * .10,
                top: showProgress ? h * .29 : 0,
                bottom: showProgress ? h * .46 : 0,
                child: Align(
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: FactoryPalette.plaqueText,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
              if (showProgress)
                Positioned(
                  left: w * .12,
                  right: w * .12,
                  top: h * .50,
                  height: h * .17,
                  child: FactoryProgressBar(value: progress, height: h * .17),
                ),
            ],
          );
        },
      ),
    );
  }
}
