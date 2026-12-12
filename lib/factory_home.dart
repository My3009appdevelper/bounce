import 'construction_picture.dart';
import 'pet_progress_dialog.dart';
import 'package:flutter/material.dart';

import 'home_bounces.dart';
import 'home_pets.dart';
import 'pet_catalog.dart';
import 'progress.dart';
import 'home_simulation.dart';

class FactoryHome extends StatefulWidget {
  const FactoryHome(
    this.progress, {
    required this.active,
    required this.simulation,
    this.pageAnimation,
    super.key,
  });

  final Progress progress;
  final HomeSimulation simulation;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  State<FactoryHome> createState() => _FactoryHomeState();
}

class _FactoryHomeState extends State<FactoryHome>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  int _selectedFrame = 0;

  static const int _frameCount = 5;
  static const double _frameSize = 56;
  static const double _frameSpacing = 8;

  Widget _petImage(PetDefinition pet) => Image.asset(
    pet.constructionAsset,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );

  Widget _gardenOptions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_frameCount, (index) {
        final selected = _selectedFrame == index;
        final pet = petForFrame(index);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: _frameSpacing / 2),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (pet == null) return;
              widget.simulation.selectPet(pet);
              setState(() {
                _selectedFrame = index;
              });
              showPetProgress(context, widget.simulation, pet);
            },
            child: AnimatedScale(
              scale: selected ? 1.12 : 1.0,
              duration: const Duration(milliseconds: 150),
              child: SizedBox(
                width: _frameSize,
                height: _frameSize,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/marcos/marco_circular${index + 1}.png',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                    if (pet != null)
                      ValueListenableBuilder<int>(
                        valueListenable: widget.simulation.constructionFor(pet),
                        builder: (context, pixels, _) {
                          final level = pet.levelAt(pixels);
                          return Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              Center(
                                child: FractionallySizedBox(
                                  widthFactor: .72,
                                  heightFactor: .72,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ColorFiltered(
                                        colorFilter: constructionShadow,
                                        child: _petImage(pet),
                                      ),
                                      ClipPath(
                                        clipper: ConstructionClipper(
                                          pet.constructionWidth,
                                          pet.constructionHeight,
                                          pet.revealedCells(pixels),
                                        ),
                                        clipBehavior: Clip.hardEdge,
                                        child: _petImage(pet),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -2,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF59351F),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Lv. $level',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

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
                            const IgnorePointer(
                              child: Image(
                                image: AssetImage(
                                  'assets/images/marcos/marco_jardin1.png',
                                ),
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
                                child: HomeBounces(widget.simulation),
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
            // ZONA INFERIOR: MASCOTAS Y DECORACIONES
            // ==========================================
            Positioned(
              top: corralHeight,
              left: 0,
              width: width,
              height: gardenHeight,
              child: ClipRect(
                child: HomePets(
                  simulation: widget.simulation,
                  active: widget.active,
                  pageAnimation: widget.pageAnimation,
                ),
              ),
            ),

            // Opciones circulares del corral.
            Positioned(
              left: 0,
              right: 0,
              top:
                  corralHeight / 2 +
                  HomeSimulation.corralFrame(Size(width, height)).height * .4 -
                  (_frameSize / 2),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _gardenOptions(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
