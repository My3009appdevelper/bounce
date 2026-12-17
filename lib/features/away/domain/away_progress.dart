import 'dart:math' as math;

import '../../factory/catalog/floor_catalog.dart';
import '../../factory/domain/progress.dart';
import '../../factory/game/arena_simulation.dart';
import '../../home/domain/home_simulation.dart';
import '../../market/domain/market_balance_rules.dart';
import '../../pets/catalog/pet_catalog.dart';
import 'away_clock.dart';

/// Lo que pasó mientras el jugador no estaba.
class AwayReport {
  const AwayReport({
    required this.away,
    required this.bounceGold,
    required this.salesGold,
    required this.customers,
    required this.fruitSold,
    required this.fruitHarvested,
    required this.completedArtIds,
    required this.petLevels,
    required this.unlockedPetIds,
    required this.builtAssetIds,
    required this.bubbles,
  });

  final Duration away;

  /// Oro en décimas, como el resto de la economía.
  final BigInt bounceGold;
  final BigInt salesGold;
  final int customers;
  final int fruitSold;
  final int fruitHarvested;
  final List<String> completedArtIds;

  /// Niveles que subió cada mascota (solo las que subieron), por id.
  final Map<String, int> petLevels;

  /// Mascotas que se desbloquearon durante la ausencia.
  final List<String> unlockedPetIds;
  final List<String> builtAssetIds;

  /// Globitos de material listos para recoger.
  final int bubbles;

  BigInt get gold => bounceGold + salesGold;
}

/// Las mascotas avanzan por tramos para que lo que se desbloquea a media
/// ausencia empiece a avanzar.
const _homeStep = 300.0;

/// Aplica a la partida los segundos de juego que valen la ausencia. No cuenta
/// ni consume ningún boost.
AwayReport settleAwayProgress({
  required Duration away,
  required Progress progress,
  required ArenaSimulation arena,
  required HomeSimulation home,
}) {
  final seconds = awayEffectiveSeconds(away);
  var bounceGold = BigInt.zero;
  var salesGold = BigInt.zero;
  var customers = 0;
  var fruitSold = 0;
  var fruitHarvested = 0;
  final completed = <String>[];
  final petLevels = <String, int>{};
  final built = <String>[];
  final unlockedPets = <String>[];

  if (seconds > 0) {
    final unlockedBefore = {
      for (final pet in homePets)
        if (home.isUnlocked(pet)) pet.id,
    };
    arena.syncArena();
    // Solo los puestos que ya existían: la fruta que se abra ahora no avanza.
    for (final stand in [...progress.fruitStands]) {
      final bounces = (arena.bouncesPerSecond(stand) * seconds).floor();
      final result = progress.creditAwayBounces(stand, bounces);
      bounceGold += result.gold;
      fruitHarvested += result.harvested;
      if (result.completedArtId case final id?) completed.add(id);
    }
    final floors = progress.catalog.floors.take(progress.arenaLevel).toList();
    for (final floor in floors) {
      _paintBackground(progress, arena, floor, seconds);
      final sales = _sellToCustomers(progress, floor, seconds);
      salesGold += sales.gold;
      customers += sales.customers;
      fruitSold += sales.fruit;
    }
    arena.syncArena();

    int levelOf(PetDefinition pet) =>
        pet.levelAt(progress.homeConstruction(pet.id));
    final levelsBefore = {for (final pet in homePets) pet.id: levelOf(pet)};
    final builtBefore = home.unlockedHomeObjectAssetIds;
    final boost = home.constructionMultiplier;
    home.constructionMultiplier = 1;
    for (var left = seconds; left > 0; left -= _homeStep) {
      final step = math.min(left, _homeStep);
      home.advance(step, workSeconds: step);
    }
    home.constructionMultiplier = boost;
    for (final pet in homePets) {
      final gained = levelOf(pet) - levelsBefore[pet.id]!;
      if (gained > 0) petLevels[pet.id] = gained;
    }
    unlockedPets.addAll([
      for (final pet in homePets)
        if (home.isUnlocked(pet) && !unlockedBefore.contains(pet.id)) pet.id,
    ]);
    built.addAll(home.unlockedHomeObjectAssetIds.difference(builtBefore));
  }

  return AwayReport(
    away: away,
    bounceGold: bounceGold,
    salesGold: salesGold,
    customers: customers,
    fruitSold: fruitSold,
    fruitHarvested: fruitHarvested,
    completedArtIds: completed,
    petLevels: petLevels,
    unlockedPetIds: unlockedPets,
    builtAssetIds: built,
    bubbles: home.materialBubbles.value.length,
  );
}

/// Las bolas especiales siguen pintando el fondo del piso.
void _paintBackground(
  Progress progress,
  ArenaSimulation arena,
  FloorDefinition floor,
  double seconds,
) {
  if (progress.backgroundReady(floor)) return;
  final board = arena.floorBoard(floor);
  board.advance(progress, 0);
  var rate = 0.0;
  var weight = 0;
  for (final ball in board.balls) {
    final width = 2 * (FloorBuildArena.halfWidth - ball.radius);
    final height = 2 * (FloorBuildArena.halfHeight - ball.radius);
    rate +=
        (ball.velocity.x.abs() / width + ball.velocity.y.abs() / height) *
        ball.weight;
    weight += ball.weight;
  }
  if (weight == 0) return;
  final cells = (rate * seconds).floor();
  if (cells > 0) progress.creditBackgroundBounce(floor, weight: cells);
}

/// Clientes que habrían llegado, hasta donde alcanzan las frutas.
({BigInt gold, int customers, int fruit}) _sellToCustomers(
  Progress progress,
  FloorDefinition floor,
  double seconds,
) {
  var gold = BigInt.zero;
  var customers = 0;
  var fruit = 0;
  final balance = progress.balance;
  for (final kind in MarketOrderKind.values) {
    if (!progress.marketUnlocked(floor, kind)) continue;
    final interval = switch (kind) {
      MarketOrderKind.retail => progress.customerArrivalSeconds(floor),
      MarketOrderKind.truck => progress.truckArrivalSeconds(floor),
      MarketOrderKind.ship => progress.shipArrivalSeconds(floor),
      _ => progress.extraSeconds(floor, kind),
    };
    final arrivals = seconds ~/ interval;
    if (arrivals <= 0) continue;
    final advanced = kind.index >= 3;
    final level = advanced
        ? progress
              .extraLevel(floor, kind)
              .clamp(1, MarketBalanceRules.advancedOrderLevels)
        : 1;
    final minimum = MarketBalanceRules.orderMinimum(balance, kind);
    final maximum = advanced
        ? MarketBalanceRules.advancedOrderCapacity(balance, kind, level)
        : MarketBalanceRules.orderMaximum(balance, kind);
    final size = math.max(1, ((minimum + maximum) / 2).round());
    // Como en vivo: cada fila pide de todos los pisos abiertos.
    final wanted = {
      for (final source in progress.catalog.floors.take(progress.arenaLevel))
        ...source.products.take(
          advanced
              ? MarketBalanceRules.unlockedFruitCount(
                  source.products.length,
                  level,
                )
              : source.products.length,
        ),
    };
    final stands = [
      for (final stand in progress.fruitStands)
        if (wanted.contains(stand.art) &&
            progress.isArtworkComplete(stand.art) &&
            stand.stock > 0 &&
            (kind != MarketOrderKind.truck || stand.truckMarketUnlocked) &&
            (kind != MarketOrderKind.ship || stand.shipMarketUnlocked))
          stand,
    ];
    final total = stands.fold(0, (sum, stand) => sum + stand.stock);
    if (total == 0) continue;
    final sold = math.min(arrivals * size, total);
    // Se reparte según lo que hay de cada fruta.
    final shares = [
      for (final stand in stands)
        (BigInt.from(sold) * BigInt.from(stand.stock) ~/ BigInt.from(total))
            .toInt(),
    ];
    var rest = sold - shares.fold(0, (sum, share) => sum + share);
    for (var i = 0; i < shares.length && rest > 0; i++) {
      if (shares[i] >= stands[i].stock) continue;
      shares[i]++;
      rest--;
    }
    for (var i = 0; i < stands.length; i++) {
      if (shares[i] <= 0) continue;
      gold += progress.sellFruitAway(stands[i], shares[i]);
      fruit += shares[i];
    }
    customers += (sold + size - 1) ~/ size;
  }
  return (gold: gold, customers: customers, fruit: fruit);
}
