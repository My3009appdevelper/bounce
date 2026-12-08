import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'coin_amount.dart';
import 'artwork_panel.dart';
import 'floor_build_panel.dart';
import 'floor_catalog.dart';
import 'progress.dart';

class UpgradePage extends StatelessWidget {
  const UpgradePage(
    this.progress, {
    required this.floor,
    required this.onBuyWhite,
    required this.onExpandQueue,
    required this.onSpeedUpCustomers,
    required this.onSpeedUpTrucks,
    required this.onSpeedUpShips,
    super.key,
  });

  final Progress progress;
  final FloorDefinition floor;
  final VoidCallback? onBuyWhite;
  final VoidCallback? onExpandQueue;
  final VoidCallback? onSpeedUpCustomers;
  final VoidCallback? onSpeedUpTrucks;
  final VoidCallback? onSpeedUpShips;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final type = Theme.of(context).textTheme;
    final capacity = progress.queueCapacity(floor);
    final arrival = progress.customerArrivalSeconds(floor);
    final nextArrival = progress.customerArrivalSeconds(floor, next: true);
    final trucksReady = progress.wholesaleUnlockedOn(floor);
    final truckArrival = progress.truckArrivalSeconds(floor);
    final nextTruckArrival = progress.truckArrivalSeconds(floor, next: true);
    final nextCapacity = capacity + progress.queueSeatsPerUpgrade;
    String time(double seconds) =>
        '${seconds.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} s';
    final whiteReady = progress.whiteBallUnlockedFor(floor);
    final whiteCount = formatWholeNumber(progress.floorWhiteBalls(floor));
    final stand = progress.fruitStands.firstWhere(
      (stand) => progress.catalog.floorOf(stand.art) == floor,
    );
    final upgrades = <Widget>[
      _FloorUpgrade(
        icon: Icons.circle_outlined,
        title: spanish ? 'Bolas blancas' : 'White balls',
        detail: whiteReady
            ? (spanish
                  ? '$whiteCount para completar el fondo'
                  : '$whiteCount working on the background')
            : (spanish
                  ? 'Completa un dibujo del piso'
                  : 'Complete a drawing on this floor'),
        price: progress.price(Upgrade.whiteBall, stand: stand),
        onTap: progress.canBuy(Upgrade.whiteBall, stand: stand)
            ? onBuyWhite
            : null,
      ),
      _FloorUpgrade(
        icon: Icons.groups_outlined,
        title: spanish ? 'Fila de clientes' : 'Customer queue',
        detail: spanish
            ? '$capacity → $nextCapacity lugares'
            : '$capacity → $nextCapacity places',
        price: progress.queueUpgradePrice(floor),
        onTap: progress.canUpgradeQueue(floor) ? onExpandQueue : null,
      ),
      _FloorUpgrade(
        icon: Icons.timer_outlined,
        title: spanish ? 'Llegada de clientes' : 'Customer arrivals',
        detail: arrival == nextArrival
            ? time(arrival)
            : '${time(arrival)} → ${time(nextArrival)}',
        price: arrival == nextArrival
            ? null
            : progress.arrivalUpgradePrice(floor),
        onTap: progress.canUpgradeArrival(floor) ? onSpeedUpCustomers : null,
      ),
      _FloorUpgrade(
        icon: Icons.local_shipping_outlined,
        title: spanish ? 'Llegada de camiones' : 'Truck arrivals',
        detail: !trucksReady
            ? (spanish
                  ? 'Almacena ${progress.wholesaleUnlockStock} de una fruta'
                  : 'Store ${progress.wholesaleUnlockStock} of one fruit')
            : truckArrival == nextTruckArrival
            ? time(truckArrival)
            : '${time(truckArrival)} → ${time(nextTruckArrival)}',
        price: trucksReady && truckArrival != nextTruckArrival
            ? progress.truckArrivalUpgradePrice(floor)
            : null,
        onTap: progress.canUpgradeTruckArrival(floor) ? onSpeedUpTrucks : null,
      ),
      _FloorUpgrade(
        icon: Icons.directions_boat_outlined,
        title: spanish ? 'Llegada de barcos' : 'Ship arrivals',
        detail: progress.shipUnlockedOn(floor)
            ? '${time(progress.shipArrivalSeconds(floor))} → ${time(progress.shipArrivalSeconds(floor, next: true))}'
            : (spanish
                  ? 'Almacena ${progress.shipUnlockStock} de una fruta'
                  : 'Store ${progress.shipUnlockStock} of one fruit'),
        price:
            progress.shipUnlockedOn(floor) &&
                progress.shipArrivalSeconds(floor) !=
                    progress.shipArrivalSeconds(floor, next: true)
            ? progress.shipArrivalUpgradePrice(floor)
            : null,
        onTap: progress.canUpgradeShipArrival(floor) ? onSpeedUpShips : null,
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final cardSize = math.min(
              (bounds.maxWidth - 12) / 3,
              math.max(55.0, (bounds.maxHeight / 2 - 50) / 2),
            );
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    key: const PageStorageKey('upgrades'),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              floor.name(spanish),
                              style: type.titleMedium,
                            ),
                          ),
                          CoinAmount(
                            formatCoins(progress.coins),
                            style: type.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final upgrade in upgrades)
                            SizedBox.square(
                              dimension: cardSize,
                              child: upgrade,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (floor.backgroundCells > 0 && floor.backgroundAsset != null)
                  Expanded(
                    child: FloorBuildPanel(
                      backgroundAsset: floor.backgroundAsset!,
                      fraction:
                          progress.paintedBackgroundCells(floor) /
                          floor.backgroundCells,
                      spanish: spanish,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FloorUpgrade extends StatelessWidget {
  const _FloorUpgrade({
    required this.icon,
    required this.title,
    required this.detail,
    required this.price,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final int? price;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: '$title · $detail',
      child: GestureDetector(
        onTap: onTap,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          label: '$title, $detail',
          child: WoodPlaque(
            square: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 23),
                const SizedBox(height: 3),
                Text(
                  title,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                  ),
                ),
                if (price != null)
                  CoinAmount(
                    formatCoins(price!),
                    muted: onTap == null,
                    style: const TextStyle(color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
