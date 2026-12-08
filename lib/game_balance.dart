/// Editable rules. Prices are shown in coins and converted to tenths by Progress.
enum BalanceField {
  speed('Initial speed', 'Velocidad inicial', 0.2, 0.05, 10),
  speedIncrement(
    'Speed added per ball purchase',
    'Aumento de velocidad por bola comprada',
    0.005,
    0,
    10,
  ),
  reward('Coins per bounce', 'Monedas por rebote', 1, 0.1, 10000),
  rewardIncrease(
    'Extra coins per bounce per ball purchased',
    'Aumento de monedas por rebote por bola comprada',
    0.0005,
    0,
    1000,
  ),
  productRewardGrowth(
    'Bounce reward multiplier per product',
    'Multiplicador de recompensa por producto',
    1.1,
    1,
    10,
  ),
  milestoneGoldBonusPercent(
    'Milestone bonus applied to gold (%)',
    'Bono de hitos aplicado al oro (%)',
    20,
    0,
    100,
  ),
  openingPremiumGoldPercent(
    'Opening price premium applied to gold (%)',
    'Sobreprecio de apertura aplicado al oro (%)',
    50,
    0,
    100,
  ),
  fruitSaleMultiplier(
    'Sale price multiplier',
    'Multiplicador de venta',
    20,
    1,
    1000,
  ),
  fruitSaleMilestoneStep(
    'Sale multiplier added per milestone',
    'Aumento de multiplicador de venta por hito',
    5,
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
  ),
  colorPriceGrowth(
    'Color ball price multiplier per purchase',
    'Multiplicador del precio por bola comprada',
    1.2,
    1,
    10,
  ),
  productPriceGrowth(
    'Ball price multiplier per product',
    'Multiplicador del precio de bolas por producto',
    1.6,
    1,
    10,
  ),
  whitePrice(
    'First extra white ball',
    'Primera bola blanca adicional',
    200,
    1,
    1000000,
    whole: true,
  ),
  whitePriceMultiplier(
    'White ball price multiplier',
    'Multiplicador del precio de bola blanca',
    10,
    1,
    10,
  ),
  customerInterval(
    'Seconds between customers',
    'Segundos entre clientes',
    30,
    2,
    3600,
  ),
  customerIntervalReduction(
    'Seconds saved per upgrade',
    'Segundos menos por mejora',
    1,
    .01,
    60,
  ),
  customerInitialSeats(
    'Starting queue slots',
    'Lugares iniciales en la fila',
    4,
    1,
    50,
    whole: true,
  ),
  customerExtraSeats(
    'Queue slots per upgrade',
    'Lugares extra por mejora',
    1,
    1,
    20,
    whole: true,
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
    'Minimum fruit per truck',
    'Mínimo de frutas por camión',
    21,
    21,
    100,
    whole: true,
  ),
  customerWholesaleMax(
    'Maximum fruit per truck',
    'Máximo de frutas por camión',
    100,
    21,
    100,
    whole: true,
  ),
  customerWholesaleUnlockStock(
    'Stock to unlock trucks',
    'Inventario para desbloquear el mayoreo',
    30,
    1,
    1000,
    whole: true,
  ),
  truckInterval(
    'Seconds between trucks',
    'Segundos entre camiones',
    120,
    60,
    3600,
  ),
  truckIntervalReduction(
    'Seconds saved per truck upgrade',
    'Segundos menos por mejora de camiones',
    5,
    1,
    60,
  ),
  customerArrivalUpgradeBase(
    'First customer arrival upgrade',
    'Primera mejora de llegada de clientes',
    2000,
    1,
    1000000,
    whole: true,
  ),
  customerArrivalUpgradeGrowth(
    'Customer arrival upgrade multiplier',
    'Multiplicador de mejora de llegada de clientes',
    1.25,
    1,
    10,
  ),
  truckArrivalUpgradeBase(
    'First truck arrival upgrade',
    'Primera mejora de llegada de camiones',
    3000,
    1,
    1000000,
    whole: true,
  ),
  truckArrivalUpgradeGrowth(
    'Truck arrival upgrade multiplier',
    'Multiplicador de mejora de llegada de camiones',
    1.25,
    1,
    10,
  ),
  shipInterval('Seconds between ships', 'Segundos entre barcos', 180, 60, 3600),
  shipIntervalReduction(
    'Seconds saved per ship upgrade',
    'Segundos menos por mejora de barcos',
    15,
    1,
    120,
  );

  const BalanceField(
    this.english,
    this.spanish,
    this.initial,
    this.min,
    this.max, {
    this.whole = false,
  });

  final String english;
  final String spanish;
  final double initial;
  final double min;
  final double max;
  final bool whole;

  bool accepts(num value) =>
      value >= min && value <= max && (!whole || value == value.round());
}

class GameBalance {
  const GameBalance.defaults() : _values = const {};

  GameBalance.fromJson(Map<String, dynamic> values)
    : _values = Map.unmodifiable({
        for (final field in BalanceField.values)
          if (values[field.name] case final num value when field.accepts(value))
            field: value.toDouble(),
      });

  final Map<BalanceField, double> _values;

  double operator [](BalanceField field) => _values[field] ?? field.initial;

  Map<String, double> toJson() => {
    for (final entry in _values.entries) entry.key.name: entry.value,
  };
}
