import '../../../core/formatting/economy_amount.dart';

/// Editable rules. Prices are shown in coins and converted to tenths by Progress.
enum BalanceField {
  speed('Initial speed', 'Velocidad inicial', 0.2, 0.05, 10),
  speedIncrement(
    'Speed added per ball purchase',
    'Aumento de velocidad por bola comprada',
    0.005,
    0,
    40,
  ),
  reward(
    'Coins per bounce',
    'Monedas por rebote',
    1,
    0.1,
    10000,
    monetary: true,
  ),
  rewardIncrease(
    'Extra coins per bounce per ball purchased',
    'Aumento de monedas por rebote por bola comprada',
    0.0005,
    0,
    1000,
    monetary: true,
  ),
  productRewardGrowth(
    'Bounce reward multiplier per product',
    'Multiplicador de recompensa por producto',
    1.15,
    1,
    10,
  ),
  milestoneGoldBonusPercent(
    'Milestone bonus applied to gold (%)',
    'Bono de hitos aplicado al oro (%)',
    10,
    0,
    100,
  ),
  openingPremiumGoldPercent(
    'Opening price premium applied to gold (%)',
    'Sobreprecio de apertura aplicado al oro (%)',
    0,
    0,
    100,
  ),
  fruitSaleMultiplier(
    'Sale price multiplier',
    'Multiplicador de venta',
    5,
    1,
    1000,
  ),
  fruitSaleMilestoneStep(
    'Sale multiplier added per milestone',
    'Aumento de multiplicador de venta por hito',
    2,
    0,
    1000,
  ),
  colorPrice(
    'First color ball',
    'Primera bola de color',
    4,
    1,
    1000000,
    whole: true,
    monetary: true,
  ),
  colorPriceGrowth(
    'Color ball price multiplier per purchase',
    'Multiplicador del precio por bola comprada',
    1.15,
    1,
    10,
  ),
  homeLandExpansionPriceBase(
    'First Home land expansion price',
    'Precio de la primera expansión del terreno de Home',
    1000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  homeLandExpansionPriceGrowth(
    'Home land expansion price multiplier',
    'Multiplicador del precio de las expansiones de Home',
    1.5,
    1.01,
    10,
  ),
  productPriceGrowth(
    'Ball price multiplier per product',
    'Multiplicador del precio de bolas por producto',
    1.25,
    1,
    10,
  ),
  customerInterval(
    'Seconds between customers',
    'Segundos entre clientes',
    22.5,
    2,
    3600,
  ),
  customerIntervalReduction(
    'Seconds saved per upgrade',
    'Segundos menos por mejora',
    .5,
    .01,
    60,
  ),

  customerRetailMax(
    'Maximum fruit per retail order',
    'Máximo de frutas por cliente',
    20,
    1,
    20,
    whole: true,
  ),
  customerWholesaleMin(
    'Preferred fruit minimum per car',
    'Mínimo habitual de frutas por auto',
    50,
    21,
    500,
    whole: true,
  ),
  customerWholesaleMax(
    'Maximum fruit per car',
    'Máximo de frutas por auto',
    500,
    21,
    500,
    whole: true,
  ),
  shipMinimumOrder(
    'Minimum fruit per truck',
    'Mínimo de frutas por camión',
    101,
    1,
    1000000000000,
    whole: true,
  ),
  shipMaximumOrder(
    'Maximum fruit per truck',
    'Máximo de frutas por camión',
    12000,
    1,
    1000000000000,
    whole: true,
  ),
  customerWholesaleUnlockStock(
    'Preferred stock for regular car orders',
    'Inventario preferido para pedidos normales de auto',
    30,
    1,
    1000,
    whole: true,
  ),
  truckInterval('Seconds between cars', 'Segundos entre autos', 60, 5, 3600),
  truckIntervalReduction(
    'Seconds saved per car upgrade',
    'Segundos menos por mejora de autos',
    2.5,
    .01,
    60,
  ),
  customerArrivalUpgradeBase(
    'First customer arrival upgrade',
    'Primera mejora de llegada de clientes',
    1000,
    1,
    1000000,
    whole: true,
    monetary: true,
  ),
  customerArrivalUpgradeGrowth(
    'Customer arrival upgrade multiplier',
    'Multiplicador de mejora de llegada de clientes',
    1.35,
    1,
    10,
  ),
  truckArrivalUpgradeBase(
    'Car unlock price',
    'Precio para desbloquear autos',
    2000,
    1,
    1000000,
    whole: true,
    monetary: true,
  ),
  truckArrivalUpgradeGrowth(
    'Car arrival upgrade multiplier',
    'Multiplicador de mejora de llegada de autos',
    1.40,
    1,
    10,
  ),
  shipArrivalUpgradeBase(
    'Truck unlock price',
    'Precio para desbloquear camiones',
    1000000,
    1,
    10000000,
    whole: true,
    monetary: true,
  ),
  shipArrivalUpgradeGrowth(
    'Truck arrival upgrade multiplier',
    'Multiplicador de mejora de llegada de camiones',
    1.50,
    1,
    10,
  ),
  shipInterval(
    'Seconds between trucks',
    'Segundos entre camiones',
    180,
    60,
    3600,
  ),
  shipIntervalReduction(
    'Seconds saved per ship upgrade',
    'Segundos menos por mejora de camiones',
    15,
    1,
    120,
  ),
  advancedMinimumInterval(
    'Minimum advanced vehicle interval',
    'Intervalo mínimo de vehículos avanzados',
    30,
    1,
    3600,
  ),
  advancedTrainMinimumInterval(
    'Train minimum interval',
    'Intervalo mínimo del tren',
    20,
    1,
    3600,
  ),
  advancedPlaneMinimumInterval(
    'Plane minimum interval',
    'Intervalo mínimo del avión',
    25,
    1,
    3600,
  ),
  advancedCruiseMinimumInterval(
    'Cruise ship minimum interval',
    'Intervalo mínimo del crucero',
    30,
    1,
    3600,
  ),
  advancedRocketMinimumInterval(
    'Rocket minimum interval',
    'Intervalo mínimo del cohete',
    35,
    1,
    3600,
  ),
  advancedSpaceshipMinimumInterval(
    'Spaceship minimum interval',
    'Intervalo mínimo de la nave espacial',
    40,
    1,
    3600,
  ),
  advancedOrderMinimumBase(
    'First advanced order minimum',
    'Mínimo base del primer pedido avanzado',
    12000,
    1,
    1000000000000,
    whole: true,
  ),
  advancedOrderMaximumBase(
    'First advanced order maximum',
    'Máximo base del primer pedido avanzado',
    48000,
    1,
    1000000000000,
    whole: true,
  ),
  advancedOrderGrowth(
    'Advanced order quantity multiplier',
    'Multiplicador de cantidades avanzadas',
    4,
    1,
    10,
  ),
  advancedSpaceshipOrderMaximum(
    'Maximum spaceship order',
    'Máximo de frutas por nave espacial',
    1000000000,
    1,
    1000000000000,
    whole: true,
  ),
  advancedTrainInterval(
    'Train base interval',
    'Intervalo base del tren',
    260,
    1,
    3600,
  ),
  advancedTrainIntervalReduction(
    'Seconds saved per train upgrade',
    'Segundos menos por mejora del tren',
    30,
    .1,
    600,
  ),
  advancedPlaneInterval(
    'Plane base interval',
    'Intervalo base del avión',
    305,
    1,
    3600,
  ),
  advancedPlaneIntervalReduction(
    'Seconds saved per plane upgrade',
    'Segundos menos por mejora del avión',
    35,
    .1,
    600,
  ),
  advancedCruiseInterval(
    'Cruise ship base interval',
    'Intervalo base del crucero',
    350,
    1,
    3600,
  ),
  advancedCruiseIntervalReduction(
    'Seconds saved per cruise upgrade',
    'Segundos menos por mejora del crucero',
    40,
    .1,
    600,
  ),
  advancedRocketInterval(
    'Rocket base interval',
    'Intervalo base del cohete',
    395,
    1,
    3600,
  ),
  advancedRocketIntervalReduction(
    'Seconds saved per rocket upgrade',
    'Segundos menos por mejora del cohete',
    45,
    .1,
    600,
  ),
  advancedSpaceshipInterval(
    'Spaceship base interval',
    'Intervalo base de la nave espacial',
    440,
    1,
    3600,
  ),
  advancedSpaceshipIntervalReduction(
    'Seconds saved per spaceship upgrade',
    'Segundos menos por mejora de la nave espacial',
    50,
    .1,
    600,
  ),
  advancedUpgradePriceGrowth(
    'Advanced vehicle upgrade price multiplier',
    'Multiplicador del precio de mejoras avanzadas',
    1.5,
    1,
    10,
  ),
  trainUpgradePriceBase(
    'First train upgrade price',
    'Precio de la primera mejora del tren',
    500000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  planeUpgradePriceBase(
    'First plane upgrade price',
    'Precio de la primera mejora del avión',
    10000000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  cruiseUpgradePriceBase(
    'First cruise upgrade price',
    'Precio de la primera mejora del crucero',
    5000000000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  rocketUpgradePriceBase(
    'First rocket upgrade price',
    'Precio de la primera mejora del cohete',
    100000000000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  spaceshipUpgradePriceBase(
    'First spaceship upgrade price',
    'Precio de la primera mejora de la nave espacial',
    1000000000000000,
    1,
    1000000000000000,
    whole: true,
    monetary: true,
  ),
  orderDemandMinFactor(
    'Minimum demand factor',
    'Factor mínimo de demanda',
    0.5,
    0,
    10,
  ),
  orderDemandMaxFactor(
    'Maximum demand factor',
    'Factor máximo de demanda',
    2.0,
    0,
    10,
  ),
  orderProductionWeight('Production weight', 'Peso producción', 40, 0, 100),
  orderInventoryWeight('Inventory weight', 'Peso inventario', 30, 0, 100),
  orderAvailabilityWeight(
    'Availability weight',
    'Peso disponibilidad',
    20,
    0,
    100,
  ),
  orderRandomWeight('Random weight', 'Peso aleatorio', 10, 0, 100),
  orderProductionHorizonFactor(
    'Production horizon factor',
    'Factor horizonte producción',
    1,
    0.1,
    5,
  );

  const BalanceField(
    this.english,
    this.spanish,
    this.initial,
    this.min,
    this.max, {
    this.whole = false,
    this.monetary = false,
  });

  final String english;
  final String spanish;
  final double initial;
  final double min;
  final double max;
  final bool whole;
  final bool monetary;

  bool accepts(num value) =>
      value >= min &&
      (monetary || value <= max) &&
      (!whole || value == value.round());

  bool acceptsValue(Object? value) {
    if (!monetary) return value is num && accepts(value);
    final amount = DecimalRatio.tryParse(value);
    return amount != null &&
        amount.compareTo(DecimalRatio.fromNum(min)) >= 0 &&
        (!whole || amount.isInteger);
  }
}

class GameBalance {
  const GameBalance.defaults() : _values = const {}, _monetary = const {};

  GameBalance.fromJson(Map<String, dynamic> values)
    : _values = Map.unmodifiable({
        for (final field in BalanceField.values)
          if (!field.monetary &&
              values[field.name] is num &&
              field.accepts(values[field.name] as num))
            field: (values[field.name] as num).toDouble(),
      }),
      _monetary = Map.unmodifiable({
        for (final field in BalanceField.values)
          if (field.monetary && field.acceptsValue(values[field.name]))
            field: DecimalRatio.tryParse(values[field.name])!,
      });

  final Map<BalanceField, double> _values;
  final Map<BalanceField, DecimalRatio> _monetary;

  double operator [](BalanceField field) => field.monetary
      ? money(field).toDouble()
      : _values[field] ?? field.initial;

  DecimalRatio money(BalanceField field) {
    if (!field.monetary) {
      throw ArgumentError.value(field, 'field', 'Not a monetary balance');
    }
    return _monetary[field] ?? DecimalRatio.fromNum(field.initial);
  }

  Map<String, Object> toJson() => {
    for (final entry in _values.entries) entry.key.name: entry.value,
    for (final entry in _monetary.entries)
      entry.key.name: entry.value.toDecimalString(),
  };
}
