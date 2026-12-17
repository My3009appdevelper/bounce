import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/boosts/domain/boost_balance.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/market/domain/customer_market.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object> _boostState() => {
  'time': 120.0,
  'active': {'goldRush': 75.5},
  'cooldowns': {'goldRush': 135.5},
  'nextOfferIn': 12.0,
  'samples': [
    {'ago': 5.0, 'gold': '40'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('guardado', () {
    test('el estado de boosts viaja en el JSON del progreso', () {
      final progress = Progress()..boostState = _boostState();

      final json = jsonDecode(jsonEncode(progress.toJson()));
      final restored = Progress.fromJson(
        json as Map<String, dynamic>,
        version: SaveStore.currentVersion,
      );

      expect(restored.boostState, _boostState());
    });

    test('un guardado sin boosts (versiones anteriores) carga sin ellos', () {
      final json = jsonDecode(jsonEncode(Progress().toJson()));
      expect(json, isNot(contains('boosts')));

      final restored = Progress.fromJson(
        json as Map<String, dynamic>,
        version: 28,
      );

      expect(restored.boostState, isNull);
    });

    test('SaveStore escribe y vuelve a leer los boosts', () async {
      final directory = Directory.systemTemp.createTempSync('boost-save');
      addTearDown(() => directory.deleteSync(recursive: true));
      final store = SaveStore(directory);

      await store.save(Progress()..boostState = _boostState());
      final loaded = await SaveStore(directory).load();

      expect(loaded.boostState, _boostState());
    });

    test('el guardado en la nube no incluye los boosts', () {
      final progress = Progress()..boostState = _boostState();

      final snapshot = PlayerSaveSnapshot.capture(
        progress: progress,
        homeState: {
          'selected_id': 'home_layout_1',
          'layouts': [
            for (var index = 0; index < 3; index++)
              ScenarioDefinition(
                id: 'home_layout_${index + 1}',
                name: 'Home ${index + 1}',
                backgroundColor: '#87A85C',
                groundAsset: 'assets/images/grass.webp',
                seed: index + 1,
                objects: const [],
                worldSize: homeLayoutWorldSize,
              ).toJson(),
          ],
        },
      );

      expect(jsonEncode(snapshot.toJson()), isNot(contains('boost')));
    });

    test('el juego restaura los boosts y los vuelve a escribir al avanzar', () {
      final progress = Progress()..boostState = _boostState();
      final game = FactoryGame(progress, onEconomyChanged: () {});

      expect(game.boosts.remaining(BoostKind.goldRush), 75.5);

      for (var i = 0; i < 40; i++) {
        game.update(.1); // 4 s de juego
      }

      final saved = progress.boostState!;
      expect(
        ((saved['active'] as Map)['goldRush'] as num).toDouble(),
        closeTo(71.5, 1.2),
      );
    });
  });

  group('efectos', () {
    test('la superproducción acelera a las mascotas del corral', () {
      Map<String, int> run({required bool boosted}) {
        // A las mascotas solo les llegan los orbes.
        final progress = DevelopmentProfile.createLaboratoryProgress()
          ..floorOrbs['fruit-shop'] = 1;
        if (boosted) {
          progress.boostState = {
            'active': {'superProduction': BoostBalance.duration},
          };
        }
        final game = FactoryGame(progress, onEconomyChanged: () {});
        game.home.area = const Size(400, 300);
        final before = {
          for (final pet in homePets) pet.id: progress.homeConstruction(pet.id),
        };
        for (var i = 0; i < 400; i++) {
          game.update(.1); // 40 s de juego
        }
        return {
          for (final pet in homePets)
            pet.id: progress.homeConstruction(pet.id) - before[pet.id]!,
        };
      }

      final normal = run(boosted: false);
      final boosted = run(boosted: true);
      final normalTotal = normal.values.fold<int>(0, (a, b) => a + b);
      final boostedTotal = boosted.values.fold<int>(0, (a, b) => a + b);

      expect(normalTotal, greaterThan(0));
      expect(boostedTotal / normalTotal, closeTo(2, .3));
    });
  });

  group('pedido exprés', () {
    // Pedidos de avión con mucha producción: varias frutas por pedido.
    CustomerMarket marketFor(Progress progress, int seed) {
      for (final stand in progress.fruitStands) {
        stand.stock = 0;
        stand.totalSold = 0;
      }
      return CustomerMarket(
        progress,
        harvestsPerMinute: (_) => 1000000,
        random: math.Random(seed),
      );
    }

    List<CustomerOrder> planes(Progress progress, int seed) {
      final market = marketFor(progress, seed);
      final floor = progress.activeFloor;
      market.prepareFirstArrival(floor, MarketOrderKind.plane);
      market.advance(.1);
      for (var i = 0; i < 3; i++) {
        market.advance(25.1);
      }
      return market
          .ordersAt(floor)
          .where((order) => order.kind == MarketOrderKind.plane)
          .toList();
    }

    test('trae el doble de cada fruta, incluso por encima del límite', () {
      final normalLines = <int>{};
      final expressLines = <int>{};
      for (var seed = 0; seed < 40; seed++) {
        final progress = DevelopmentProfile.createLaboratoryProgress();
        for (final order in planes(progress, seed)) {
          for (final line in order.pendingLines) {
            (order.express ? expressLines : normalLines).add(line.quantity);
          }
        }
      }

      expect(normalLines, isNotEmpty);
      expect(expressLines, isNotEmpty, reason: 'ninguna semilla dio exprés');
      final limit = normalLines.reduce(math.max);
      expect(expressLines.reduce(math.min), greaterThanOrEqualTo(limit));
      expect(
        expressLines.reduce(math.max),
        limit * BoostBalance.expressSizeMultiplier,
      );
    });

    test('pagarlo cobra todas las frutas del pedido, con Fiebre de oro ×4', () {
      for (var seed = 0; seed < 40; seed++) {
        final progress = DevelopmentProfile.createLaboratoryProgress();
        final market = marketFor(progress, seed);
        final floor = progress.activeFloor;
        market.prepareFirstArrival(floor, MarketOrderKind.plane);
        market.advance(.1);
        for (var i = 0; i < 3; i++) {
          market.advance(25.1);
        }
        final order = market
            .ordersAt(floor)
            .where((o) => o.kind == MarketOrderKind.plane && o.canExpress)
            .firstOrNull;
        if (order == null) continue;
        final lines = order.pendingLines.toList();
        if (lines.length < 2) continue;

        BigInt expected(int income) =>
            lines.fold(
              BigInt.zero,
              (sum, line) =>
                  sum +
                  progress.fruitSalePrice(line.stand) *
                      BigInt.from(10) *
                      BigInt.from(line.quantity),
            ) *
            BigInt.from(BoostBalance.expressMultiplier * income);

        progress.incomeMultiplier = 2; // Fiebre de oro activa
        final before = progress.coins;
        expect(market.claimExpress(order), isTrue);

        expect(progress.coins - before, expected(2));
        expect(order.pendingCount, 0);
        // Pagar dos veces no es posible.
        expect(market.claimExpress(order), isFalse);
        return;
      }
      fail('ninguna semilla dio un exprés con varias frutas');
    });

    test('el exprés sobrevive a guardar y cargar', () {
      for (var seed = 0; seed < 40; seed++) {
        final progress = DevelopmentProfile.createLaboratoryProgress();
        final market = marketFor(progress, seed);
        final floor = progress.activeFloor;
        market.prepareFirstArrival(floor, MarketOrderKind.plane);
        market.advance(.1);
        for (var i = 0; i < 3; i++) {
          market.advance(25.1);
        }
        final orders = market.ordersAt(floor).toList();
        if (!orders.any((o) => o.express)) continue;

        final restored = Progress.fromJson(
          jsonDecode(jsonEncode(progress.toJson())) as Map<String, dynamic>,
          version: SaveStore.currentVersion,
        );
        final again = CustomerMarket(
          restored,
          harvestsPerMinute: (_) => 0,
          random: math.Random(1),
        );
        final back = again.ordersAt(restored.activeFloor).toList();

        expect(
          back.where((o) => o.express).length,
          orders.where((o) => o.express).length,
        );
        expect(
          back.map((o) => o.pendingLines.map((l) => l.quantity).toList()),
          orders.map((o) => o.pendingLines.map((l) => l.quantity).toList()),
        );
        return;
      }
      fail('ninguna semilla dio un exprés');
    });
  });
}
