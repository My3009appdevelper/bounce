import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../domain/boost_balance.dart';
import '../domain/boost_manager.dart';
import '../../factory/domain/progress.dart';
import '../../../shared/widgets/indicators/circular_indicator.dart';

class BoostBanner extends StatelessWidget {
  const BoostBanner({
    super.key,
    required this.manager,
    required this.spanish,
    required this.onClaim,
    required this.onDismiss,
  });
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
  };
  IconData icon(BoostKind k) => switch (k) {
    BoostKind.rushHour => Icons.local_shipping_rounded,
    BoostKind.goldRush => Icons.monetization_on_rounded,
    BoostKind.superProduction => Icons.bolt_rounded,
    BoostKind.goldRain => Icons.auto_awesome_rounded,
  };
  String description(BoostKind k) => switch (k) {
    BoostKind.rushHour => spanish ? 'Llegadas ×2' : 'Arrivals ×2',

    BoostKind.goldRush => spanish ? 'Ingresos ×2' : 'Income ×2',

    BoostKind.superProduction => spanish ? 'Velocidad ×2' : 'Speed ×2',

    BoostKind.goldRain => '+${formatCoins(manager.rainReward)}',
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
    };

    return CircularIndicator(
      size: diameter,
      tooltip: title(kind),
      child: Padding(
        padding: EdgeInsets.all(diameter * .16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Text(
                '×2',
                style: TextStyle(
                  color: Color(0xffffd36a),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                time(kind),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = manager.offer;
    final active = BoostKind.values.where(manager.active).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final diameter = box.maxHeight * signDiameterFraction;
        final activePanelWidth = box.maxWidth * .32;
        final activeDiameter = math.min(
          64.0,
          math.min(box.maxHeight * .36, activePanelWidth * .48),
        );

        return Stack(
          children: [
            if (offer != null)
              Align(
                alignment: signAlignment,
                child: SizedBox.square(
                  dimension: diameter,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularIndicator(
                        size: diameter,
                        tooltip: title(offer),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            diameter * .20,
                            diameter * .18,
                            diameter * .20,
                            diameter * .18,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title(offer),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    height: 1,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        offset: Offset(1, 1),
                                        blurRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 5),

                                Text(
                                  description(offer),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xffffd36a),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        offset: Offset(1, 1),
                                        blurRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 3),

                                Text(
                                  offer == BoostKind.goldRain
                                      ? (spanish ? 'Instantáneo' : 'Instant')
                                      : '${BoostBalance.duration ~/ 60} min',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        offset: Offset(1, 1),
                                        blurRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 4),

                                // Botón compacto de activación.
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => onClaim(offer),
                                  child: Container(
                                    width: 36,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: const Color(0xff654321),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: const Color(0xffffd36a),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      color: Color(0xffffd36a),
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Botón discreto para descartar la oferta.
                      Positioned(
                        top: diameter * .10,
                        right: diameter * .10,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onDismiss,
                          child: const SizedBox(
                            width: 22,
                            height: 22,
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                              shadows: [
                                Shadow(color: Colors.black, blurRadius: 3),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (active.isNotEmpty)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: activePanelWidth,
                child: IgnorePointer(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 2,
                    runSpacing: 2,
                    children: [
                      for (final kind in active)
                        _activeBadge(kind, activeDiameter),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
