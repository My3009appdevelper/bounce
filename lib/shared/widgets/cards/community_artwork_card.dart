import 'package:flutter/material.dart';

import '../progress/factory_progress_bar.dart';
import '../wood_plaque.dart';
import '../wood_plaque_text.dart';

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
    return WoodPlaqueText(
      type: showProgress
          ? WoodPlaqueTextType.communityProgressTitle
          : WoodPlaqueTextType.communityCompleteTitle,
      size: WoodPlaqueSize.large,
      text: title,
      footer: showProgress
          ? FactoryProgressBar(
              value: progress,
              height: WoodPlaqueSize.large.rectangleWidth / 2.5 * .17,
              showPercentage: false,
            )
          : null,
      contentInsets: EdgeInsets.zero,
    );
  }
}
