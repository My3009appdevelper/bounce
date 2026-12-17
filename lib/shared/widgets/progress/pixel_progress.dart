import 'package:flutter/material.dart';

import '../../../features/factory/domain/progress.dart' show formatWholeNumber;
import '../../artwork/fruit_palette.dart';
import 'factory_progress_bar.dart';

/// Progreso en píxeles con el mismo aspecto en todos los diálogos: barra
/// (con la etiqueta opcional a su izquierda) y, debajo, "hechos / requeridos px".
///
/// Lo usan el diálogo de las mascotas y el de las construcciones locales para
/// que tengan los mismos colores y tamaños.
class PixelProgress extends StatelessWidget {
  const PixelProgress({
    required this.done,
    required this.required,
    this.label,
    this.labelKey,
    this.barKey,
    this.pixelsKey,
    super.key,
  });

  /// Alto de la barra.
  static const barHeight = 20.0;

  final int done;
  final int required;

  /// Texto a la izquierda de la barra, por ejemplo "Nivel 11:".
  final String? label;
  final Key? labelKey;
  final Key? barKey;
  final Key? pixelsKey;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
      shadows: const [
        Shadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 1)),
      ],
    );
    final visible = done.clamp(0, required);
    final fraction = required > 0 ? visible / required : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (label != null) ...[
              Text(
                label!,
                key: labelKey,
                style: textStyle?.copyWith(fontSize: 14),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FactoryProgressBar(
                key: barKey,
                value: fraction.clamp(0.0, 1.0).toDouble(),
                height: barHeight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${formatWholeNumber(visible)} / ${formatWholeNumber(required)} px',
          key: pixelsKey,
          textAlign: TextAlign.center,
          style: textStyle?.copyWith(fontSize: 12),
        ),
      ],
    );
  }
}
