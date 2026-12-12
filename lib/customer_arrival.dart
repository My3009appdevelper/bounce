import 'package:bounce_ball/factory_progress_bar.dart';
import 'package:flutter/material.dart';

import 'artwork_panel.dart';
import 'coin_amount.dart';
import 'customer_market.dart';
import 'progress.dart';
import 'fruit_sale_particles.dart';
import 'market_patience.dart';
import 'fruit_palette.dart';

String marketOrderSprite(MarketOrderKind kind, {int customer = 1}) =>
    switch (kind) {
      MarketOrderKind.retail => 'assets/images/vehicles/cliente$customer.webp',
      MarketOrderKind.truck => 'assets/images/vehicles/auto1.webp',
      MarketOrderKind.ship => 'assets/images/vehicles/camion1.webp',
      MarketOrderKind.train => 'assets/images/vehicles/tren1.webp',
      MarketOrderKind.plane => 'assets/images/vehicles/avion1.webp',
      MarketOrderKind.cruise => 'assets/images/vehicles/crucero1.webp',
      MarketOrderKind.rocket => 'assets/images/vehicles/cohete1.webp',
      MarketOrderKind.spaceship => 'assets/images/vehicles/nave1.webp',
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

    final palette = FactoryPalette.fruit(
      selling && soldArt != null ? soldArt : art,
    );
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
          child: _OrderSprite(
            kind: order.kind,
            customer: order.customerSprite,
            child: showingParticles && soldArt != null
                ? Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: PixelPicture(
                            soldArt,
                            (pigment) => soldArt.requirements[pigment]!,
                          ),
                        ),
                      ),

                      FruitSaleParticles(
                        key: ValueKey((soldArt.id, order.payout)),
                        art: soldArt,
                        quantity: order.lastSoldQuantity,
                        payout: sale,
                        duration: const Duration(milliseconds: 800),
                      ),
                    ],
                  )
                : selling && soldArt != null
                ? PixelPicture(
                    soldArt,
                    (pigment) => soldArt.requirements[pigment]!,
                  )
                : leaving
                ? const SizedBox.expand()
                : PixelPicture(art, (pigment) => art.requirements[pigment]!),
          ),
        ),
      ),
    );
    final labeled = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          bottom: 18,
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
                    const Positioned(
                      top: 5,
                      right: 5,
                      child: IgnorePointer(
                        child: Icon(
                          Icons.auto_awesome,
                          color: Color(0xffffcf54),
                          size: 12,
                        ),
                      ),
                    ),
                  ],
                )
              : sprite,
        ),
        if (!leaving)
          Positioned(
            left: 2,
            right: 2,
            bottom: 3,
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
            left: 5,
            right: 5,
            bottom: 0,
            height: 2,
            child: FactoryProgressBar(
              value: patience,
              height: 2,
              color: patienceColor,
              backgroundColor: palette.background,
              showPercentage: false,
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
                      Icon(Icons.play_arrow, size: 10, color: Colors.black),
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
  const _OrderSprite({
    required this.kind,
    required this.customer,
    required this.child,
  });
  final MarketOrderKind kind;
  final int customer;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final (ratio, panel) = switch (kind) {
      MarketOrderKind.retail => (
        1.0,
        const Rect.fromLTRB(0.26, 0.44, 0.74, 0.69),
      ),
      MarketOrderKind.truck => (
        1.0,
        const Rect.fromLTRB(0.4, 0.51, 0.59, 0.65),
      ),
      MarketOrderKind.ship => (1.0, const Rect.fromLTRB(0.5, 0.34, 0.79, 0.58)),
      MarketOrderKind.train => (
        1.0,
        const Rect.fromLTRB(0.61, 0.39, 0.82, 0.58),
      ),
      MarketOrderKind.plane => (
        1.0,
        const Rect.fromLTRB(0.45, 0.39, 0.66, 0.57),
      ),
      MarketOrderKind.cruise => (
        1.0,
        const Rect.fromLTRB(0.36, 0.43, 0.68, 0.57),
      ),
      MarketOrderKind.rocket => (
        1.5,
        const Rect.fromLTRB(0.4, 0.4, 0.63, 0.58),
      ),
      MarketOrderKind.spaceship => (
        1.5,
        const Rect.fromLTRB(0.51, 0.36, 0.74, 0.6),
      ),
    };
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: LayoutBuilder(
          builder: (context, b) => Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Image.asset(
                marketOrderSprite(kind, customer: customer),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
              ),
              Positioned.fromRect(
                rect: Rect.fromLTRB(
                  panel.left * b.maxWidth,
                  panel.top * b.maxHeight,
                  panel.right * b.maxWidth,
                  panel.bottom * b.maxHeight,
                ),
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
