import '../../factory/domain/progress.dart';

class MarketPatience {
  const MarketPatience._();

  // Paciencia máxima por producto.
  static const double retailSeconds = 30.0;
  static const double truckSeconds = 60.0;
  static const double shipSeconds = 120.0;

  // Tiempo mínimo durante el cual se muestra un producto.
  static const double minimumDisplaySeconds = 1.0;

  // Duración de las partículas de fruta.
  static const double particlesSeconds = 0.25;

  // Duración del indicador de ganancia.
  static const double payoutSeconds = 0.35;

  // Duración total de la transición.
  static const double saleSeconds = particlesSeconds + payoutSeconds;

  static double secondsFor(MarketOrderKind kind) {
    return switch (kind) {
      MarketOrderKind.retail => retailSeconds,
      MarketOrderKind.truck => truckSeconds,
      MarketOrderKind.ship => shipSeconds,
      _ => shipSeconds + 60.0 * (kind.index - 2),
    };
  }
}
