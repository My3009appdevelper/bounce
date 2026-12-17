import 'dart:math' as math;

/// Reglas de las ganancias sin estar.
abstract final class AwayBalance {
  /// Parte del ritmo normal que se gana fuera.
  static const rate = .5;

  /// Tiempo máximo que se paga.
  static const cap = Duration(hours: 8);

  /// Ausencias más cortas no cuentan.
  static const minimum = Duration(seconds: 60);

  /// Desde cuánto tiempo fuera se muestra el letrero.
  static const summaryFrom = Duration(minutes: 5);
}

/// Tiempo fuera según el reloj del teléfono. Se puede adelantar y se acepta.
Duration awayElapsed(int? lastSeenMs, int nowMs) => lastSeenMs == null
    ? Duration.zero
    : Duration(milliseconds: math.max(0, nowMs - lastSeenMs));

/// Segundos de juego que valen [away]: con tope y al ritmo reducido.
double awayEffectiveSeconds(Duration away) {
  if (away < AwayBalance.minimum) return 0;
  final counted = away > AwayBalance.cap ? AwayBalance.cap : away;
  return counted.inMilliseconds / 1000 * AwayBalance.rate;
}
