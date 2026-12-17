import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../shared/widgets/game_icons.dart';
import '../domain/boost_balance.dart';
import '../domain/boost_manager.dart';
import '../../factory/domain/progress.dart';
import 'boost_signs.dart';

class BoostBanner extends StatelessWidget {
  const BoostBanner({
    super.key,
    required this.manager,
    required this.spanish,
    required this.onClaim,
    required this.onDismiss,
    this.scope = BoostScope.factory,
    this.maxSignDiameter = double.infinity,
    this.signFraction = signDiameterFraction,
    this.offerAlignment = signAlignment,
  });

  /// Dónde se coloca la línea de boosts (activos y oferta) dentro del área del
  /// banner: el centro en el Edificio, arriba en Mascotas.
  final Alignment offerAlignment;

  /// Qué boosts muestra: los del Edificio o los de Mascotas.
  final BoostScope scope;

  /// Tope del diámetro del letrero de oferta cuando el área es muy alta.
  final double maxSignDiameter;

  /// Qué parte del alto ocupa el letrero de oferta.
  final double signFraction;

  final BoostManager manager;
  final bool spanish;
  final ValueChanged<BoostKind> onClaim;
  final VoidCallback onDismiss;
  String title(BoostKind k) => switch (k) {
    BoostKind.rushHour => spanish ? 'Hora punta' : 'Rush hour',

    BoostKind.goldRush => spanish ? 'Fiebre de oro' : 'Gold rush',

    BoostKind.superProduction =>
      spanish ? 'Super\nproducción' : 'Super\nproduction',

    BoostKind.goldRain => spanish ? 'Lluvia de oro' : 'Gold rain',

    BoostKind.construction => spanish ? 'Construcciones' : 'Constructions',
  };
  String icon(BoostKind k) => switch (k) {
    BoostKind.rushHour => GameIcon.rushHour,
    BoostKind.goldRush => GameIcon.goldRush,
    BoostKind.superProduction => GameIcon.superProduction,
    BoostKind.goldRain => GameIcon.goldRain,
    BoostKind.construction => GameIcon.fastBuilding,
  };
  String description(BoostKind k) => switch (k) {
    BoostKind.rushHour => spanish ? 'Llegadas ×2' : 'Arrivals ×2',

    BoostKind.goldRush => spanish ? 'Ingresos ×2' : 'Income ×2',

    BoostKind.superProduction => spanish ? 'Velocidad ×2' : 'Speed ×2',

    BoostKind.goldRain => '+${formatCoins(manager.rainReward)}',

    BoostKind.construction => spanish ? 'Velocidad ×2' : 'Speed ×2',
  };
  String time(BoostKind k) {
    final s = manager.remaining(k).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  // Normalized position within the entrance artwork. Adjust to match the sign.
  static const signAlignment = Alignment(0, 0);
  static const signDiameterFraction = .48;

  Widget _activeBadge(BoostKind kind, double diameter) {
    final label = switch (kind) {
      BoostKind.rushHour => spanish ? 'Llegadas' : 'Arrivals',

      BoostKind.goldRush => spanish ? 'Ingresos' : 'Income',

      BoostKind.superProduction => spanish ? 'Velocidad' : 'Speed',

      BoostKind.goldRain => spanish ? 'Oro' : 'Gold',

      BoostKind.construction => spanish ? 'Obras' : 'Builds',
    };

    return BoostActiveBadge(
      diameter: diameter,
      tooltip: title(kind),
      icon: icon(kind),
      label: label,
      value: '×2',
      time: time(kind),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = scope == BoostScope.pets ? manager.petOffer : manager.offer;
    // Los boosts en marcha se ven en las dos pestañas; la oferta para activar
    // uno solo aparece en la suya.
    final active = [
      for (final kind in BoostKind.values)
        if (manager.active(kind)) kind,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final diameter = math.min(
          box.maxHeight * signFraction,
          maxSignDiameter,
        );
        final offerSign = offer == null
            ? null
            : BoostOfferSign(
                diameter: diameter,
                title: title(offer),
                icon: icon(offer),
                value: description(offer),
                caption: offer == BoostKind.goldRain
                    ? (spanish ? 'Instantáneo' : 'Instant')
                    : '${BoostBalance.duration ~/ 60} min',
                onActivate: () => onClaim(offer),
                onDismiss: onDismiss,
              );

        // Todos los boosts van en una sola línea horizontal y centrada. Con una
        // oferta, el letrero queda en el centro y los activos se reparten a sus
        // lados, uno a cada lado por turnos; sin oferta, se centran entre sí.
        const gap = 4.0;
        // Las insignias miden tres cuartos del letrero.
        final base = math.min(64.0, box.maxHeight * signFraction * .75);
        final sideCount = offerSign == null
            ? active.length
            : (active.length + 1) ~/ 2;
        final room = offerSign == null
            ? box.maxWidth
            : (box.maxWidth - diameter) / 2;
        final badge = sideCount == 0
            ? base
            : math.max(24.0, math.min(base, room / sideCount - gap));

        Widget group(List<BoostKind> kinds, MainAxisAlignment alignment) =>
            IgnorePointer(
              child: Row(
                mainAxisSize: offerSign == null
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                mainAxisAlignment: alignment,
                children: [
                  for (final kind in kinds)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: gap / 2),
                      child: _activeBadge(kind, badge),
                    ),
                ],
              ),
            );

        final Widget line;
        if (offerSign == null) {
          line = group(active, MainAxisAlignment.center);
        } else {
          line = SizedBox(
            width: box.maxWidth,
            child: Row(
              children: [
                Expanded(
                  child: group([
                    for (var i = 0; i < active.length; i += 2) active[i],
                  ], MainAxisAlignment.end),
                ),
                offerSign,
                Expanded(
                  child: group([
                    for (var i = 1; i < active.length; i += 2) active[i],
                  ], MainAxisAlignment.start),
                ),
              ],
            ),
          );
        }
        return Align(alignment: offerAlignment, child: line);
      },
    );
  }
}
