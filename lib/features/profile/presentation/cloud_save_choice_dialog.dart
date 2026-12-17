import 'package:flutter/material.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_text.dart';

/// Pide elegir entre el progreso de la nube y el guardado de este dispositivo.
///
/// La elección es obligatoria: no tiene X y no se cierra con Atrás ni tocando
/// fuera. Cada cuadrado muestra las monedas y obras de su partida. Devuelve
/// [keepLocal] o [keepCloud].
class CloudSaveChoiceDialog extends StatelessWidget {
  const CloudSaveChoiceDialog({
    required this.spanish,
    required this.deviceCoins,
    required this.deviceArtworks,
    required this.cloudCoins,
    required this.cloudArtworks,
    super.key,
  });

  static const String keepLocal = 'local';
  static const String keepCloud = 'cloud';

  final bool spanish;
  final String deviceCoins;
  final int deviceArtworks;
  final String cloudCoins;
  final int cloudArtworks;

  String _text(String en, String es) => spanish ? es : en;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: BounceAlertDialog(
      title: Text(_text('Choose your progress', 'Elige tu progreso')),
      showCloseButton: false,
      maxWidth: 430,
      content: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ChoiceSquare(
              icon: Icons.phone_android_outlined,
              label: _text('Local save', 'Guardado local'),
              coins: deviceCoins,
              artworks: deviceArtworks,
              spanish: spanish,
              onPressed: () => Navigator.pop(context, keepLocal),
            ),
            const SizedBox(width: 8),
            _ChoiceSquare(
              icon: Icons.cloud_outlined,
              label: _text('Cloud progress', 'Progreso de la nube'),
              coins: cloudCoins,
              artworks: cloudArtworks,
              spanish: spanish,
              onPressed: () => Navigator.pop(context, keepCloud),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ChoiceSquare extends StatelessWidget {
  const _ChoiceSquare({
    required this.icon,
    required this.label,
    required this.coins,
    required this.artworks,
    required this.spanish,
    required this.onPressed,
  });

  // El marco del plaque deja un margen; el contenido usa insets más chicos.
  static const double dimension = 136;
  static const double insets = 12;

  final IconData icon;
  final String label;
  final String coins;
  final int artworks;
  final bool spanish;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 13);
    const detailStyle = TextStyle(
      color: FactoryPalette.plaqueText,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );
    return WoodPlaqueButton(
      onPressed: onPressed,
      size: WoodPlaqueSize.medium,
      variant: WoodPlaqueConfig.communityActionButton,
      dimensions: const Size.square(dimension),
      contentInsets: const EdgeInsets.all(insets),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: FactoryPalette.plaqueText, size: 22),
          const SizedBox(height: 2),
          WoodPlaqueText.content(
            type: WoodPlaqueTextType.primaryTitle,
            text: label,
            style: labelStyle,
          ),
          const SizedBox(height: 4),
          Text(
            '$coins ${spanish ? 'monedas' : 'coins'}',
            textAlign: TextAlign.center,
            style: detailStyle,
          ),
          Text(
            '$artworks ${spanish ? 'obras' : 'artworks'}',
            textAlign: TextAlign.center,
            style: detailStyle,
          ),
        ],
      ),
    );
  }
}
