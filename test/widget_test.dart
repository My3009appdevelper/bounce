import 'dart:io';
import 'dart:math';

import 'package:bounce_ball/factory_game.dart';
import 'package:bounce_ball/artwork_panel.dart';
import 'package:bounce_ball/bancal_layout.dart';
import 'package:bounce_ball/bounce_theme.dart';
import 'package:bounce_ball/collection_page.dart';
import 'package:bounce_ball/customer_market.dart';
import 'package:bounce_ball/customer_arrival.dart';
import 'package:bounce_ball/floor_catalog.dart';
import 'package:bounce_ball/game_balance.dart';
import 'package:bounce_ball/main.dart';
import 'package:bounce_ball/pixel_art.dart';
import 'package:bounce_ball/planting_bed.dart';
import 'package:bounce_ball/progress.dart';
import 'package:bounce_ball/save_store.dart';
import 'package:bounce_ball/upgrade_page.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final cherryArt = campaignArtwork.first;
void _finishCurrentCanvas(Progress progress) {
  final art = progress.currentArt!;
  progress.creditBounce(
    null,
    weight: art.canvasCells - progress.paintedCells(art),
  );
}

void main() {
  test('A new fruit keeps the previous price as its opening reference', () {
    final progress =
        Progress(
            balance: GameBalance.fromJson({
              'colorPrice': 10,
              'colorPriceGrowth': 1.4,
              'laterColorPriceGrowthBonus': .2,
              'productPriceGrowth': 2.6,
            }),
          )
          ..coins = 100000
          ..earned = 100000;
    final cherry = progress.currentStand;
    for (var purchase = 0; purchase < 10; purchase++) {
      expect(progress.buy(Upgrade.ball, stand: cherry), isTrue);
    }
    expect(progress.price(Upgrade.ball, stand: cherry), 2900);
    _finishCurrentCanvas(progress);
    final lemon = progress.currentStand;
    expect(progress.price(Upgrade.ball, stand: lemon), 2900);
    expect(progress.buy(Upgrade.ball, stand: cherry), isTrue);
    expect(progress.price(Upgrade.ball, stand: lemon), 2900);
    expect(progress.buy(Upgrade.ball, stand: lemon), isTrue);
    expect(progress.price(Upgrade.ball, stand: lemon), 4060);
    final restored = Progress.fromJson(progress.toJson(), version: 16);
    expect(restored.price(Upgrade.ball), 4060);
    final legacy = Progress.fromJson(progress.toJson(), version: 14);
    expect(legacy.price(Upgrade.ball), greaterThan(4060));
  });

  test(
    'Adding a floor continues the economy and opens it in old completed saves',
    () {
      final first = defaultFloorCatalog.floors.first;
      final nextArt = PixelArt(
        'test-product',
        'Producto',
        'Product',
        ['M'],
        palette: [Pigment.mint],
      );
      final next = FloorDefinition(
        id: 'test-floor',
        englishName: 'Test',
        spanishName: 'Prueba',
        products: [nextArt],
        columns: 4,
      );
      final catalog = FloorCatalog([first, next]);
      final previous = Progress();
      while (previous.currentArt != null) {
        _finishCurrentCanvas(previous);
      }

      previous.creditBackgroundBounce(
        first,
        weight: first.backgroundCells,
        white: false,
      );
      final restored = Progress.fromJson(
        previous.toJson(),
        version: 13,
        catalog: catalog,
      );
      expect(restored.coins, previous.coins);
      expect(restored.currentArt, nextArt);
      expect(restored.arenaLevel, 2);
      expect(restored.fruitStands, hasLength(7));
      expect(next.plots.single.column, 0);
      expect(next.columnCount, 1);
      expect(restored.catalog.tierOf(nextArt), 6);
      expect(restored.price(Upgrade.ball), 680);
    },
  );

  test(
    'A blocked customer waits while a later order sells and survives reload',
    () {
      final progress = Progress();
      final cherry = progress.currentStand;
      _finishCurrentCanvas(progress);
      final lemon = progress.currentStand;
      final floor = progress.activeFloor;
      progress.saveCustomerQueue(floor, [
        (artId: lemon.art.id, quantity: 2),
        (artId: cherry.art.id, quantity: 1),
      ]);
      final market = CustomerMarket(
        progress,
        random: Random(7),
        harvestsPerMinute: (_) => .25,
      );
      final initialBalance = progress.coins;
      final sale = market.advance(.05);
      expect(sale.gold, progress.fruitSalePrice(cherry) * 10);
      expect(
        market
            .ordersAt(floor)
            .singleWhere((order) => order.phase == CustomerPhase.leaving)
            .payout,
        sale.gold,
      );
      expect(cherry.stock, 0);
      expect(progress.coins, initialBalance + sale.gold);
      expect(market.ordersAt(floor).first.phase, CustomerPhase.waiting);
      expect(market.ordersAt(floor).first.stand, lemon);
      expect(
        progress
            .customerOrdersAt(floor)
            .where((order) => order.artId == lemon.art.id)
            .single
            .quantity,
        2,
      );

      final restored = Progress.fromJson(progress.toJson(), version: 17);
      expect(restored.customerOrdersAt(restored.activeFloor).first, (
        artId: lemon.art.id,
        quantity: 2,
      ));
      expect(restored.coins, progress.coins);
      expect(restored.fruitStands.first.stock, 0);
    },
  );

  test('Slow plots get small orders', () {
    for (var seed = 0; seed < 10; seed++) {
      final fresh = Progress();
      fresh.currentStand.stock = 6;
      final market = CustomerMarket(
        fresh,
        random: Random(seed),
        harvestsPerMinute: (_) => .25,
      );
      market.advance(30);
      expect(
        market.ordersAt(fresh.activeFloor).single.quantity,
        inInclusiveRange(1, 2),
      );
    }
  });

  test(
    'Sale price follows the bounce reward and its multiplier survives reload',
    () {
      final progress = Progress();
      final stand = progress.currentStand;
      expect(progress.fruitSalePrice(stand), 20);
      while (stand.ballCount < 20) {
        stand.coloredBalls.add(ColoredBall(stand.palette.first));
      }
      expect(progress.rewardAt(stand), 16);
      expect(progress.fruitSalePrice(stand), 56);
      progress.applyBalance(
        GameBalance.fromJson({
          'milestoneGoldBonusPercent': 0,
          'fruitSaleMultiplier': 15,
          'fruitSaleMilestoneStep': 0,
          'harvestSalePercent': 10,
        }),
      );
      expect(progress.rewardAt(stand), 10);
      expect(stand.pigmentMultiplier, 4);
      expect(progress.fruitSalePrice(stand), 15);
      final restored = Progress.fromJson(progress.toJson(), version: 23);
      expect(restored.fruitSalePrice(restored.currentStand), 15);
    },
  );

  test('Small bounce reward increases accumulate across purchases', () {
    final progress = Progress(
      balance: GameBalance.fromJson({
        'rewardIncrease': .005,
        'fruitSaleMilestoneStep': 0,
        'milestoneGoldBonusPercent': 0,
      }),
    )..coins = 10000;
    expect(progress.reward, 10);
    for (var purchase = 0; purchase < 20; purchase++) {
      expect(progress.buy(Upgrade.ball), isTrue);
    }
    expect(progress.reward, 11);
    expect(progress.fruitSalePrice(progress.currentStand), 22);
  });

  test('Customer arrival upgrades are saved and shorten the interval', () {
    final progress = Progress()
      ..coins = 10000000000
      ..earned = 10000000000;
    final floor = progress.activeFloor;
    expect(progress.customerArrivalSeconds(floor), 30);
    expect(progress.arrivalUpgradePrice(floor), 20000);
    expect(progress.queueUpgradePrice(floor), 25000);
    for (var level = 0; level < 10; level++) {
      expect(progress.upgradeArrival(floor), isTrue);
      expect(progress.upgradeQueue(floor), isTrue);
    }
    final restored = Progress.fromJson(progress.toJson(), version: 18);
    expect(restored.customerArrivalSeconds(floor), 20);
    expect(restored.queueCapacity(floor), 14);
    expect(restored.customerArrivalSeconds(floor, next: true), 19);
  });

  test('Order sizes respond to the harvest rate of any unlocked stand', () {
    int sizeAt(double rate) {
      final progress = Progress();
      final market = CustomerMarket(
        progress,
        random: Random(7),
        harvestsPerMinute: (_) => rate,
      );
      market.advance(30);
      return market.ordersAt(progress.activeFloor).single.quantity;
    }

    expect(sizeAt(.25), 1);
    expect(sizeAt(18), inInclusiveRange(5, 9));
    expect(sizeAt(1000), inInclusiveRange(10, 20));
  });

  test('Full retail queue admits a stocked truck that survives reload', () {
    final progress = Progress(
      balance: GameBalance.fromJson({
        'customerInitialSeats': 1,
        'customerWholesaleMax': 21,
      }),
    );
    final floor = progress.activeFloor;
    final cherry = progress.currentStand;
    _finishCurrentCanvas(progress);
    cherry.stock = 40;
    progress.saveCustomerQueue(floor, [(artId: cherry.art.id, quantity: 1)]);
    final market = CustomerMarket(progress, harvestsPerMinute: (_) => 8);
    market.advance(30);
    final truck = market
        .ordersAt(floor)
        .singleWhere((order) => order.kind == MarketOrderKind.truck);
    expect(truck.wholesale, isTrue);
    expect(truck.quantity, 21);
    expect(progress.wholesaleOrdersAt(floor).single.quantity, 21);
    progress.saveCustomerQueue(floor, [(artId: cherry.art.id, quantity: 1)]);
    final restored = Progress.fromJson(progress.toJson(), version: 21);
    final loadedMarket = CustomerMarket(restored, harvestsPerMinute: (_) => 8);
    final sale = loadedMarket.advance(.05);
    expect(loadedMarket.ordersAt(floor).first.wholesale, isTrue);
    expect(loadedMarket.ordersAt(floor).first.phase, CustomerPhase.leaving);
    expect(
      sale.gold,
      restored.fruitSalePrice(restored.fruitStands.first) * 210,
    );
    expect(restored.customerOrdersAt(floor).single.quantity, 1);
    expect(restored.wholesaleOrdersAt(floor), isEmpty);
  });

  test('Five trucks wait in arrival order until their fruit is ready', () {
    final progress = Progress(
      balance: GameBalance.fromJson({
        'customerWholesaleMax': 27,
        'customerInterval': 3600,
      }),
    );
    final floor = progress.activeFloor;
    final cherry = progress.currentStand;
    _finishCurrentCanvas(progress);
    final market = CustomerMarket(
      progress,
      harvestsPerMinute: (_) => 90,
      random: Random(7),
    );
    cherry.stock = 29;
    market.advance(120);
    expect(progress.wholesaleUnlockedFor(cherry), isFalse);
    cherry.stock = 30;
    market.advance(.05);
    expect(progress.wholesaleUnlockedFor(cherry), isTrue);
    cherry.stock = 0;
    for (var arrival = 0; arrival < 6; arrival++) {
      market.advance(120);
    }
    final trucks = market
        .ordersAt(floor)
        .where((order) => order.wholesale)
        .toList();
    expect(trucks, hasLength(5));
    expect(
      trucks.every((order) => order.phase == CustomerPhase.waiting),
      isTrue,
    );
    final reloaded = Progress.fromJson(progress.toJson(), version: 21);
    expect(reloaded.wholesaleUnlockedFor(reloaded.fruitStands.first), isTrue);
    expect(
      reloaded.wholesaleOrdersAt(floor).map((order) => order.quantity),
      trucks.map((order) => order.quantity),
    );
    cherry.stock = trucks.first.quantity - 1;
    expect(market.advance(.05).gold, 0);
    cherry.stock++;
    expect(
      market.advance(.05).gold,
      progress.fruitSalePrice(cherry) * trucks.first.quantity * 10,
    );
    expect(trucks.first.phase, CustomerPhase.leaving);
  });

  test(
    'Pigment milestones apply to each parcel and preserve white bounces',
    () {
      for (final (count, multiplier) in [
        (4, 1),
        (5, 2),
        (9, 2),
        (10, 3),
        (15, 4),
        (20, 4),
        (25, 5),
        (50, 6),
        (75, 7),
        (100, 8),
      ]) {
        final progress = Progress();
        final stand = progress.currentStand;
        final pigment = stand.palette.first;
        while (stand.ballCount < count) {
          stand.coloredBalls.add(ColoredBall(pigment));
        }
        expect(stand.pigmentMultiplier, multiplier);
        progress.creditBounce(null);
        expect(progress.paintedCells(stand.art), 1);
        progress.creditBounce(pigment);
        expect(progress.paintedCells(stand.art), 1 + multiplier);
        expect(progress.coins, 2 * (10 + 2 * (multiplier - 1)));
      }
    },
  );

  test('Gold and production use whole numbers with compact suffixes', () {
    expect(formatCoins(0), '0');
    expect(formatCoins(9), '0');
    expect(formatCoins(9999), '999');
    expect(formatCoins(10009), '1k');
    expect(formatCoins(11000), '1.1k');
    expect(formatCoins(123456789), '12.3m');
    expect(formatCompactMoney(999999), '999.9k');
    expect(formatCompactMoney(1000000), '1m');
    expect(formatCompactMoney(1000000000), '1b');
    expect(formatCompactMoney(1000000000000), '1t');
    expect(formatWholeNumber(1234567), '1,234,567');
  });

  test(
    'Finished stands grow new fruit independently and save their progress',
    () {
      final progress = Progress();
      for (var index = 0; index < 2; index++) {
        _finishCurrentCanvas(progress);
      }
      final cherry = progress.fruitStands[0];
      final lemon = progress.fruitStands[1];
      final apple = progress.fruitStands[2];
      for (var count = 0; count < 25; count++) {
        progress.creditBounce(null, stand: cherry);
      }
      for (var count = 0; count < 50; count++) {
        progress.creditBounce(null, stand: lemon);
      }
      final appleColor = apple.palette.first;
      progress.creditBounce(appleColor, stand: apple);
      final restored = Progress.fromJson(progress.toJson(), version: 19);
      expect(restored.paintedCells(cherry.art), 25);
      expect(restored.paintedCells(lemon.art), 50);
      expect(restored.paintedCells(apple.art), 1);
      expect(restored.fruitStands.map((stand) => stand.stock), [1, 1, 0]);
    },
  );

  test('The grid expands with unlocks and centers incomplete rows', () {
    final floor = defaultFloorCatalog.floors.first;
    const size = Size(360, 272);
    final layouts = [
      for (var count = 1; count <= 6; count++)
        BancalLayout(size, floor, visibleCount: count),
    ];
    expect(layouts.map((layout) => layout.rowCount), [1, 1, 1, 2, 2, 2]);
    expect(layouts.map((layout) => layout.columnCount), [1, 2, 3, 3, 3, 3]);
    final first = layouts.first.plotBounds(layouts.first.plotAt(0));
    final second = layouts[1].plotBounds(layouts[1].plotAt(0));
    expect(first.center.dx, closeTo(size.width / 2, 1e-9));
    expect(first.width, greaterThan(second.width));
    final fourth = layouts[3].plotBounds(layouts[3].plotAt(3));
    expect(fourth.center.dx, closeTo(size.width / 2, 1e-9));
    expect(fourth.bottom, closeTo(size.height, 1e-9));
  });

  test('The six plots fit in two aligned rows on phone and tablet', () {
    for (final size in [
      const Size(360, 272),
      const Size(768, 300),
      const Size(320, 520),
    ]) {
      final floor = defaultFloorCatalog.floors.first;
      final layout = BancalLayout(size, floor);
      final first = layout.plotBounds(floor.plots.first);
      final last = layout.plotBounds(floor.plots.last);
      expect(first.left, greaterThanOrEqualTo(-1e-9));
      expect(last.right, lessThanOrEqualTo(size.width + 1e-9));
      expect((first.left + last.right) / 2, closeTo(size.width / 2, 1e-9));
      expect(last.bottom, closeTo(size.height, 1e-9));

      for (final (index, plot) in floor.plots.indexed) {
        expect(plot.row, index ~/ 3);
        expect(plot.column, index % 3);
        final bed = layout.plotBounds(plot);
        final soil = layout.playBounds(plot);
        final header = layout.plotHeader(plot);
        expect(
          bed.width / bed.height,
          closeTo(PlantingBed.width / PlantingBed.height, 1e-9),
        );
        expect(header.center.dx, closeTo(bed.center.dx, 1e-9));
        expect(header.bottom, closeTo(bed.top, 1e-9));
        expect(bed.contains(soil.topLeft), isTrue);
        expect(bed.contains(soil.bottomRight), isTrue);
        expect(
          soil.width,
          closeTo(
            (PlantingBed.soilRight - PlantingBed.soilLeft) * layout.scale,
            1e-9,
          ),
        );
        for (final other in floor.plots.where((other) => other != plot)) {
          expect(bed.overlaps(layout.plotBounds(other)), isFalse);
        }
        if (plot.column > 0) {
          final previous = layout.plotBounds(floor.plots[index - 1]);
          expect(bed.left, greaterThan(previous.right));
        }
      }
    }
  });

  testWidgets(
    'Play shows fruit above the plots and opens the current drawing',
    (tester) async {
      final progress = Progress();
      _finishCurrentCanvas(progress);
      final lemon = progress.currentArt!;
      final lemonColor = lemon.requirements.keys.first;
      progress.creditBounce(lemonColor);

      await tester.pumpWidget(
        MaterialApp(
          home: FactoryScreen(
            onLanguage: (_) {},
            onAppearance: (_) {},
            openStore: () async => _MemorySaveStore(progress),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Floor 1: Fruit shop'), findsOneWidget);
      expect(find.byType(WoodPlaque), findsNWidgets(2));
      expect(find.byType(FruitStandHeader), findsNWidgets(2));
      final stock = find.byKey(const ValueKey('fruit-stock-cherry'));
      final balls = find.byKey(const ValueKey('stand-ball-count-cherry'));
      expect(tester.widget<Text>(stock).data, '1');
      Size badgeSize(Finder text) => tester.getSize(
        find.ancestor(of: text, matching: find.byType(PlotCountBadge)),
      );
      expect(badgeSize(balls).width, closeTo(badgeSize(stock).width, 1e-9));
      expect(badgeSize(balls).height, closeTo(badgeSize(stock).height, 1e-9));

      Finder inHeader(PixelArt art, Type type) => find.descendant(
        of: find.byKey(ValueKey('fruit-header-${art.id}')),
        matching: find.byType(type),
      );

      expect(find.byType(LinearProgressIndicator), findsNothing);
      final lemonThumbnail = inHeader(lemon, PixelPicture);
      final lemonImage = tester.widget<PixelPicture>(lemonThumbnail);
      expect(
        lemonImage.pigmentCount(lemonColor),
        lemon.pigmentInPrefix(lemonColor, 1),
      );
      final cherryImage = tester.widget<PixelPicture>(
        inHeader(cherryArt, PixelPicture),
      );
      for (final entry in cherryArt.requirements.entries) {
        expect(cherryImage.pigmentCount(entry.key), entry.value);
      }
      final locked = campaignArtwork[2];
      expect(inHeader(locked, PixelPicture), findsNothing);
      expect(find.byKey(ValueKey('buy-ball-${locked.id}')), findsNothing);
      expect(lemonImage.silhouette, isNull);
      final lemonPlot = find.byKey(ValueKey('buy-ball-${lemon.id}'));
      expect(
        tester.getRect(lemonThumbnail).bottom,
        lessThan(tester.getRect(lemonPlot).top),
      );
      expect(
        tester.getCenter(lemonThumbnail).dx,
        closeTo(tester.getCenter(lemonPlot).dx, 1e-9),
      );

      await tester.tap(lemonThumbnail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final preview = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(PixelPicture),
      );
      expect(find.text(lemon.englishTitle), findsOneWidget);
      expect(
        tester.widget<PixelPicture>(preview).pigmentCount(lemonColor),
        lemon.requirements[lemonColor],
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Play buys color balls and Upgrades buys permanent upgrades', (
    tester,
  ) async {
    final progress = Progress()
      ..coins = 100000
      ..earned = 100000;
    await tester.pumpWidget(
      MaterialApp(
        home: FactoryScreen(
          onLanguage: (_) {},
          onAppearance: (_) {},
          openStore: () async => _MemorySaveStore(progress),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final ball = find.byKey(const ValueKey('buy-ball-cherry'));
    final sign = find.byKey(const ValueKey('open-stand-sign-cherry'));
    final lockedSign = find.byKey(const ValueKey('open-stand-sign-lemon'));
    expect(ball, findsOneWidget);
    expect(lockedSign, findsNothing);
    expect(find.byType(FruitStandHeader), findsOneWidget);
    expect(find.text('Value'), findsNothing);
    final before = progress.coins;
    final cost = progress.price(Upgrade.ball);
    final plotBounds = tester.getRect(ball);
    await tester.tapAt(plotBounds.centerLeft - const Offset(2, 0));
    expect(progress.coins, before);
    await tester.tapAt(plotBounds.topLeft + const Offset(2, 2));
    await tester.pump();
    expect(progress.coins, before - cost);
    expect(progress.coloredBalls, hasLength(2));

    final nextCost = progress.price(Upgrade.ball);
    expect(
      find.descendant(of: sign, matching: find.text(formatCoins(nextCost))),
      findsOneWidget,
    );
    await tester.tap(sign);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Pigments per color bounce'), findsOneWidget);
    expect(find.byTooltip('Gold per fruit sold'), findsOneWidget);
    expect(find.byTooltip('Ball speed'), findsNothing);
    expect(find.byTooltip('Gold per bounce'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(WoodPlaque),
      ),
      findsNWidgets(3),
    );
    expect(find.text('Close'), findsNothing);
    expect(find.byKey(const ValueKey('buy-ball-details-cherry')), findsNothing);
    expect(progress.coins, before - cost);
    await tester.tap(find.byKey(const ValueKey('close-stand-details')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(ball);
    await tester.pump();
    expect(progress.coins, before - cost - nextCost);
    expect(progress.coloredBalls, hasLength(3));

    await tester.tap(find.text('Upgrades'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(UpgradePage), findsOneWidget);
    expect(find.text('White balls'), findsOneWidget);
    expect(find.text('Customer queue'), findsOneWidget);
    expect(find.text('Value'), findsNothing);
    await tester.tap(find.text('Customer queue'));
    await tester.pump();
    expect(progress.queueCapacity(progress.activeFloor), 5);
    expect(progress.level(Upgrade.value), 2);
    expect(progress.coloredBalls, hasLength(3));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('The oldest customer appears first in the visible queue', (
    tester,
  ) async {
    final progress = Progress();
    final cherry = progress.currentStand;
    _finishCurrentCanvas(progress);
    final lemon = progress.currentStand;
    progress.saveCustomerQueue(progress.activeFloor, [
      (artId: lemon.art.id, quantity: 2),
      (artId: cherry.art.id, quantity: 2),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: FactoryScreen(
          onLanguage: (_) {},
          onAppearance: (_) {},
          openStore: () async => _MemorySaveStore(progress),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    Finder customer(FruitStand stand) => find.byWidgetPredicate(
      (widget) => widget is CustomerArrival && widget.order.stand == stand,
    );
    expect(
      tester.getTopLeft(customer(lemon)).dy,
      lessThan(tester.getTopLeft(customer(cherry)).dy),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Production continues while browsing the collection', (
    tester,
  ) async {
    final progress = Progress();
    await tester.pumpWidget(
      MaterialApp(
        home: FactoryScreen(
          onLanguage: (_) {},
          onAppearance: (_) {},
          openStore: () async => _MemorySaveStore(progress),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final game = tester
        .widget<GameWidget<FactoryGame>>(find.byType(GameWidget<FactoryGame>))
        .game!;

    await tester.tap(find.text('Collection'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(CollectionPage), findsOneWidget);
    final coinsBefore = progress.coins;
    for (var frame = 0; frame < 120; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(progress.coins, greaterThan(coinsBefore));
    expect(progress.coloredBalls, hasLength(1));
    expect(game.paused, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Collection hides locked titles and opens completed artwork', (
    tester,
  ) async {
    final progress = Progress();
    _finishCurrentCanvas(progress);
    await tester.pumpWidget(
      MaterialApp(
        theme: bounceTheme(Brightness.light),
        home: Scaffold(body: CollectionPage(progress)),
      ),
    );
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('1/6'), findsOneWidget);
    expect(find.text('Lemon'), findsNothing);
    final tiles = tester.widgetList<PixelPicture>(find.byType(PixelPicture));
    expect(
      tiles.singleWhere((tile) => tile.art.id == 'lemon').silhouette,
      isNotNull,
    );
    expect(
      tiles.singleWhere((tile) => tile.art.id == 'cherry').silhouette,
      isNull,
    );
    await tester.tap(find.text('Cherry'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  test('Removed animal redirects to the next fruit and keeps purchases', () {
    final saved = {
      ...Progress().toJson(),
      'completedArt': 1,
      'cherryPosition': 0,
      'whiteBalls': 2,
      'pigments': {'mint': 17, 'orange': 1},
      'coloredBalls': [
        {'pigment': 'mint', 'remaining': 0, 'cooldown': 20},
      ],
    };
    final restored = Progress.fromJson(saved, version: 8);
    final lemon = restored.currentArt!;
    expect(lemon.id, 'lemon');
    expect(restored.isArtworkComplete(cherryArt), isTrue);
    expect(
      restored.availableColors.map(restored.pigmentCount),
      everyElement(0),
    );
    expect(restored.whiteBalls, 2);
    expect(restored.coloredBalls, hasLength(1));
    expect(
      restored.availableColors,
      contains(restored.coloredBalls.single.pigment),
    );
    final yellow = lemon.requirements.keys.first;
    restored.creditBounce(yellow);
    final loadedAgain = Progress.fromJson(restored.toJson(), version: 19);
    expect(loadedAgain.currentArt, same(lemon));
    expect(loadedAgain.paintedCells(lemon), 1);
  });

  test('Replaced fruit scales saved pigment counts to the new design', () {
    final saved = {
      ...Progress().toJson(),
      'completedArtworkIds': ['cherry'],
      'currentArtworkId': 'lemon',
      'pigments': {'yellow': 159, 'ochre': 69, 'cream': 100},
      'coloredBalls': [
        {'pigment': 'ochre', 'remaining': 5, 'cooldown': 0},
      ],
    };
    final restored = Progress.fromJson(saved, version: 11);
    expect(restored.paintedCells(restored.currentArt!), 522);
    expect(restored.coloredBalls.single.pigment.name, 'yellow');
  });

  test('Custom balance updates launch speed and survives reload', () async {
    final directory = await Directory.systemTemp.createTemp('bounce-balance-');
    addTearDown(() => directory.delete(recursive: true));
    final store = SaveStore(directory);
    final progress = Progress();
    final game = FactoryGame(progress, onEconomyChanged: () {});
    game.applyBalance(GameBalance.fromJson({'speed': 0.9, 'whitePrice': 300}));
    expect(game.balls.first.velocity.magnitude, closeTo(0.9, 1e-9));
    await store.save(progress);
    final restored = await store.load();
    expect(restored.speed, .9);
    expect(restored.price(Upgrade.whiteBall), 3000);
    expect(restored.coloredBalls, hasLength(1));
  });

  test('Initial save format migrates without requiring later upgrades', () {
    final progress = Progress.fromJson({
      'coins': 3,
      'earned': 9,
      'levels': {'ball': 3, 'speed': 0, 'value': 0},
    }, version: 1);
    expect(progress.coins, 30);
    expect(progress.coloredBalls, hasLength(4));
  });

  test('The first arena has four walls and keeps its colored ball', () {
    final progress = Progress();
    final game = FactoryGame(progress, onEconomyChanged: () {});
    expect(game.walls, hasLength(4));
    expect(progress.availableColors, hasLength(3));
    for (var frame = 0; frame < 310; frame++) {
      game.update(0.05);
    }
    expect(game.balls, hasLength(1));
    expect(game.balls.first.colored, isNotNull);
    final pigment = progress.pigmentCount(Pigment.mint);
    final coins = progress.coins;
    for (var frame = 0; frame < 100; frame++) {
      game.update(0.05);
    }
    expect(progress.coins, greaterThan(coins));
    expect(progress.pigmentCount(Pigment.mint), pigment);
  });

  test(
    'Every fruit uses one ball color and completes its whole canvas in order',
    () {
      final progress = Progress()..coins = 100000;
      for (final art in campaignArtwork) {
        final stand = progress.currentStand;
        expect(stand.art, art);
        expect(progress.buy(Upgrade.ball), isTrue);
        expect(
          stand.coloredBalls.map((ball) => ball.pigment),
          everyElement(art.mainPigment),
        );
        expect(
          progress.creditBounce(null, weight: art.canvasCells - 1),
          isFalse,
        );
        expect(progress.paintedCells(art), art.canvasCells - 1);
        for (final pigment in art.requirements.keys) {
          expect(
            progress.pigmentCount(pigment),
            art.pigmentInPrefix(pigment, art.canvasCells - 1),
          );
        }
        expect(progress.creditBounce(art.mainPigment), isTrue);
        expect(stand.stock, 1);
      }
    },
  );

  test('A single pigment can finish the lemon with 21 balls', () {
    final progress = Progress();
    final cherry = progress.currentStand;
    while (!progress.isArtworkComplete(cherry.art)) {
      progress.creditBounce(cherry.palette.first, stand: cherry);
    }
    final lemon = progress.currentStand;
    final pigment = lemon.palette.first;
    while (lemon.ballCount < 21) {
      lemon.coloredBalls.add(ColoredBall(pigment));
    }
    for (var bounce = 0; bounce < 233; bounce++) {
      expect(progress.creditBounce(pigment, stand: lemon), isFalse);
    }
    expect(progress.creditBounce(pigment, stand: lemon), isTrue);
    expect(lemon.stock, 1);
  });

  test('The final bounce opens a new stand and keeps the previous fleet', () {
    final progress = Progress();
    final art = progress.currentArt!;
    progress.creditBounce(null, weight: art.canvasCells - 1);
    final game = FactoryGame(progress, onEconomyChanged: () {});
    expect(game.buy(Upgrade.ball), isTrue);
    expect(game.buy(Upgrade.ball), isTrue);
    for (var frame = 0; frame < 160 && progress.completedArt == 0; frame++) {
      game.update(.05);
    }
    expect(progress.completedArt, 1);
    expect(progress.fruitStands, hasLength(2));
    expect(progress.fruitStands.first.coloredBalls, hasLength(3));
    expect(progress.coloredBalls, hasLength(1));
    expect(game.balls, hasLength(1));
    expect(
      progress.availableColors.map(progress.pigmentCount),
      everyElement(0),
    );
  });

  test(
    'All six fruit sprites keep exact dimensions, colors and catalog order',
    () {
      final expected = [
        ('cherry', 24, [121, 116, 30]),
        ('lemon', 36, [256, 97, 51]),
        ('green-apple', 48, [977, 340, 65]),
        ('banana', 60, [740, 519, 499]),
        ('mango', 72, [2247, 642, 530]),
        ('pineapple', 84, [1739, 1209, 707]),
      ];
      final progress = Progress();
      expect(progress.artworks, hasLength(expected.length));
      for (final (id, size, pigments) in expected) {
        final art = progress.currentArt!;
        expect(art.id, id);
        expect(art.width, size);
        expect(art.rows, hasLength(id == 'lemon' ? 26 : size));
        expect(art.requirements.values, orderedEquals(pigments));
        expect(progress.sides, 3);
        _finishCurrentCanvas(progress);
      }
      expect(progress.completedArt, 6);
      expect(progress.currentArt, isNull);
    },
  );

  test('Previous classic save opens fruit and keeps its balance', () {
    final previous = Progress()
      ..coins = 135
      ..earned = 190;
    final restored = Progress.fromJson({
      ...previous.toJson(),
      'completedArt': 2,
      'pigments': {'mint': 1},
    }, version: 4);
    expect(restored.classicCompletedArt, 2);
    expect(restored.currentArt, same(cherryArt));
    expect(restored.artworks.last.id, 'carrot');
    expect(restored.coins, 135);
    expect(
      restored.availableColors.map(restored.pigmentCount),
      everyElement(0),
    );
  });

  test(
    'Each stand stores its own production, fleet, balance and upgrades',
    () async {
      final progress = Progress()
        ..coins = 20000
        ..earned = 20000;
      final cherry = progress.currentStand;
      expect(progress.price(Upgrade.ball, stand: cherry), 40);
      expect(progress.buy(Upgrade.ball, stand: cherry), isTrue);
      expect(progress.price(Upgrade.ball, stand: cherry), 50);
      expect(progress.buy(Upgrade.speed, stand: cherry), isFalse);
      expect(progress.buy(Upgrade.value, stand: cherry), isFalse);
      _finishCurrentCanvas(progress);
      final lemon = progress.currentStand;
      expect(lemon.art.id, 'lemon');
      expect(progress.speedAt(cherry), closeTo(.205, 1e-9));
      expect(progress.speedAt(lemon), .2);
      expect(progress.rewardAt(cherry), 10);
      expect(progress.rewardAt(lemon), 11);
      expect(progress.price(Upgrade.ball, stand: lemon), 70);
      progress.creditBounce(cherry.palette.first, stand: cherry);
      expect(cherry.stock, 1);
      expect(lemon.stock, 0);
      expect(progress.pigmentCount(lemon.palette.first), 0);
      final restored = Progress.fromJson(progress.toJson(), version: 16);
      expect(restored.fruitStands.first.stock, 1);
      expect(restored.fruitStands.first.coloredBalls, hasLength(2));
      expect(restored.fruitStands.first.speedLevel, 1);
      expect(restored.currentStand.speedLevel, 0);
      expect(restored.currentStand.coloredBalls, hasLength(1));
    },
  );

  test('A completed image unlocks one permanent white ball', () {
    final progress = Progress()..coins = 100000;
    expect(progress.price(Upgrade.whiteBall), 2000);
    expect(progress.canBuy(Upgrade.whiteBall), isFalse);
    _finishCurrentCanvas(progress);
    expect(progress.canBuy(Upgrade.whiteBall), isTrue);
    final stand = progress.currentStand;
    final game = FactoryGame(progress, onEconomyChanged: () {});
    expect(game.buy(Upgrade.whiteBall), isTrue);
    expect(progress.rewardAt(stand), 11);
    expect(progress.speedAt(stand), closeTo(.2, 1e-9));
    expect(
      game.balls.map((ball) => ball.velocity.magnitude),
      everyElement(closeTo(.2, 1e-9)),
    );
    expect(progress.whiteBalls, 2);
    expect(
      progress.fruitStands.map((stand) => stand.whiteBalls),
      everyElement(0),
    );
    expect(progress.price(Upgrade.whiteBall), 20000);
    expect(progress.canBuy(Upgrade.whiteBall), isFalse);
  });

  test(
    'Upgrades and active balls can exceed the old caps after reloading',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'bounceball-levels-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = SaveStore(directory);
      final progress = Progress()
        ..coins = 100000000
        ..earned = 100000000;
      for (var purchase = 0; purchase < 30; purchase++) {
        expect(progress.buy(Upgrade.ball), isTrue);
      }
      await store.save(progress);
      final restored = await SaveStore(directory).load();
      expect(restored.coloredBalls, hasLength(31));
      expect(restored.level(Upgrade.speed), 30);
      expect(restored.level(Upgrade.value), 30);
      expect(restored.speed, closeTo(.2 + .005 * 30, 1e-9));
      expect(restored.reward, 18);
      final before = restored.price(Upgrade.ball);
      expect(restored.buy(Upgrade.ball), isTrue);
      expect(restored.price(Upgrade.ball), greaterThan(before));
    },
  );

  test(
    'Save and reset preserve language and use the updated upgrade rules',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'bounceball-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = SaveStore(directory);
      final progress = Progress()
        ..coins = 1000
        ..earned = 1000
        ..language = 'es'
        ..appearance = Appearance.light;
      expect(progress.buy(Upgrade.ball), isTrue);
      await store.save(progress);
      final restored = await SaveStore(directory).load();
      expect(restored.reward, 10);
      expect(restored.appearance, Appearance.light);
      expect(restored.speed, closeTo(.205, 1e-9));
      expect(restored.coloredBalls, hasLength(2));

      await store.save(Progress()..language = restored.language);
      await store.save(Progress()..language = restored.language);
      final reset = await SaveStore(directory).load();
      expect(reset.language, 'es');
      expect(reset.coins, 0);
      expect(reset.completedArt, 0);
      expect(reset.coloredBalls, hasLength(1));
    },
  );

  test(
    'A complete temporary save restores floor upgrades and settings',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'bounceball-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = SaveStore(directory);
      final progress =
          Progress(balance: GameBalance.fromJson({'colorPriceGrowth': 1.3}))
            ..coins = 100000
            ..earned = 100000;
      final floor = progress.activeFloor;
      expect(progress.upgradeQueue(floor), isTrue);
      await store.save(progress);
      final slot = File('${directory.path}/bounceball-1.json');
      await slot.rename('${slot.path}.tmp');
      await File('${directory.path}/bounceball-0.json').writeAsString('{');

      final restored = await SaveStore(directory).load();
      expect(restored.coins, progress.coins);
      expect(restored.queueCapacity(floor), 5);
      expect(restored.balance[BalanceField.colorPriceGrowth], 1.3);
    },
  );
}

class _MemorySaveStore extends SaveStore {
  _MemorySaveStore(this.progress) : super(Directory.systemTemp);
  final Progress progress;

  @override
  Future<Progress> load() async => progress;

  @override
  Future<void> save(Progress progress) async {}
}
