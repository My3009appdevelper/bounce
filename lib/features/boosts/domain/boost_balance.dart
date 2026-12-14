enum BoostKind { rushHour, goldRush, superProduction, goldRain }

abstract final class BoostBalance {
  // Duración de los boosts temporales.
  static const duration = 180.0;

  // Aparición de ofertas.
  static const firstOfferDelay = 10.0;
  static const offerInterval = 30.0;
  static const offerDuration = 30.0;

  // Espera para volver a ofrecer un beneficio.
  static const dismissedCooldown = 60.0;
  static const expiredCooldown = 60.0;

  // Lluvia de oro.
  static const rainCooldown = 300.0;
  static const incomeWindow = 300.0;
  static const minimumIncomeSample = 60.0;

  // Hora punta.
  static const arrivalMultiplier = 2.0;
  static const extraArrivalChance = .5;
  static const rushOfferChance = .5;

  // Fiebre del oro.
  static const goldMultiplier = 2;

  // Superproducción.
  static const speedMultiplier = 2.0;

  // Pedido exprés.
  static const expressChance = .5;
  static const expressMultiplier = 2;
}
