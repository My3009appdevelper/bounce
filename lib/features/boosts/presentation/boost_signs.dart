import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/widgets/indicators/circular_indicator.dart';

const _gold = Color(0xffffd36a);
const _textShadow = [
  Shadow(color: Colors.black87, offset: Offset(1, 1), blurRadius: 2),
];

/// Letrero circular que ofrece un boost: título, efecto, duración y un botón
/// para activarlo. Es el mismo que usa el edificio y la pestaña de Mascotas.
class BoostOfferSign extends StatelessWidget {
  const BoostOfferSign({
    super.key,
    required this.diameter,
    required this.title,
    required this.value,
    required this.caption,
    required this.onActivate,
    this.onDismiss,
    this.tooltip,
    this.activateKey,
    this.captionKey,
    this.icon,
  });

  final double diameter;
  final String title;

  /// El dibujo del potenciador.
  final String? icon;

  /// El efecto, en grande y dorado (por ejemplo «×2» o «Velocidad ×2»).
  final String value;

  /// La duración, o el tiempo que falta para poder usarlo.
  final String caption;

  /// Null deja el botón apagado.
  final VoidCallback? onActivate;

  /// Si se da, aparece la equis para descartar la oferta.
  final VoidCallback? onDismiss;
  final String? tooltip;
  final Key? activateKey;
  final Key? captionKey;

  @override
  Widget build(BuildContext context) {
    final enabled = onActivate != null;
    return SizedBox.square(
      dimension: diameter,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularIndicator(
            size: diameter,
            tooltip: tooltip ?? title,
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
                    if (icon case final icon?) GameIcon(icon, size: 34),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        shadows: _textShadow,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      value,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        shadows: _textShadow,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      caption,
                      key: captionKey,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        shadows: _textShadow,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Botón compacto de activación.
                    GestureDetector(
                      key: activateKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: onActivate,
                      child: Opacity(
                        opacity: enabled ? 1 : .45,
                        child: Container(
                          width: 36,
                          height: 24,
                          decoration: BoxDecoration(
                            color: const Color(0xff654321),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: _gold, width: 1.5),
                          ),
                          child: const GameIcon(GameIcon.play, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Botón discreto para descartar la oferta.
          if (onDismiss != null)
            Positioned(
              top: diameter * .10,
              right: diameter * .10,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: const SizedBox(
                  width: 22,
                  height: 22,
                  child: const GameIcon(GameIcon.close, size: 16),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Círculo pequeño de un boost en marcha: qué acelera, cuánto y cuánto queda.
class BoostActiveBadge extends StatelessWidget {
  const BoostActiveBadge({
    super.key,
    required this.diameter,
    required this.label,
    required this.value,
    required this.time,
    this.tooltip,
    this.timeKey,
    this.icon,
  });

  final double diameter;
  final String label;
  final String value;
  final String time;
  final String? tooltip;
  final Key? timeKey;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    return CircularIndicator(
      size: diameter,
      tooltip: tooltip,
      child: Padding(
        padding: EdgeInsets.all(diameter * .16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final icon?) GameIcon(icon, size: 22),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: _gold,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                time,
                key: timeKey,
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
}
