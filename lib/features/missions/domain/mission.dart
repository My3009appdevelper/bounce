import '../../factory/domain/progress.dart';

/// Lo que pide una misión. Todo es algo que siempre se puede volver a hacer:
/// nada que se acabe (como las construcciones).
enum MissionGoal {
  /// Frutas completadas en el piso.
  fruits,

  /// Frutas vendidas.
  sold,

  /// Bolas en el piso.
  balls,

  /// Bolas en una sola fruta del piso.
  fruitBalls,

  /// Mascotas diferentes que se tienen.
  pets,
}

class Mission {
  const Mission(
    this.goal,
    this.target, {
    this.unlocks,
    this.ticket = false,
    this.gold = 0,
    this.scaledGold = false,
    this.diamonds = 0,
    this.building,
  });

  final MissionGoal goal;
  final int target;

  /// Vehículo que se puede comprar al reclamarla.
  final MarketOrderKind? unlocks;

  /// Premios al reclamarla.
  final bool ticket;

  /// Diamantes que da.
  final int diamonds;

  /// Construcción de la Tienda que regala, para ponerla en Home.
  final String? building;

  /// Oro fijo que da.
  final int gold;

  /// Da el oro de unas bolas al precio de hoy: al rehacer un piso, una cifra
  /// fija ya no alcanzaría para nada.
  final bool scaledGold;

  bool get givesGold => gold > 0 || scaledGold;
}

/// Diamantes que da una misión con premio de diamantes.
const missionDiamonds = 10;

/// Cuántas bolas (al precio actual) vale el oro al rehacer un piso.
const missionGoldBalls = 5;

/// Misiones de la Frutería, en orden: se ve una a la vez. Las primeras enseñan
/// a comprar bolas, abrir un boleto y vender; los autos son lo único que se abre
/// con una misión (los demás vehículos se abren por cosecha).
const fruitShopMissions = <Mission>[
  Mission(MissionGoal.balls, 5, gold: 25),
  Mission(MissionGoal.fruits, 1, ticket: true),
  Mission(MissionGoal.pets, 1, gold: 100),
  Mission(MissionGoal.sold, 30, unlocks: MarketOrderKind.truck),
  Mission(MissionGoal.fruits, 3, ticket: true),
  Mission(MissionGoal.sold, 300, gold: 5000),
  Mission(MissionGoal.balls, 200, ticket: true),
  Mission(MissionGoal.pets, 3, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 6, building: 'cerca_ramas'),
  Mission(MissionGoal.fruits, 9, ticket: true),
  Mission(MissionGoal.sold, 800, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 12, ticket: true),
  Mission(MissionGoal.sold, 1500, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 15, ticket: true),
];

/// Misiones de la Verdulería y los pisos de arriba: se vende mucho menos,
/// porque sus dibujos son mayores.
const farmMissions = <Mission>[
  Mission(MissionGoal.fruits, 1, ticket: true),
  Mission(MissionGoal.sold, 3, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 3, diamonds: missionDiamonds),
  Mission(MissionGoal.sold, 15, diamonds: missionDiamonds),
  Mission(MissionGoal.fruitBalls, 25, gold: 100),
  Mission(MissionGoal.pets, 5, ticket: true),
  Mission(MissionGoal.fruits, 6, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 9, ticket: true),
  Mission(MissionGoal.sold, 100, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 12, ticket: true),
  Mission(MissionGoal.sold, 200, diamonds: missionDiamonds),
  Mission(MissionGoal.fruits, 15, ticket: true),
];

/// Misiones de un piso que ya se recorrió en otra cosecha: solo dan oro, para
/// rehacerlo rápido sin volver a cobrar sus premios. Sin candados de vehículos.
const replayMissions = <Mission>[
  Mission(MissionGoal.fruits, 3, scaledGold: true),
  Mission(MissionGoal.fruits, 6, scaledGold: true),
  Mission(MissionGoal.fruits, 9, scaledGold: true),
  Mission(MissionGoal.fruits, 12, scaledGold: true),
  Mission(MissionGoal.fruits, 15, scaledGold: true),
];

/// Misiones de un piso. Un piso sin misiones no tiene candados.
List<Mission> missionsFor(String floorId) => switch (floorId) {
  'fruit-shop' => fruitShopMissions,
  'farm' ||
  'barnyard' ||
  'cereals' ||
  'flower-shop' ||
  'apiary' ||
  'mushrooms' ||
  'nursery' ||
  'greenhouse' ||
  'enchanted' => farmMissions,
  _ => const [],
};
