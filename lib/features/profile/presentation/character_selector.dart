import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../friends/home_visitors.dart';

/// Emblemas deslizables para elegir con qué personaje me ven mis amigos.
class CharacterSelector extends StatelessWidget {
  const CharacterSelector({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.spanish,
  });

  static const size = 63.0;

  final int selected;

  /// `null` mientras se guarda: no se puede cambiar.
  final ValueChanged<int>? onSelected;
  final bool spanish;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) => SingleChildScrollView(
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
            for (final character in visitorCharacters)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _emblem(character),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _emblem(int character) {
    final chosen = character == selected;
    return Semantics(
      button: true,
      selected: chosen,
      label: spanish ? 'Personaje $character' : 'Character $character',
      child: GestureDetector(
        key: ValueKey('profile-character-$character'),
        behavior: HitTestBehavior.opaque,
        onTap: onSelected == null ? null : () => onSelected!(character),
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              WoodPlaque(
                size: WoodPlaqueSize.mega,
                dimensions: const Size.square(size),
                variant: WoodPlaqueConfig.petEmblem,
                contentInsets: EdgeInsets.zero,
                fitChild: false,
                child: Center(
                  child: FractionallySizedBox(
                    widthFactor: .82,
                    heightFactor: .82,
                    // La tira es de cuadros cuadrados: recortada por la
                    // izquierda queda solo el primero.
                    child: Image.asset(
                      visitorAsset(character),
                      fit: BoxFit.cover,
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                ),
              ),
              if (chosen) ...[
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: FactoryPalette.plaqueText,
                        width: 2.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const Positioned(
                  right: 2,
                  top: 2,
                  child: const GameIcon(GameIcon.check, size: 20),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
