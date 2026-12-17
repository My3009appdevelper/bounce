import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';

/// Botón de Google del Perfil, de "Guarda tu progreso" y de Amigos. Los tres
/// usan AuthService.continueWithGoogle: si la cuenta de Google es nueva se
/// vincula al jugador actual y, si ya tiene jugador, se entra con ella.
class GoogleLoginButton extends StatelessWidget {
  const GoogleLoginButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });

  /// Google se está abriendo.
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return WoodPlaqueDialogButton(
      image: GameIcon.google,
      label: busy
          ? (spanish ? 'Abriendo Google…' : 'Opening Google…')
          : (spanish ? 'Ingreso Google' : 'Google sign-in'),
      onPressed: onPressed,
    );
  }
}
