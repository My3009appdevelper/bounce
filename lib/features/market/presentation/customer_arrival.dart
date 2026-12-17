import 'package:bounce_ball/shared/widgets/progress/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../core/formatting/coin_amount.dart';
import '../domain/customer_market.dart';
import '../../factory/domain/progress.dart';
import 'fruit_sale_particles.dart';
import '../domain/market_patience.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';

String marketOrderSprite(MarketOrderKind kind, {int customer = 1}) =>
    switch (kind) {
      MarketOrderKind.retail => 'assets/images/edificio/clientes/cliente$customer.webp',
      MarketOrderKind.truck => 'assets/images/edificio/vehiculos/auto1.webp',
      MarketOrderKind.ship => 'assets/images/edificio/vehiculos/camion1.webp',
      MarketOrderKind.train => 'assets/images/edificio/vehiculos/tren1.webp',
      MarketOrderKind.plane => 'assets/images/edificio/vehiculos/avion1.webp',
      MarketOrderKind.cruise => 'assets/images/edificio/vehiculos/crucero1.webp',
      MarketOrderKind.rocket => 'assets/images/edificio/vehiculos/cohete1.webp',
      MarketOrderKind.spaceship => 'assets/images/edificio/vehiculos/nave1.webp',
    };
String marketName(MarketOrderKind kind, bool spanish) => switch (kind) {
  MarketOrderKind.retail => spanish ? 'Cliente' : 'Customer',
  MarketOrderKind.truck => spanish ? 'Auto' : 'Car',
  MarketOrderKind.ship => spanish ? 'Camión' : 'Truck',
  MarketOrderKind.train => spanish ? 'Tren' : 'Train',
  MarketOrderKind.plane => spanish ? 'Avión' : 'Plane',
  MarketOrderKind.cruise => spanish ? 'Crucero' : 'Cruise ship',
  MarketOrderKind.rocket => spanish ? 'Cohete' : 'Rocket',
  MarketOrderKind.spaceship => spanish ? 'Nave espacial' : 'Spaceship',
};

class CustomerArrival extends StatelessWidget {
  const CustomerArrival({
    required this.order,
    required this.spanish,
    this.onExpress,
    super.key,
  });

  final CustomerOrder order;
  final bool spanish;
  final VoidCallback? onExpress;

  @override
  Widget build(BuildContext context) {
    final art = order.stand.art;
    final phase = order.phase;
    final theme = Theme.of(context);
    final arrival = phase == CustomerPhase.entering;
    final leaving = phase == CustomerPhase.leaving;
    final selling = phase == CustomerPhase.selling;
    final showingParticles =
        selling && order.saleElapsed < MarketPatience.particlesSeconds;

    final soldArt = order.lastSoldStand?.art;
    final patience = order.patienceProgress;
    final displayedArt = selling && soldArt != null ? soldArt : art;

    final palette = FactoryPalette.fruit(displayedArt);
    final patienceColor = palette.foreground;

    final label = '×${formatCompactQuantity(order.quantity)}';
    final sale = '+${formatCoins(order.lastPayout)}';
    final saleSemantics = spanish ? '$sale monedas' : '$sale coins';
    final orderType = '${marketName(order.kind, spanish)}, ';

    final sprite = IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(phase),
        tween: Tween(begin: arrival ? 0 : 1, end: leaving ? 0 : 1),
        duration: Duration(milliseconds: (phase.seconds * 1000).round()),
        curve: Curves.easeInOut,
        builder: (context, position, child) => FractionalTranslation(
          translation: leaving
              ? Offset((1 - position) * .6, 0)
              : Offset(0, (position - 1) * .6),
          child: Opacity(opacity: .25 + position * .75, child: child),
        ),
        child: Semantics(
          label: selling
              ? '$orderType$saleSemantics'
              : leaving
              ? (spanish ? '${orderType}Retirándose' : '${orderType}Leaving')
              : '$orderType${art.name(spanish)}, $label',
          excludeSemantics: true,
          child: _OrderSprite(kind: order.kind, customer: order.customerSprite),
        ),
      ),
    );
    final labeled = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: order.express && !leaving
              ? Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            colors: [Color(0x66ffd34d), Color(0x00ffd34d)],
                          ),
                        ),
                      ),
                    ),
                    Transform.scale(scale: 1.15, child: sprite),
                  ],
                )
              : sprite,
        ),
        if (!leaving)
          Positioned(
            left: 2,
            right: 2,
            bottom: 4,
            height: 17,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: palette.badge,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: selling
                      ? CoinAmount(
                          sale,
                          iconSize: 12,
                          color: palette.foreground,
                          style: _panelText(theme, 12, palette.foreground),
                        )
                      : Text(
                          label,
                          style: _panelText(theme, 12, palette.foreground),
                        ),
                ),
              ),
            ),
          ),
        if (phase == CustomerPhase.waiting)
          Positioned(
            left: 4,
            right: 4,
            bottom: 1,
            height: 2,
            child: FactoryProgressBar(
              value: patience,
              height: 2,
              color: patienceColor,
              backgroundColor: palette.background,
              showPercentage: false,
            ),
          ),
        if (!leaving)
          Positioned(
            top: 0,
            right: 0,
            child: SizedBox.square(
              dimension: WoodPlaqueSize.small.squareSide,
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: WoodPlaque(
                    size: WoodPlaqueSize.small,
                    variant: WoodPlaqueConfig.customerOrderFruit,
                    contentInsets: EdgeInsets.fromLTRB(
                      WoodPlaqueSize.small.squareSide * .23,
                      WoodPlaqueSize.small.squareSide * .26,
                      WoodPlaqueSize.small.squareSide * .23,
                      WoodPlaqueSize.small.squareSide * .20,
                    ),
                    fitChild: false,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        PixelPicture(
                          displayedArt,
                          (pigment) => displayedArt.requirements[pigment]!,
                        ),
                        if (showingParticles && soldArt != null)
                          FruitSaleParticles(
                            key: ValueKey((soldArt.id, order.payout)),
                            art: soldArt,
                            quantity: order.lastSoldQuantity,
                            payout: sale,
                            duration: Duration(
                              milliseconds:
                                  (MarketPatience.particlesSeconds * 1000)
                                      .round(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    if (!order.express || leaving) return labeled;

    final showExpressButton = order.canExpress && onExpress != null;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: showExpressButton ? onExpress : null,
            child: labeled,
          ),
        ),
        if (showExpressButton)
          Positioned(
            top: 0,
            left: 0,
            child: Semantics(
              button: true,
              label: spanish
                  ? 'Pedido exprés, doble oro'
                  : 'Express order, double gold',
              child: GestureDetector(
                onTap: onExpress,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    color: const Color(0xffffcf54),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xff79501d)),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GameIcon(GameIcon.play, size: 11),
                      Text(
                        '×2',
                        style: TextStyle(
                          fontSize: 10,
                          height: 1,
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  TextStyle? _panelText(ThemeData theme, double fontSize, Color color) =>
      theme.textTheme.labelSmall?.copyWith(
        color: color,
        fontSize: fontSize,
        height: 1,
        fontWeight: FontWeight.w800,
      );
}

class _OrderSprite extends StatelessWidget {
  const _OrderSprite({required this.kind, required this.customer});
  final MarketOrderKind kind;
  final int customer;
  @override
  Widget build(BuildContext context) => Image.asset(
    marketOrderSprite(kind, customer: customer),
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );
}
