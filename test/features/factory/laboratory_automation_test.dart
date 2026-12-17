import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/boosts/domain/boost_balance.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/factory/game/laboratory_automation.dart';
import 'package:flutter_test/flutter_test.dart';

({FactoryGame game, LaboratoryAutomation automation}) _lab({
  required Object coins,
  Progress? progress,
}) {
  final base = progress ?? DevelopmentProfile.createLaboratoryProgress();
  base.coins = coins is BigInt ? coins : BigInt.from(coins as int);
  final game = FactoryGame(base, onEconomyChanged: () {});
  return (game: game, automation: LaboratoryAutomation(game));
}

int _balls(Progress progress) => progress.fruitStands.fold(
  0,
  (sum, stand) => sum + stand.coloredBalls.length,
);

final _rich = BigInt.from(10).pow(60);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('compras de una en una, la más barata primero', () {
    test('cada paso compra una sola cosa', () {
      final lab = _lab(coins: _rich);
      final ballsBefore = _balls(lab.game.progress);

      final bought = lab.automation.buyCheapest();

      expect(bought, 1);
      // Si fue una bola, se compró exactamente una.
      expect(_balls(lab.game.progress) - ballsBefore, lessThanOrEqualTo(1));
    });

    test('en cada paso se paga exactamente lo más barato disponible', () {
      final lab = _lab(coins: _rich);
      final progress = lab.game.progress;

      var steps = 0;
      while (steps < 150) {
        final options = lab.automation.candidates();
        if (options.isEmpty) break;
        // La lista viene ordenada de menor a mayor.
        for (var i = 1; i < options.length; i++) {
          expect(options[i].cost, greaterThanOrEqualTo(options[i - 1].cost));
        }
        final before = progress.coins;
        final cheapest = options.first.cost;

        expect(lab.automation.buyCheapest(), 1);

        expect(before - progress.coins, cheapest, reason: 'paso $steps');
        steps++;
      }
      expect(steps, greaterThan(20), reason: 'compró de verdad');
    });

    test('tras comprar una bola vuelve a elegir: no compra 10 seguidas', () {
      // Dos frutas: tras cada compra el precio de esa fruta sube y la otra
      // puede pasar a ser más barata.
      final lab = _lab(coins: _rich);
      final progress = lab.game.progress;
      final bought = <String>[];

      for (var i = 0; i < 80; i++) {
        final options = lab.automation.candidates();
        if (options.isEmpty) break;
        bought.add(options.first.label);
        lab.automation.buyCheapest();
      }

      // Si comprara de a 10, habría rachas largas de la misma fruta mientras
      // otra es más barata. Aquí ninguna racha supera lo que el precio dicta:
      // se comprueba que se alternó entre más de un producto.
      expect(bought.toSet().length, greaterThan(1));
      expect(progress.coins, lessThan(_rich));
    });

    test('gasta en ráfaga: muchas compras, de una en una', () {
      final lab = _lab(coins: _rich);

      final purchases = lab.automation.spend(
        maximum: 40,
        budget: const Duration(seconds: 10),
      );

      expect(purchases, 40);
    });

    test('se detiene cuando no puede pagar nada', () {
      final lab = _lab(coins: 0);

      expect(lab.automation.spend(), 0);
      expect(lab.automation.candidates(), isEmpty);
    });

    test('no vacía el dinero de golpe: respeta el máximo por ráfaga', () {
      final lab = _lab(coins: _rich);
      final before = lab.game.progress.coins;

      lab.automation.spend(maximum: 3, budget: const Duration(seconds: 10));

      expect(lab.game.progress.coins, lessThan(before));
      expect(lab.automation.candidates(), isNotEmpty);
    });

    test('nunca paga más de lo que tiene', () {
      final lab = _lab(coins: 5000);

      lab.automation.spend(maximum: 500);

      expect(lab.game.progress.coins >= BigInt.zero, isTrue);
    });
  });

  group('boosts y compradores especiales automáticos', () {
    test('reclama la oferta del Edificio y la de Construcciones', () {
      final progress = DevelopmentProfile.createLaboratoryProgress()
        ..boostState = {
          'offer': 'superProduction',
          'offerRemaining': 20,
          'petOffer': 'construction',
          'petOfferRemaining': 20,
        };
      final lab = _lab(coins: 0, progress: progress);
      expect(lab.game.boosts.offer, BoostKind.superProduction);
      expect(lab.game.boosts.petOffer, BoostKind.construction);

      final claimed = lab.automation.claimBoosts();

      expect(claimed, 2);
      expect(lab.game.boosts.active(BoostKind.superProduction), isTrue);
      expect(lab.game.boosts.active(BoostKind.construction), isTrue);
      expect(lab.game.boosts.offer, isNull);
      expect(lab.game.boosts.petOffer, isNull);
    });

    test('no hace nada si no hay nada que reclamar', () {
      final lab = _lab(coins: 0);

      expect(lab.automation.claimBoosts(), 0);
    });

    test('reclama los compradores especiales (pedido exprés)', () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final floor = progress.activeFloor;
      final stand = progress.fruitStands.last;
      progress.saveMarketTimeline(floor, [
        (
          artId: stand.art.id,
          quantity: 50,
          kind: MarketOrderKind.truck,
          remaining: const <QueuedCustomerOrder>[],
          priorityArtId: null,
          failedAttempts: 0,
          express: true,
          payout: BigInt.zero,
        ),
      ]);
      final lab = _lab(coins: 0, progress: progress);
      final order = lab.game.expressOrders().single;
      expect(order.canExpress, isTrue);

      final claimed = lab.automation.claimBoosts();

      expect(claimed, 1);
      expect(order.pendingCount, 0);
      expect(progress.coins, greaterThan(BigInt.zero));
      expect(lab.game.expressOrders(), isEmpty);
    });

    test('un pedido normal no se toma como exprés', () {
      final progress = DevelopmentProfile.createLaboratoryProgress();
      final floor = progress.activeFloor;
      final stand = progress.fruitStands.last;
      progress.saveMarketTimeline(floor, [
        (
          artId: stand.art.id,
          quantity: 50,
          kind: MarketOrderKind.truck,
          remaining: const <QueuedCustomerOrder>[],
          priorityArtId: null,
          failedAttempts: 0,
          express: false,
          payout: BigInt.zero,
        ),
      ]);
      final lab = _lab(coins: 0, progress: progress);

      expect(lab.automation.claimBoosts(), 0);
      expect(progress.coins, BigInt.zero);
    });
  });
}
