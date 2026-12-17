import 'package:flutter/material.dart';

import '../../../core/services/auth_service.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import 'google_login_button.dart';

/// Invitación única por sesión a vincular Google después del primer arte.
///
/// Vincular conserva el mismo jugador: el nombre, la partida y las
/// contribuciones de Comunidad siguen en la misma cuenta.
class LinkProgressDialog extends StatefulWidget {
  const LinkProgressDialog({required this.spanish, super.key});

  final bool spanish;

  static Future<void> show(BuildContext context, {required bool spanish}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LinkProgressDialog(spanish: spanish),
    );
  }

  @override
  State<LinkProgressDialog> createState() => _LinkProgressDialogState();
}

class _LinkProgressDialogState extends State<LinkProgressDialog> {
  bool _linking = false;
  String? _error;

  String _text(String en, String es) => widget.spanish ? es : en;

  Future<void> _link() async {
    setState(() {
      _linking = true;
      _error = null;
    });
    try {
      final launched = await AuthService.continueWithGoogle();
      if (!mounted) return;
      if (launched) {
        // Google se abrió en el navegador; el progreso se sincroniza al volver.
        Navigator.pop(context);
        return;
      }
      setState(() {
        _linking = false;
        _error = _text(
          'Google could not be opened. Check the Supabase provider setup.',
          'No se pudo abrir Google. Revisa la configuración del proveedor en Supabase.',
        );
      });
    } catch (error, stackTrace) {
      debugPrint('[LINK PROMPT][GOOGLE] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _linking = false;
        _error = _text(
          'Google could not be linked. Check your connection and try again.',
          'No se pudo vincular Google. Revisa tu conexión e inténtalo de nuevo.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BounceAlertDialog(
      title: Text(_text('Save your progress', 'Guarda tu progreso')),
      maxWidth: 430,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _text(
              'Link a Google account to keep your game, your name and your Community contributions. You can sign in with the same account on another device.',
              'Vincula una cuenta de Google para conservar tu partida, tu nombre y tus contribuciones de Comunidad. Podrás entrar con la misma cuenta desde otro dispositivo.',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _text(
              'Without a link, your progress stays only on this device.',
              'Sin vincular, tu progreso se queda solo en este dispositivo.',
            ),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        GoogleLoginButton(busy: _linking, onPressed: _linking ? null : _link),
      ],
    );
  }
}
