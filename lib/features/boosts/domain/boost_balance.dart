/// Dónde se ofrece y se ve cada boost: en el Edificio o en Mascotas.
enum BoostScope { factory, pets }

enum BoostKind {
  rushHour(BoostScope.factory),
  goldRush(BoostScope.factory),
  superProduction(BoostScope.factory),
  goldRain(BoostScope.factory),
  construction(BoostScope.pets);

  const BoostKind(this.scope);
  final BoostScope scope;
}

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

  // Construcciones: las mascotas levantan las construcciones locales (hoy,
  // sus camas) al doble de velocidad.
  static const constructionMultiplier = 2.0;

  // Pedido exprés.
  static const expressChance = .5;
  static const expressMultiplier = 2;

  // Un pedido exprés trae el doble de cada fruta, aunque supere el máximo
  // normal del pedido.
  static const expressSizeMultiplier = 2;
}
