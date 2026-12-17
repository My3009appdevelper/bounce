import 'dart:math' as math;

import 'package:bounce_ball/shared/widgets/progress/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/artwork/artwork_panel.dart' show PurchaseAppearance;
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../core/formatting/coin_amount.dart';
import '../../market/presentation/customer_arrival.dart';
import '../catalog/floor_catalog.dart';
import '../domain/progress.dart';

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

    final active = {
      MarketOrderKind.retail: true,
      MarketOrderKind.truck: trucksReady,
      MarketOrderKind.ship: shipsReady,
      for (final k in MarketOrderKind.values.skip(3))
        k: progress.marketUnlocked(floor, k),
    };
    double currentArrivalProgress(MarketOrderKind kind) =>
        active[kind]! ? arrivalProgress(kind) : 0;

    final upgrades = <MarketOrderKind, Widget>{
      MarketOrderKind.retail: FloorUpgradeTile(
        arrivalKind: MarketOrderKind.retail,
        arrivalClock: arrivalClock,
        arrivalProgress: () => currentArrivalProgress(MarketOrderKind.retail),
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
        arrivalClock: arrivalClock,
        arrivalProgress: () => currentArrivalProgress(MarketOrderKind.truck),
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
        arrivalClock: arrivalClock,
        arrivalProgress: () => currentArrivalProgress(MarketOrderKind.ship),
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
          arrivalClock: arrivalClock,
          arrivalProgress: () => currentArrivalProgress(kind),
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
    // Los vehículos con candado dicen qué cosecha o qué misión falta.
    for (final kind in MarketOrderKind.values.skip(1)) {
      final harvest = progress.harvestLocking(kind);
      final mission = progress.missionLocking(floor, kind);
      final tile = upgrades[kind];
      if ((harvest == null && mission == null) || tile is! FloorUpgradeTile) {
        continue;
      }
      upgrades[kind] = FloorUpgradeTile(
        arrivalKind: kind,
        title: tile.title,
        detail: harvest != null
            ? (spanish
                  ? 'Se abre en el Florecer $harvest'
                  : 'Opens at Bloom $harvest')
            : (spanish
                  ? 'Completa la misión $mission'
                  : 'Complete mission $mission'),
        price: tile.price,
        onTap: null,
        lockLabel: harvest != null
            ? '${spanish ? 'F' : 'B'}$harvest'
            : 'M$mission',
      );
    }

    final candidates = upgrades.entries
        .where(
          (e) =>
              (onlyKind == null || e.key == onlyKind) &&
              (!lockedOnly || !active[e.key]!),
        )
        .toList();
    final visible = lockedOnly ? candidates.take(5).toList() : candidates;
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 4.0;
        final columns = lockedOnly
            ? visible.length
            : onlyKind == null
            ? 3
            : 1;
        final availableWidth =
            (bounds.maxWidth - gap * (columns - 1)) / columns;

        final cardSize = math.max(
          0.0,
          math.min(
            76.0,
            onlyKind == null
                ? availableWidth
                : math.min(availableWidth, bounds.maxHeight),
          ),
        );

        final tiles = Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in visible)
              SizedBox.square(dimension: cardSize, child: entry.value),
          ],
        );
        return onlyKind == null ? tiles : Center(child: tiles);
      },
    );
  }
}

class FloorUpgradeTile extends StatelessWidget {
  static const double _progressSideInset = 3;
  static const double _progressBottomInset = 2;

  const FloorUpgradeTile({
    this.icon,
    this.arrivalKind,
    this.arrivalClock,
    this.arrivalProgress,
    required this.title,
    required this.detail,
    required this.price,
    required this.onTap,
    this.interval,
    this.lockLabel,
    super.key,
  }) : assert((icon == null) != (arrivalKind == null));

  final IconData? icon;
  final MarketOrderKind? arrivalKind;
  final Listenable? arrivalClock;
  final double Function()? arrivalProgress;
  final String title;
  final String detail;
  final BigInt? price;
  final VoidCallback? onTap;
  final String? interval;

  /// Lo que falta para poder comprarlo: `C3` (cosecha) o `M2` (misión).
  final String? lockLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = price;
    final currentInterval = interval;
    final visibleInterval = currentInterval?.replaceFirst(RegExp(r'\s*s$'), '');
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
                final scale = (plateWidth / 74).clamp(0.0, 1.0).toDouble();
                final squareSize = WoodPlaqueSize.medium.squareSide * scale;
                final priceWidth = WoodPlaqueSize.small.rectangleWidth * scale;
                final priceHeight =
                    WoodPlaqueSize.small.rectangleHeight * scale;
                final priceOverlap = plateWidth * .07;
                final stackHeight = squareSize + priceHeight - priceOverlap;
                return Center(
                  child: SizedBox(
                    width: plateWidth,
                    height: stackHeight,
                    child: Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: (plateWidth - squareSize) / 2,
                          child: WoodPlaque(
                            size: WoodPlaqueSize.medium,
                            variant: WoodPlaqueConfig.vehicleUpgradeImage,
                            dimensions: Size.square(squareSize),
                            contentInsets: EdgeInsets.all(4 * scale),
                            fitChild: false,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  height: 29 * scale,
                                  child: Center(
                                    child: switch (arrivalKind) {
                                      final kind? => Image.asset(
                                        marketOrderSprite(kind),
                                        width: 38 * scale,
                                        height: 29 * scale,
                                        fit: BoxFit.contain,
                                        filterQuality: FilterQuality.none,
                                        excludeFromSemantics: true,
                                      ),
                                      null => Icon(
                                        icon!,
                                        color: Colors.white,
                                        size: 18 * scale,
                                      ),
                                    },
                                  ),
                                ),
                                if (lockLabel case final lock?)
                                  Positioned(
                                    left: _progressSideInset * scale,
                                    right: _progressSideInset * scale,
                                    bottom: _progressBottomInset * scale,
                                    height: 12 * scale,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        children: [
                                          const GameIcon(GameIcon.lock, size: 12),
                                          Text(
                                            ' $lock',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (currentInterval != null ||
                                    (arrivalClock != null &&
                                        arrivalProgress != null))
                                  Positioned(
                                    left: _progressSideInset * scale,
                                    right: _progressSideInset * scale,
                                    bottom: _progressBottomInset * scale,
                                    height: 9 * scale,
                                    child: Row(
                                      children: [
                                        if (visibleInterval != null)
                                          SizedBox(
                                            width: 15 * scale,
                                            child: Align(
                                              alignment: Alignment.centerRight,
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  visibleInterval,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (visibleInterval != null &&
                                            arrivalClock != null &&
                                            arrivalProgress != null)
                                          SizedBox(width: 2 * scale),
                                        if (arrivalClock != null &&
                                            arrivalProgress != null)
                                          Expanded(
                                            child: ListenableBuilder(
                                              listenable: arrivalClock!,
                                              builder: (context, _) {
                                                final colors = Theme.of(
                                                  context,
                                                ).colorScheme;
                                                return Center(
                                                  child: FactoryProgressBar(
                                                    value: arrivalProgress!(),
                                                    height: 5 * scale,
                                                    color: colors.primary,
                                                    backgroundColor: colors
                                                        .onSurface
                                                        .withValues(alpha: .16),
                                                    showPercentage: false,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: squareSize - priceOverlap,
                          left: (plateWidth - priceWidth) / 2,
                          child: WoodPlaque(
                            size: WoodPlaqueSize.small,
                            variant: WoodPlaqueConfig.vehicleUpgradePrice,
                            dimensions: Size(priceWidth, priceHeight),
                            child: cost == null
                                ? Text(
                                    'MAX',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10 * scale,
                                    ),
                                  )
                                : CoinAmount(
                                    formatCoins(cost),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    iconSize: 13 * scale,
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
