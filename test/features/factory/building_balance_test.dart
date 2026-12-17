import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// Los números del edificio antes del cambio del 2026-12-16.
const _antes = <String, Object>{
  'productPriceGrowth': 1.6,
  'productRewardGrowth': 1.4,
  'colorPriceGrowth': 1.2,
  'milestoneGoldBonusPercent': 30,
  'openingPremiumGoldPercent': 50,
  'fruitSaleMultiplier': 20,
  'fruitSaleMilestoneStep': 10,
};

const _ahora = <BalanceField, double>{
  BalanceField.productPriceGrowth: 1.25,
  BalanceField.productRewardGrowth: 1.15,
  BalanceField.colorPriceGrowth: 1.15,
  BalanceField.milestoneGoldBonusPercent: 10,
  BalanceField.openingPremiumGoldPercent: 0,
  BalanceField.fruitSaleMultiplier: 5,
  BalanceField.fruitSaleMilestoneStep: 2,
};

Progress _load({required int pricingVersion}) {
  final json = Progress().toJson()
    ..['balance'] = _antes
    ..['cargoPricingVersion'] = pricingVersion;
  return Progress.fromJson(json, version: SaveStore.currentVersion);
}

void main() {
  test('el edificio crece más despacio', () {
    const balance = GameBalance.defaults();
    for (final entry in _ahora.entries) {
      expect(balance[entry.key], entry.value, reason: entry.key.name);
    }
  });

  test('los hitos llegan en 10, 25, 50, 100, 200, 500, 1000, 2500…', () {
    final art = Progress().currentStand.art;
    // Desde 100 compras las bolas se juntan: cada una nueva vale 10, luego 100.
    int multiplier(int purchases) => FruitStand(art, [
      for (var i = 0; i < purchases; i++) ColoredBall(art.mainPigment),
    ]).pigmentMultiplier;

    expect(multiplier(9), 1);
    expect(multiplier(10), 2);
    expect(multiplier(25), 3);
    expect(multiplier(50), 4);
    expect(multiplier(100), 5);
    expect(multiplier(110), 6); // 200 bolas
    expect(multiplier(140), 7); // 500
    expect(multiplier(190), 8); // 1000
    expect(multiplier(205), 9); // 2500
    expect(multiplier(230), 10); // 5000
    expect(multiplier(280), 11); // 10000
  });

  test('una partida con los números viejos guardados toma los nuevos', () {
    final restored = _load(pricingVersion: 4);

    for (final entry in _ahora.entries) {
      expect(restored.balance[entry.key], entry.value, reason: entry.key.name);
    }
  });

  test('lo que se ajusta a mano después del cambio se respeta', () {
    final restored = _load(pricingVersion: 5);

    expect(restored.balance[BalanceField.productPriceGrowth], 1.6);
    expect(restored.balance[BalanceField.fruitSaleMultiplier], 20);
  });
}
