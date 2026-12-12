import 'dart:math' as math;

import 'package:bounce_ball/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import 'artwork_panel.dart' show PurchaseAppearance, WoodPlaque;
import 'coin_amount.dart';
import 'customer_arrival.dart';
import 'floor_catalog.dart';
import 'progress.dart';

class MarketUpgrades extends StatelessWidget {
  const MarketUpgrades(
    this.progress, {
    required this.floor,
    required this.arrivalClock,
    required this.arrivalProgress,
    required this.onSpeedUpCustomers,
    required this.onSpeedUpTrucks,
    required this.onSpeedUpShips,
    required this.onExtra,
    this.onlyKind,
    this.lockedOnly = false,
    super.key,
  });

  final MarketOrderKind? onlyKind;
  final bool lockedOnly;
  final Progress progress;
  final FloorDefinition floor;
  final Listenable arrivalClock;
  final double Function(MarketOrderKind) arrivalProgress;
  final VoidCallback? onSpeedUpCustomers;
  final VoidCallback? onSpeedUpTrucks;
  final VoidCallback? onSpeedUpShips;
  final VoidCallback? Function(MarketOrderKind) onExtra;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final arrival = progress.customerArrivalSeconds(floor);
    final nextArrival = progress.customerArrivalSeconds(floor, next: true);
    final trucksReady = progress.truckArrivalUnlocked(floor);
    final truckArrival = progress.truckArrivalSeconds(floor);
    final nextTruckArrival = progress.truckArrivalSeconds(floor, next: true);
    final shipsReady = progress.shipArrivalUnlocked(floor);
    final shipArrival = progress.shipArrivalSeconds(floor);
    final nextShipArrival = progress.shipArrivalSeconds(floor, next: true);
    String time(double seconds) =>
        '${seconds.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} s';

    final upgrades = <MarketOrderKind, Widget>{
      MarketOrderKind.retail: FloorUpgradeTile(
        arrivalKind: MarketOrderKind.retail,
        interval: time(arrival),
        title: spanish ? 'Llegada de clientes' : 'Customer arrivals',
        detail: arrival == nextArrival
            ? time(arrival)
            : '${time(arrival)} → ${time(nextArrival)}',
        price: arrival == nextArrival
            ? null
            : progress.arrivalUpgradePrice(floor),
        onTap: progress.canUpgradeArrival(floor) ? onSpeedUpCustomers : null,
      ),
      MarketOrderKind.truck: FloorUpgradeTile(
        arrivalKind: MarketOrderKind.truck,
        interval: time(truckArrival),
        title: trucksReady
            ? (spanish ? 'Llegada de autos' : 'Car arrivals')
            : (spanish ? 'Desbloquear autos' : 'Unlock cars'),
        detail: !trucksReady
            ? (spanish
                  ? 'Compra para recibir pedidos de auto'
                  : 'Buy to receive car orders')
            : truckArrival == nextTruckArrival
            ? time(truckArrival)
            : '${time(truckArrival)} → ${time(nextTruckArrival)}',
        price: !trucksReady || truckArrival != nextTruckArrival
            ? progress.truckArrivalUpgradePrice(floor)
            : null,
        onTap: progress.canUpgradeTruckArrival(floor) ? onSpeedUpTrucks : null,
      ),
      MarketOrderKind.ship: FloorUpgradeTile(
        arrivalKind: MarketOrderKind.ship,
        interval: time(shipArrival),
        title: shipsReady
            ? (spanish ? 'Llegada de camiones' : 'Truck arrivals')
            : (spanish ? 'Desbloquear camiones' : 'Unlock trucks'),
        detail: shipsReady
            ? shipArrival == nextShipArrival
                  ? time(shipArrival)
                  : '${time(shipArrival)} → ${time(nextShipArrival)}'
            : (spanish
                  ? 'Compra para recibir pedidos de camión'
                  : 'Buy to receive truck orders'),
        price: !shipsReady || shipArrival != nextShipArrival
            ? progress.shipArrivalUpgradePrice(floor)
            : null,
        onTap: progress.canUpgradeShipArrival(floor) ? onSpeedUpShips : null,
      ),
      for (final kind in MarketOrderKind.values.skip(3))
        kind: FloorUpgradeTile(
          arrivalKind: kind,
          interval: time(progress.extraSeconds(floor, kind)),
          title:
              '${progress.marketUnlocked(floor, kind) ? (spanish ? "Llegada" : "Arrivals") : (spanish ? "Desbloquear" : "Unlock")} ${marketName(kind, spanish)}',
          detail:
              '${time(progress.extraSeconds(floor, kind))} → ${time(progress.extraSeconds(floor, kind, next: true))}',
          price:
              progress.marketUnlocked(floor, kind) &&
                  progress.extraSeconds(floor, kind) ==
                      progress.extraSeconds(floor, kind, next: true)
              ? null
              : progress.extraPrice(floor, kind),
          onTap: progress.canUpgradeExtra(floor, kind) ? onExtra(kind) : null,
        ),
    };
    final active = {
      MarketOrderKind.retail: true,
      MarketOrderKind.truck: trucksReady,
      MarketOrderKind.ship: shipsReady,
      for (final k in MarketOrderKind.values.skip(3))
        k: progress.marketUnlocked(floor, k),
    };
    final visible = upgrades.entries
        .where(
          (e) =>
              (onlyKind == null || e.key == onlyKind) &&
              (!lockedOnly || !active[e.key]!),
        )
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 4.0;
        final columns = onlyKind == null ? 3 : 1;
        final availableWidth =
            (bounds.maxWidth - gap * (columns - 1)) / columns;

        final cardSize = math.max(
          0.0,
          math.min(
            76.0,
            onlyKind == null
                ? availableWidth
                : math.min(availableWidth, bounds.maxHeight - 5),
          ),
        );

        final tiles = Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final MapEntry(key: kind, value: upgrade) in visible)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: cardSize * .6,
                    height: 5,
                    child: ListenableBuilder(
                      listenable: arrivalClock,
                      builder: (context, _) {
                        final colors = Theme.of(context).colorScheme;
                        return Align(
                          alignment: Alignment.topCenter,
                          child: FactoryProgressBar(
                            key: ValueKey('arrival-progress-${kind.name}'),
                            value: active[kind]! ? arrivalProgress(kind) : 0,
                            height: 5,
                            color: colors.primary,
                            backgroundColor: colors.onSurface.withValues(
                              alpha: .16,
                            ),
                            showPercentage: false,
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox.square(dimension: cardSize, child: upgrade),
                ],
              ),
          ],
        );
        return onlyKind == null ? tiles : Center(child: tiles);
      },
    );
  }
}

class FloorUpgradeTile extends StatelessWidget {
  const FloorUpgradeTile({
    this.icon,
    this.arrivalKind,
    required this.title,
    required this.detail,
    required this.price,
    required this.onTap,
    this.interval,
    super.key,
  }) : assert((icon == null) != (arrivalKind == null));

  final IconData? icon;
  final MarketOrderKind? arrivalKind;
  final String title;
  final String detail;
  final int? price;
  final VoidCallback? onTap;
  final String? interval;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = price;
    final currentInterval = interval;
    return Tooltip(
      message: '$title · $detail',
      excludeFromSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          onTap: onTap,
          label:
              '$title${currentInterval == null ? '' : ', $currentInterval'}, $detail${cost == null ? '' : ', ${formatCoins(cost)}'}',
          excludeSemantics: true,
          child: PurchaseAppearance(
            enabled: onTap != null,
            child: LayoutBuilder(
              builder: (context, space) {
                final plateWidth = math.min(space.maxWidth, space.maxHeight);
                return Center(
                  child: SizedBox(
                    width: plateWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: plateWidth * .60,
                          child: WoodPlaque(
                            square: true,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (arrivalKind case final kind?)
                                  Image.asset(
                                    marketOrderSprite(kind),
                                    width: 27,
                                    height: 24,
                                    filterQuality: FilterQuality.low,
                                    excludeFromSemantics: true,
                                  )
                                else
                                  Icon(icon, color: Colors.white, size: 23),
                                if (currentInterval != null)
                                  Text(
                                    currentInterval,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          width: plateWidth * .80,
                          child: Transform.translate(
                            offset: Offset(0, -plateWidth * .07),
                            child: WoodPlaque(
                              child: cost == null
                                  ? const Text(
                                      "MAX",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10,
                                      ),
                                    )
                                  : CoinAmount(
                                      formatCoins(cost),
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                      iconSize: 13,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
