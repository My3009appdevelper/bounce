import '../factory/domain/progress.dart';
import '../factory/game/factory_game.dart';
import 'domain/away_clock.dart';
import 'domain/away_progress.dart';

/// Paga una sola vez el tiempo que el jugador estuvo fuera.
///
/// Mientras hay un pago pendiente ([pending]) no se anota la hora: si la app se
/// cierra antes de pagar, se paga en la siguiente apertura.
class AwayController {
  /// Momento en que el jugador volvió. El tiempo fuera se mide hasta aquí,
  /// aunque el pago se haga unos segundos después.
  int? _arrivedMs;
  bool get pending => _arrivedMs != null;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Llamar en cuanto el juego se abre o vuelve, antes de cualquier guardado.
  void markPending() => _arrivedMs = _now;

  /// Anota en la partida que se sigue jugando.
  void stamp(Progress progress) {
    if (!pending) progress.lastSeenMs = _now;
  }

  /// Paga lo pendiente sobre [game]. Devuelve `null` si no había nada.
  AwayReport? settle(FactoryGame game) {
    final arrived = _arrivedMs;
    if (arrived == null) return null;
    final report = game.settleAway(
      awayElapsed(game.progress.lastSeenMs, arrived),
    );
    game.progress.lastSeenMs = _now;
    _arrivedMs = null;
    return report;
  }
}
