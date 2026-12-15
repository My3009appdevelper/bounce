import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../shared/artwork/artwork_panel.dart'
    show ArtworkDialog, PixelPicture;
import 'home_bounces.dart' show HomeBounces;
import 'home_pets.dart';
import '../../pets/presentation/pet_progress_dialog.dart';
import '../../factory/domain/progress.dart';
import '../domain/home_floor_catalog.dart';
import '../domain/home_simulation.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/emblems/pet_emblem.dart';

class FactoryHome extends StatefulWidget {
  const FactoryHome(
    this.progress, {
    required this.active,
    required this.floor,
    required this.simulation,
    required this.workingCommunityPetIds,
    this.pageAnimation,
    super.key,
  });

  final Progress progress;
  final HomeSimulation simulation;
  final HomeFloorDefinition floor;
  final ValueListenable<Set<String>> workingCommunityPetIds;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  State<FactoryHome> createState() => _FactoryHomeState();
}

class _FactoryHomeState extends State<FactoryHome>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const _petFrameSize = 56.0 * 1.12;
  static const _petRowHeight = _petFrameSize;
  static const _specialBallFrameSize = 54.0;
  static const _specialBallRowHeight = _specialBallFrameSize;
  static const double _frameSpacing = 8;
  static const double _specialBallSpacing = 2;

  List<HomeSpecialBall> get _specialBallEmblems {
    final byArtwork = <String, HomeSpecialBall>{};
    for (final ball in widget.simulation.ballsForFloor(widget.floor.id)) {
      final current = byArtwork[ball.art.id];
      if (current == null || ball.level > current.level) {
        byArtwork[ball.art.id] = ball;
      }
    }
    return byArtwork.values.toList(growable: false);
  }

  Widget _petOptions() => LayoutBuilder(
    builder: (context, viewport) => SizedBox(
      height: _petRowHeight,
      child: SingleChildScrollView(
        key: const ValueKey('home-pet-emblems-scroll'),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: viewport.maxWidth),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final pet in widget.floor.pets)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _frameSpacing / 2,
                  ),
                  child: PetEmblem(
                    pet: pet,
                    construction: widget.simulation.constructionFor(pet),
                    available: widget.simulation.isAvailable(pet),
                    size: _petFrameSize,
                    onTap: () =>
                        showPetProgress(context, widget.simulation, pet),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _specialBallButton(HomeSpecialBall ball) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final name = ball.art.name(spanish);
    return Tooltip(
      message: name,
      child: SizedBox(
        width: _specialBallFrameSize + _specialBallSpacing,
        height: _specialBallRowHeight,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey(
              'home-special-ball-${widget.floor.id}-${ball.art.id}',
            ),
            onTap: () =>
                ArtworkDialog.showSpecialBall(context, ball.art, ball.level),
            borderRadius: BorderRadius.circular(_specialBallFrameSize / 2),
            child: SizedBox.square(
              dimension: _specialBallFrameSize,
              child: FruitEmblem(
                fruit: PixelPicture(
                  ball.art,
                  (pigment) => ball.art.requirements[pigment]!,
                ),
                showBottomWood: false,
                showChip: false,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _specialBallOptions() => LayoutBuilder(
    builder: (context, viewport) {
      final specialBalls = _specialBallEmblems;
      return SizedBox(
        height: _specialBallRowHeight,
        child: SingleChildScrollView(
          key: const ValueKey('home-fruit-emblems-scroll'),
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: viewport.maxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final ball in specialBalls)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _specialBallSpacing / 2,
                    ),
                    child: _specialBallButton(ball),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final height = bounds.maxHeight;

        // Distribución del Hogar.
        final corralHeight = HomeSimulation.corralHeight(Size(width, height));
        final gardenHeight = height - corralHeight;

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            // ==========================================
            // ZONA SUPERIOR: CORRAL DE BOLAS ESPECIALES
            // ==========================================
            Positioned(
              top: 0,
              left: 0,
              width: width,
              height: corralHeight,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: LayoutBuilder(
                  builder: (context, corralBounds) {
                    final frame = HomeSimulation.corralFrame(
                      Size(width, height),
                    );
                    final w = frame.width;
                    final h = frame.height;

                    return Center(
                      child: SizedBox(
                        width: w,
                        height: h,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Marco decorativo del jardín.
                            IgnorePointer(
                              child: Image(
                                image: AssetImage(widget.floor.fenceAsset),
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.none,
                              ),
                            ),

                            // Área interior de rebote.
                            Positioned(
                              left: w * (210 / 1671),
                              right: w * (210 / 1671),
                              top: h * (215 / 941),
                              bottom: h * (205 / 941),
                              child: ClipRect(
                                child: HomeBounces(
                                  widget.simulation,
                                  floorId: widget.floor.id,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // ==========================================
            // ZONA INFERIOR: MASCOTAS SOBRE EL CÉSPED
            // ==========================================
            Positioned(
              top: corralHeight,
              left: 0,
              width: width,
              height: gardenHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    image: AssetImage(widget.floor.groundAsset),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.none,
                  ),
                  ClipRect(
                    child: HomePets(
                      simulation: widget.simulation,
                      pets: widget.floor.pets,
                      workingCommunityPetIds: widget.workingCommunityPetIds,
                      active: widget.active,
                      pageAnimation: widget.pageAnimation,
                    ),
                  ),
                ],
              ),
            ),

            // Emblemas de bolas especiales arriba de la valla.
            Positioned(
              left: 0,
              right: 0,
              top: math.max(
                8.0,
                corralHeight / 2 -
                    HomeSimulation.corralFrame(Size(width, height)).height *
                        .42 -
                    (_specialBallRowHeight / 2),
              ),
              child: Center(
                child: ValueListenableBuilder<int>(
                  valueListenable: widget.simulation.roster,
                  builder: (context, _, child) => _specialBallOptions(),
                ),
              ),
            ),

            // Círculos de mascotas debajo de la valla.
            Positioned(
              left: 0,
              right: 0,
              top:
                  corralHeight / 2 +
                  HomeSimulation.corralFrame(Size(width, height)).height * .4 -
                  (_petRowHeight / 2),
              child: Center(
                child: ValueListenableBuilder<int>(
                  valueListenable: widget.simulation.unlockedPets,
                  builder: (context, _, child) => _petOptions(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
