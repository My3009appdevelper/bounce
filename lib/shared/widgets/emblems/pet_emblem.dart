import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../rendering/construction_picture.dart';
import '../../../features/pets/catalog/pet_catalog.dart';

/// Reusable pet emblem with its construction progress and availability state.
class PetEmblem extends StatelessWidget {
  const PetEmblem({
    required this.pet,
    required this.construction,
    required this.available,
    required this.size,
    required this.onTap,
    super.key,
  });

  final PetDefinition pet;
  final ValueListenable<int> construction;
  final bool available;
  final double size;
  final VoidCallback onTap;

  Widget _petImage() => Image.asset(
    pet.constructionAsset,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {
      if (!available) return;
      onTap();
    },
    child: SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/marcos/marco_circular'
            '${pet.frameIndex % 5 + 1}.webp',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          ValueListenableBuilder<int>(
            valueListenable: construction,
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
                            child: _petImage(),
                          ),
                          ClipPath(
                            clipper: ConstructionClipper(
                              pet.constructionWidth,
                              pet.constructionHeight,
                              pet.revealedCells(pixels),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: _petImage(),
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
                  if (!available)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Icon(
                            Icons.lock_rounded,
                            size: 18,
                            color: Colors.white,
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
  );
}
