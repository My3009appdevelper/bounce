import 'package:flutter/material.dart';

import '../domain/floor_orbs.dart';

/// El dibujo de un orbe metido en la armadura de su nivel. El orbe de adentro
/// no cambia.
class OrbView extends StatelessWidget {
  const OrbView(this.orb, {required this.tier, super.key});

  final FloorOrbDefinition orb;
  final OrbTier tier;

  /// Parte del cuadro que ocupa el orbe, para que su orilla quede justo debajo
  /// del aro de la armadura.
  static const _orbFraction = .84;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FractionallySizedBox(
            widthFactor: _orbFraction,
            heightFactor: _orbFraction,
            child: _image(orb.asset),
          ),
          _image(tier.armorAsset),
        ],
      ),
    ),
  );

  Widget _image(String asset) => Image.asset(
    asset,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
    excludeFromSemantics: true,
  );
}
