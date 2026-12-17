import 'package:flutter/material.dart';

import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

/// Placa cuadrada de una característica, del mismo tamaño en las frutas, las
/// parcelas, las mascotas y el premio de los boletos.
class StatPlaque extends StatelessWidget {
  const StatPlaque({required this.children, super.key});

  static const side = 88.0;
  static const gap = 6.0;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: side,
    child: WoodPlaque(
      size: WoodPlaqueSize.large,
      variant: WoodPlaqueConfig.fruitDetailStat,
      dimensions: const Size.square(side),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

/// Las placas en una línea; en pantallas angostas se encogen para caber.
class StatPlaqueRow extends StatelessWidget {
  const StatPlaqueRow(this.plaques, {super.key});

  final List<Widget> plaques;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, plaque) in plaques.indexed) ...[
          if (index > 0) const SizedBox(width: StatPlaque.gap),
          plaque,
        ],
      ],
    ),
  );
}
