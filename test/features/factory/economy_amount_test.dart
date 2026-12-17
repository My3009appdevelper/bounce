import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/factory/game/arena_simulation.dart';
import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/formatting/economy_amount.dart';
import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/core/storage/save_store.dart';

void main() {
  test('BigInt money grows, buys and sells above 10^100', () {
    final balance = GameBalance.fromJson({'reward': '1e100'});
    final progress = DevelopmentProfile.createLaboratoryProgress()
      ..applyBalance(balance);
    final stand = progress.fruitStands.first;
    final reward = progress.rewardAt(stand);

    expect(reward, greaterThan(BigInt.from(10).pow(100)));
    expect(progress.sellFruit(stand, 1), greaterThan(BigInt.from(10).pow(100)));
    expect(
      progress.creditExpressOrder(stand, 2, multiplier: 2),
      greaterThan(BigInt.from(10).pow(100)),
    );
    expect(progress.coins, greaterThan(BigInt.from(10).pow(100)));

    stand.coloredBalls.addAll(
      List<ColoredBall>.generate(
        4000,
        (_) => ColoredBall(stand.art.mainPigment),
      ),
    );
    final price = progress.price(Upgrade.ball, stand: stand);
    expect(price, greaterThan(BigInt.from(10).pow(100)));

    progress.coins = price;
    expect(progress.buy(Upgrade.ball, stand: stand), isTrue);
    expect(progress.coins, BigInt.zero);
  });

  test('continuous physics credits huge rewards with many active balls', () {
    final progress = Progress()
      ..applyBalance(GameBalance.fromJson({'reward': '1e100'}));
    final stand = progress.currentStand;
    stand.coloredBalls.addAll(
      List<ColoredBall>.generate(64, (_) => ColoredBall(stand.art.mainPigment)),
    );
    final simulation = ArenaSimulation(progress);

    for (var frame = 0; frame < 600; frame++) {
      simulation.step(1 / 60);
    }

    expect(progress.coins, greaterThan(BigInt.zero));
    expect(progress.earned, progress.coins);
    expect(progress.coins.toString().length, greaterThan(100));
  });

  test(
    'new local saves round-trip decimal strings without losing precision',
    () async {
      final value = BigInt.from(10).pow(120) + BigInt.from(123456789);
      final progress = Progress()
        ..coins = value
        ..earned = value;
      final directory = await Directory.systemTemp.createTemp('bounce-amount-');
      try {
        await SaveStore(directory).save(progress);
        final jsonFile = File(
          '${directory.path}${Platform.pathSeparator}bounceball-1.json',
        );
        final raw = await jsonFile.readAsString();
        expect(raw, contains('"coins":"$value"'));
        expect(raw, isNot(contains('Infinity')));

        final restored = await SaveStore(directory).load();
        expect(restored.coins, value);
        expect(restored.earned, value);
        expect(restored.toJson()['coins'], value.toString());
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'Home land expansions charge escalating prices and persist locally',
    () async {
      final progress = Progress()..initializeHomeLandProgress(0);
      expect(progress.nextHomeLandExpansionPrice, BigInt.from(10000000));
      expect(formatCoinsForPrice(progress.nextHomeLandExpansionPrice), '1m');

      progress.coins = BigInt.from(10000000);
      expect(progress.buyHomeLandExpansion(maxLevel: 6), isTrue);
      expect(progress.coins, BigInt.zero);
      expect(progress.homeLandExpansionLevel, 1);
      expect(progress.homeLandExpansionPurchaseCount, 1);
      expect(progress.nextHomeLandExpansionPrice, BigInt.from(15000000));
      expect(formatCoinsForPrice(progress.nextHomeLandExpansionPrice), '1.5m');
      expect(formatCoinsForPrice(BigInt.from(22500000)), '2.25m');
      expect(formatCoinsForPrice(BigInt.from(33750000)), '3.375m');

      final directory = await Directory.systemTemp.createTemp('bounce-land-');
      try {
        final store = SaveStore(directory);
        await store.save(progress);
        final restored = await store.load();
        expect(restored.homeLandExpansionLevel, 1);
        expect(restored.homeLandExpansionPurchaseCount, 1);
        expect(restored.nextHomeLandExpansionPrice, BigInt.from(15000000));
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'legacy integer saves remain readable and balances preserve large bases',
    () {
      final legacy = Progress().toJson();
      legacy['coins'] = 9007199254740991;
      legacy['earned'] = 9007199254740991;
      final restored = Progress.fromJson(legacy, version: 26);
      expect(restored.coins, BigInt.from(9007199254740991));

      final custom = GameBalance.fromJson({'colorPrice': '1e100'});
      final oneHundredDigits = BigInt.from(10).pow(100).toString();
      expect(
        custom.money(BalanceField.colorPrice).toDecimalString(),
        oneHundredDigits,
      );
      expect(custom.toJson()['colorPrice'], oneHundredDigits);
      expect(DecimalRatio.fromNum(1.2).pow(2).toDecimalString(), '1.44');
    },
  );

  test(
    'compact currency continues with letter pairs after the named suffixes',
    () {
      BigInt ten(int power) => BigInt.from(10).pow(power);
      expect(formatCompactMoney(1000000), '1m');
      expect(formatCompactMoney(ten(18)), '1qi');
      expect(formatCompactMoney(ten(21)), '1aa');
      expect(formatCompactMoney(ten(24)), '1ab');
      expect(formatCompactMoney(ten(100)), '10ba');
      expect(formatCoins(ten(101)), '10ba');
      expect(formatCoinsForPrice(ten(22)), '1aa');
      expect(formatCompactMoney(ten(2040)), '1zz');
      expect(formatCompactMoney(ten(2043)), '1e2043');
    },
  );

  test('large balance amounts cannot leak infinity through legacy doubles', () {
    final balance = GameBalance.fromJson({'reward': '1e1000'});

    expect(() => balance[BalanceField.reward], throwsRangeError);
  });

  test('old Home land progress preserves its area and purchase price step', () {
    final oldSave = Progress().toJson()..['homeLandExpansionLevel'] = 1;
    final progress = Progress.fromJson(oldSave, version: 28);

    expect(progress.needsHomeLandProgressMigration, isTrue);
    expect(progress.homeLandExpansionPurchaseCount, 1);

    progress.migrateHomeLandProgress(
      level: 3,
      purchasedExpansionCount: progress.homeLandExpansionPurchaseCount,
    );
    expect(progress.homeLandExpansionLevel, 3);
    expect(progress.needsHomeLandProgressMigration, isFalse);
    expect(progress.nextHomeLandExpansionPrice, BigInt.from(15000000));
  });

  test(
    'save payload is valid JSON and contains no binary numeric overflow',
    () {
      final progress = Progress()
        ..coins = BigInt.from(10).pow(180)
        ..earned = BigInt.from(10).pow(180);
      final decoded =
          jsonDecode(jsonEncode(progress.toJson())) as Map<String, dynamic>;
      expect(decoded['coins'], BigInt.from(10).pow(180).toString());
    },
  );
}
