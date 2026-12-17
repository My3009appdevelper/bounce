import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../materials/domain/home_material.dart';
import '../domain/gacha_machine_layout.dart';

/// Dibujos de la carpeta de gachas.
class GachaArt {
  const GachaArt._();

  static const _folder = 'assets/images/maquina';

  /// El boleto que indica cuántos se tienen.
  static const ticket = '$_folder/boleto_dorado.webp';

  static const furniture = '$_folder/mueble_madera.webp';
  static const glass = '$_folder/bola_cristal.webp';
  static const knob = '$_folder/circulo_girar.webp';

  /// La cápsula de cada rareza.
  static String capsule(PetRarity rarity) => switch (rarity) {
    PetRarity.common => '$_folder/capsula_comun.webp',
    PetRarity.uncommon => '$_folder/capsula_poco_comun.webp',
    PetRarity.rare => '$_folder/capsula_rara.webp',
    PetRarity.epic => '$_folder/capsula_legendaria.webp',
    PetRarity.mythic => '$_folder/capsula_mitica.webp',
  };
}

Widget _art(String asset) =>
    Image.asset(asset, fit: BoxFit.contain, filterQuality: FilterQuality.none);

/// El boleto dorado, del tamaño que se pida.
class TicketIcon extends StatelessWidget {
  const TicketIcon({this.size, super.key});

  /// Sin tamaño ocupa el espacio que le den.
  final double? size;

  @override
  Widget build(BuildContext context) => Image.asset(
    GachaArt.ticket,
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );
}

/// La máquina de gacha: el mueble, la bola de cristal con sus cápsulas y la
/// perilla de en medio, que gira con [turns].
class GachaMachine extends StatelessWidget {
  const GachaMachine({
    required this.layout,
    required this.width,
    this.turns = 0,
    this.shake = 0,
    this.prize,
    this.prizeScale = 1,
    super.key,
  });

  final GachaMachineLayout layout;

  /// Ancho del dibujo completo.
  final double width;

  /// Vueltas de la perilla.
  final double turns;

  /// Cuánto se revuelven las cápsulas, de 0 a 1.
  final double shake;

  /// Cápsula que asoma por la salida.
  final PetRarity? prize;
  final double prizeScale;

  static double heightFor(GachaMachineLayout layout, double width) =>
      width * layout.bounds.height / layout.bounds.width;

  /// Centro de cada cápsula, de arriba hacia abajo (las de abajo se ven
  /// enfrente), respecto al centro de la bola y en partes de su ancho.
  static const _capsules = [
    (PetRarity.common, Offset(-.07, -.19)),
    (PetRarity.uncommon, Offset(.09, -.19)),
    (PetRarity.rare, Offset(-.15, -.09)),
    (PetRarity.common, Offset(.01, -.09)),
    (PetRarity.epic, Offset(.16, -.09)),
    (PetRarity.uncommon, Offset(-.23, .02)),
    (PetRarity.common, Offset(-.07, .02)),
    (PetRarity.rare, Offset(.08, .02)),
    (PetRarity.mythic, Offset(.23, .02)),
    (PetRarity.uncommon, Offset(-.29, .13)),
    (PetRarity.common, Offset(-.145, .13)),
    (PetRarity.epic, Offset(.005, .13)),
    (PetRarity.rare, Offset(.15, .13)),
    (PetRarity.common, Offset(.29, .13)),
    (PetRarity.uncommon, Offset(-.23, .25)),
    (PetRarity.rare, Offset(-.08, .25)),
    (PetRarity.common, Offset(.08, .25)),
    (PetRarity.mythic, Offset(.23, .25)),
  ];

  @override
  Widget build(BuildContext context) {
    final box = layout.bounds;
    final unit = width / box.width;
    Widget place(Offset center, double size, Widget child) => Positioned(
      left: (center.dx - size / 2 - box.left) * unit,
      top: (center.dy - size / 2 - box.top) * unit,
      width: size * unit,
      height: size * unit,
      child: child,
    );
    const middle = GachaMachineLayout.furnitureWidth / 2;
    final globe = Offset(middle, layout.globeY);
    // Con cápsulas más grandes el montón se junta para no salirse del vidrio.
    final fit = math.min(
      1.0,
      (.42 - .47 * layout.capsuleSize / layout.globeSize) / .32,
    );

    return SizedBox(
      width: width,
      height: heightFor(layout, width),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Las cápsulas van detrás del vidrio.
          for (final (index, (rarity, offset)) in _capsules.indexed)
            place(
              globe +
                  offset * (layout.globeSize * fit) +
                  Offset(
                        math.sin(turns * 14 + index * 1.7),
                        math.cos(turns * 17 + index * 2.3),
                      ) *
                      (14 * shake),
              layout.capsuleSize,
              Transform.rotate(
                angle:
                    (index % 5 - 2) * .22 + shake * math.sin(turns * 9 + index),
                child: _art(GachaArt.capsule(rarity)),
              ),
            ),
          place(globe, layout.globeSize, _art(GachaArt.glass)),
          place(
            const Offset(middle, middle),
            GachaMachineLayout.furnitureWidth,
            _art(GachaArt.furniture),
          ),
          place(
            Offset(middle, layout.knobY),
            layout.knobSize,
            Transform.rotate(
              angle: turns * 2 * math.pi,
              child: _art(GachaArt.knob),
            ),
          ),
          if (prize case final rarity?)
            place(
              const Offset(middle, 366),
              96,
              Transform.scale(
                scale: prizeScale,
                child: _art(GachaArt.capsule(rarity)),
              ),
            ),
        ],
      ),
    );
  }
}
