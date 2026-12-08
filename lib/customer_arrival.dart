import 'package:flutter/material.dart';

import 'artwork_panel.dart';
import 'customer_market.dart';
import 'progress.dart';

class CustomerArrival extends StatelessWidget {
  const CustomerArrival({
    required this.order,
    required this.spanish,
    super.key,
  });

  final CustomerOrder order;
  final bool spanish;

  @override
  Widget build(BuildContext context) {
    final art = order.stand.art;
    final phase = order.phase;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final arrival = phase == CustomerPhase.entering;
    final leaving = phase == CustomerPhase.leaving;
    final label = '×${order.quantity}';
    final sale = '+${formatCompactMoney(order.payout ~/ 10)}';
    final saleSemantics = spanish ? '$sale monedas' : '$sale coins';
    final orderType = switch (order.kind) {
      MarketOrderKind.retail => '',
      MarketOrderKind.truck => spanish ? 'Camión, ' : 'Truck, ',
      MarketOrderKind.ship => spanish ? 'Barco, ' : 'Ship, ',
    };
    final bubbleColor = switch (order.kind) {
      MarketOrderKind.retail => colors.surfaceContainerHigh,
      MarketOrderKind.truck => colors.tertiaryContainer,
      MarketOrderKind.ship => colors.secondaryContainer,
    };

    return IgnorePointer(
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
          label:
              '$orderType${art.name(spanish)}, $label${leaving ? ', $saleSemantics' : ''}',
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: leaving
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(sale, style: theme.textTheme.labelMedium),
                        )
                      : Stack(
                          clipBehavior: Clip.none,
                          fit: StackFit.expand,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(3),
                              child: PixelPicture(
                                art,
                                (pigment) => art.requirements[pigment]!,
                              ),
                            ),
                            Positioned(
                              top: -3,
                              right: -7,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: order.wholesale
                                      ? colors.tertiary
                                      : colors.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    '${order.quantity}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: order.wholesale
                                          ? colors.onTertiary
                                          : colors.onPrimary,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
