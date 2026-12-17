import 'package:flutter/material.dart';

import '../../artwork/fruit_palette.dart';
import '../../../features/factory/domain/progress.dart';
import '../wood_plaque.dart';
import '../wood_plaque_text.dart';

class SpecialBallBadge extends StatelessWidget {
  const SpecialBallBadge({
    super.key,
    required this.count,
    this.size = 44,
    this.total = false,
  });

  final int? count;
  final bool total;
  final double size;

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';

    return Tooltip(
      message: es
          ? '${total ? 'Bolas especiales totales' : 'Mis bolas especiales'}: ${count ?? '—'}'
          : '${total ? 'Total special balls' : 'My special balls'}: ${count ?? '—'}',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // Marco circular de madera.
            Image.asset(
              'assets/images/bolas/aro-bola-especial.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),

            // Bola fija para mantener el indicador simple y consistente.
            Center(
              child: Icon(
                Icons.circle,
                size: size * .48,
                color: FactoryPalette.plaqueText,
              ),
            ),

            // Cantidad real de bolas especiales.
            Positioned(
              bottom: -2,
              left: 0,
              right: 0,
              child: Center(
                child: WoodPlaqueText(
                  type: WoodPlaqueTextType.smallChip,
                  text: count == null ? '—' : formatCompactQuantity(count!),
                  size: WoodPlaqueSize.small,
                  dimensions: Size(size * .84, size * .38),
                  contentInsets: EdgeInsets.symmetric(
                    horizontal: size * .07,
                    vertical: size * .02,
                  ),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: FactoryPalette.plaqueText,
                    fontSize: (size * .22).clamp(9.0, 11.0).toDouble(),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
