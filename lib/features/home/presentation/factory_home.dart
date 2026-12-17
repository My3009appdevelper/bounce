import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../shared/artwork/artwork_panel.dart'
    show ArtworkDialog, PixelPicture;
import 'home_bounces.dart' show HomeBounces;
import 'home_pet_strip.dart';
import 'home_pets.dart';
import '../../factory/domain/progress.dart';
import '../../floors/game_floor_catalog.dart';
import '../../gacha/domain/gacha.dart';
import '../../gacha/presentation/gacha_dialog.dart';
import '../../gacha/data/gacha_machine_layout_repository.dart';
import '../../gacha/domain/gacha_machine_layout.dart';
import '../../gacha/presentation/gacha_machine_prop.dart';
import '../../gacha/presentation/orb_dialog.dart';
import '../../gacha/presentation/orb_view.dart';
import '../domain/home_simulation.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';

class FactoryHome extends StatefulWidget {
  const FactoryHome(
    this.progress, {
    required this.active,
    required this.floor,
    required this.simulation,
    required this.workingCommunityPetIds,
    this.pageAnimation,
    this.onGacha,
    super.key,
  });

  /// Tocar la máquina de gacha. Sin esto no se dibuja.
  final VoidCallback? onGacha;

  final Progress progress;
  final HomeSimulation simulation;
  final GameFloorDefinition floor;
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

  static const _specialBallFrameSize = 54.0;
  static const _orbFrameSize = 68.0;
  static const _specialBallRowHeight = _orbFrameSize;
  static const double _specialBallSpacing = 2;

  /// Lo que baja el corral, para que la placa de misiones no tape su madera.
  static const _corralDrop = 24.0;

  /// Lo que queda bajo la fila de bolas.
  static const _ballsBottom = 4.0;

  @override
  void initState() {
    super.initState();
    if (widget.onGacha != null) {
      unawaited(GachaMachineLayoutRepository.instance.load());
    }
  }

  List<HomeSpecialBall> get _specialBallEmblems {
    final byArtwork = <String, HomeSpecialBall>{};
    for (final ball in widget.simulation.ballsForFloor(widget.floor.id)) {
      final current = byArtwork[ball.id];
      if (current == null || ball.level > current.level) {
        byArtwork[ball.id] = ball;
      }
    }
    // Los orbes van primero, para que se vean sin deslizar la fila.
    return [
      ...byArtwork.values.where((ball) => ball.orb != null),
      ...byArtwork.values.where((ball) => ball.orb == null),
    ];
  }

  Widget _specialBallButton(HomeSpecialBall ball) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final art = ball.art!;
    return Tooltip(
      message: art.name(spanish),
      child: SizedBox.square(
        dimension: _specialBallFrameSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('home-special-ball-${widget.floor.id}-${art.id}'),
            onTap: () =>
                ArtworkDialog.showSpecialBall(context, art, ball.level),
            borderRadius: BorderRadius.circular(_specialBallFrameSize / 2),
            child: FruitEmblem(
              fruit: PixelPicture(art, (pigment) => art.requirements[pigment]!),
              showBottomWood: false,
              showChip: false,
            ),
          ),
        ),
      ),
    );
  }

  /// El orbe del piso, con su diálogo al tocarlo.
  Widget _orbButton(HomeSpecialBall ball) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final orb = ball.orb!;
    return Tooltip(
      message: orb.definition.name(spanish),
      child: SizedBox.square(
        dimension: _orbFrameSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('home-orb-emblem-${orb.floorId}'),
            onTap: () => showOrbDetails(context, ball),
            borderRadius: BorderRadius.circular(_orbFrameSize / 2),
            child: OrbView(orb.definition, tier: orb.tier),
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
                      horizontal: _specialBallSpacing / 2 + 1,
                    ),
                    child: ball.orb == null
                        ? _specialBallButton(ball)
                        : _orbButton(ball),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// La máquina de boletos del jardín, con su botón de boletos encima.
  Widget _garden() => ClipRect(
    child: ValueListenableBuilder<GachaMachineLayout>(
      valueListenable: GachaMachineLayoutRepository.instance.layout,
      builder: (context, layout, _) => HomePets(
        simulation: widget.simulation,
        pets: widget.floor.pets,
        workingCommunityPetIds: widget.workingCommunityPetIds,
        active: widget.active,
        pageAnimation: widget.pageAnimation,
        prop: widget.onGacha == null
            ? null
            : (area) => gachaMachineProp(
                layout,
                area,
                onTap: widget.onGacha,
                signHeight: GachaButton.size.height,
                sign: ValueListenableBuilder<int>(
                  valueListenable: widget.simulation.repaint,
                  builder: (context, _, _) => GachaButton(
                    key: const ValueKey('gacha-button'),
                    tickets: widget.progress.availableTickets,
                    onTap: widget.onGacha!,
                  ),
                ),
              ),
      ),
    ),
  );

  /// El corral donde rebotan las bolas, con el marco del piso.
  Widget _corral(Size tab) {
    final frame = HomeSimulation.corralFrame(tab);
    final w = frame.width;
    final h = frame.height;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Center(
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
      ),
    );
  }

  /// De arriba abajo: el corral, las mascotas, el jardín con la máquina de
  /// boletos y, al pie, las bolas especiales.
  @override
  Widget build(BuildContext context) {
    super.build(context);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final height = bounds.maxHeight;

        final corralHeight = HomeSimulation.corralHeight(Size(width, height));
        final stripTop = _corralDrop + corralHeight - 20;
        const ballsHeight = _specialBallRowHeight + _ballsBottom;

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            // El césped de todo lo que hay bajo el corral. Va antes que él
            // porque el marco baja un poco encima.
            Positioned(
              left: 0,
              right: 0,
              top: corralHeight,
              bottom: 0,
              child: Image(
                image: AssetImage(widget.floor.groundAsset),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.none,
              ),
            ),
            Positioned(
              left: 0,
              top: _corralDrop,
              width: width,
              height: corralHeight,
              child: _corral(Size(width, height)),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: stripTop + HomePetStrip.height,
              bottom: ballsHeight,
              child: _garden(),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: stripTop,
              height: HomePetStrip.height,
              child: HomePetStrip(
                simulation: widget.simulation,
                workingCommunityPetIds: widget.workingCommunityPetIds,
                floor: widget.floor,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: _ballsBottom,
              height: _specialBallRowHeight,
              child: ValueListenableBuilder<int>(
                valueListenable: widget.simulation.roster,
                builder: (context, _, _) => _specialBallOptions(),
              ),
            ),
          ],
        );
      },
    );
  }
}
