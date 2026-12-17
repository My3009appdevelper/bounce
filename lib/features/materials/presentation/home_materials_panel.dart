import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/factory_chrome.dart' show factoryPlaqueText;
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../factory/domain/progress.dart' show formatCompactMoney;
import '../../home/domain/home_simulation.dart';
import '../domain/home_material.dart';

/// Contador de diamantes de Home: un emblema redondo de madera (el mismo de
/// frutas y mascotas) con una pestañita para esconderla o
/// mostrarla.
class HomeMaterialsPanel extends StatelessWidget {
  const HomeMaterialsPanel({required this.simulation, super.key});

  static const emblemSize = 56.0;
  static const _spacing = 4.0;
  static const _tabSide = 32.0;

  final HomeSimulation simulation;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return ValueListenableBuilder<bool>(
      valueListenable: simulation.materialsPanelOpen,
      builder: (context, open, _) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 2),
            child: SizedBox.square(
              dimension: _tabSide,
              child: WoodPlaqueButton(
                key: const ValueKey('home-materials-tab'),
                tooltip: open
                    ? (spanish ? 'Esconder diamantes' : 'Hide diamonds')
                    : (spanish ? 'Mostrar diamantes' : 'Show diamonds'),
                onPressed: () => simulation.materialsPanelOpen.value = !open,
                size: WoodPlaqueSize.small,
                variant: WoodPlaqueConfig.editorAction,
                child: GameIcon(
                  open ? GameIcon.tabRight : GameIcon.tabLeft,
                  size: 24,
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.centerRight,
            child: open
                ? ValueListenableBuilder<int>(
                    valueListenable: simulation.materialsChanged,
                    builder: (context, _, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final material in const [HomeMaterial.diamante])
                          Padding(
                            padding: const EdgeInsets.only(bottom: _spacing),
                            child: _MaterialEmblem(
                              material: material,
                              amount: simulation.progress.material(material),
                              spanish: spanish,
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _MaterialEmblem extends StatelessWidget {
  const _MaterialEmblem({
    required this.material,
    required this.amount,
    required this.spanish,
  });

  final HomeMaterial material;
  final int amount;
  final bool spanish;

  @override
  Widget build(BuildContext context) {
    final label = formatCompactMoney(amount);
    return Semantics(
      label: '${material.name(spanish)}: $label',
      excludeSemantics: true,
      child: Tooltip(
        message: material.name(spanish),
        child: SizedBox.square(
          dimension: HomeMaterialsPanel.emblemSize,
          child: FruitEmblem(
            key: ValueKey('home-material-${material.id}'),
            fruit: Image.asset(
              material.asset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
            plaque: Text(label, maxLines: 1),
            showCaptionBelowCircle: true,
          ),
        ),
      ),
    );
  }
}
