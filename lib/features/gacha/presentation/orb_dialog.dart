import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/artwork/artwork_panel.dart' show FruitDetailStat;
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/game_icons.dart';
import '../../../shared/widgets/stat_plaque.dart';
import '../../../shared/widgets/wood_plaque_text_form_field.dart';
import '../../factory/domain/progress.dart' show formatWholeNumber;
import '../../home/domain/home_simulation.dart';
import 'orb_view.dart';

/// Los datos del orbe que rebota en Mascotas: como el diálogo de una Súper
/// bola, sin el círculo de madera y con lo que hace en una placa.
Future<void> showOrbDetails(BuildContext context, HomeSpecialBall ball) {
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  final orb = ball.orb!;
  final screen = MediaQuery.sizeOf(context);
  final frameWidth = math.min(
    250.0,
    math.min(screen.width * .65, screen.height * .45),
  );

  Widget stat(String asset, String label, String value) =>
      FruitDetailStat.image(
        asset,
        label,
        value,
        color: FactoryPalette.plaqueText,
      );

  return showDialog<void>(
    context: context,
    builder: (context) => BounceDialog(
      maxWidth: 330,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 42, 20, 20),
            child: SizedBox(
              // Las tres placas necesitan más ancho que el orbe.
              width: math.max(
                frameWidth,
                3 * StatPlaque.side + 2 * StatPlaque.gap,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: frameWidth * .65,
                    child: OrbView(orb.definition, tier: orb.tier),
                  ),
                  const SizedBox(height: 12),
                  BounceDialogTitle(
                    child: Text(
                      orb.definition.name(spanish),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 12),
                  StatPlaqueRow([
                    stat(
                      GameIcon.level,
                      spanish ? 'Nivel' : 'Level',
                      formatWholeNumber(ball.level),
                    ),
                    stat(
                      GameIcon.pixels,
                      spanish ? 'Valor por rebote' : 'Value per bounce',
                      '${formatWholeNumber(ball.value)} px',
                    ),
                    stat(
                      GameIcon.speed,
                      spanish ? 'Velocidad' : 'Speed',
                      '${formatWholeNumber(ball.speed.round())} px/s',
                    ),
                  ]),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: WoodPlaqueTextFormField(
                      initialValue: orb.definition.effect(spanish),
                      decoration: const InputDecoration(),
                      enabled: false,
                      // Solo los renglones que ocupe, para que quede al centro.
                      maxLines: null,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: FactoryPalette.plaqueText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          BounceDialogCloseButton(
            buttonKey: const ValueKey('close-orb-details'),
            tooltip: spanish ? 'Cerrar' : 'Close',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );
}
