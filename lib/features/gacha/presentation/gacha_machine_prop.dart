import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../pets/scene/pet_roaming_scene.dart';
import '../domain/gacha_machine_layout.dart';
import 'gacha_machine.dart';

/// La máquina como un mueble del jardín de Mascotas. [sign] es el letrero que va
/// sobre la bola de cristal, de [signHeight] de alto.
PetSceneProp gachaMachineProp(
  GachaMachineLayout layout,
  Size area, {
  VoidCallback? onTap,
  Widget? sign,
  double signHeight = 0,
}) {
  // En pantallas cortas la máquina se achica para caber con su botón.
  layout = layout.fitting(area, sign == null ? 0 : signHeight);
  final machine = layout.rectIn(area);
  final signTop = sign == null
      ? machine.top
      : math.max(0.0, layout.glassTopIn(area) - signHeight);
  final rect = Rect.fromLTRB(
    machine.left,
    math.min(machine.top, signTop),
    machine.right,
    machine.bottom,
  );
  return PetSceneProp(
    rect: rect,
    hitbox: layout.hitboxIn(area),
    sortY: layout.sortYIn(area),
    onTap: onTap,
    child: Stack(
      children: [
        Positioned(
          left: 0,
          top: machine.top - rect.top,
          width: machine.width,
          height: machine.height,
          child: Semantics(
            key: const ValueKey('gacha-machine'),
            button: true,
            label: 'Gacha',
            onTap: onTap,
            child: GachaMachine(layout: layout, width: machine.width),
          ),
        ),
        if (sign != null)
          Positioned(
            left: 0,
            right: 0,
            top: signTop - rect.top,
            child: Center(child: sign),
          ),
      ],
    ),
  );
}
