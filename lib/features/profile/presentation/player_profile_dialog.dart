import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/auth_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/wood_plaque_text_form_field.dart';
import '../data/player_profile_repository.dart';
import '../data/player_save_sync_coordinator.dart';

class PlayerProfileDialog extends StatefulWidget {
  const PlayerProfileDialog({
    super.key,
    this.signedOut = false,
    this.onAuthenticated,
    this.cloudSaveStatus,
    this.onSyncCloudSave,
    this.cloudSaveEnabled = true,
  });

  final bool signedOut;
  final VoidCallback? onAuthenticated;
  final ValueListenable<PlayerSaveCloudStatus>? cloudSaveStatus;
  final VoidCallback? onSyncCloudSave;
  final bool cloudSaveEnabled;

  @override
  State<PlayerProfileDialog> createState() => _PlayerProfileDialogState();
}

class _PlayerProfileDialogState extends State<PlayerProfileDialog>
    with WidgetsBindingObserver {
  final _nameController = TextEditingController();
  late PlayerProfileRepository _profiles;
  StreamSubscription<AuthState>? _authSubscription;

  bool _loading = true;
  bool _saving = false;
  bool _linking = false;
  bool _signingIn = false;
  bool _sessionRestored = false;
  bool _oauthWaiting = false;
  bool _googleLinked = false;
  String? _savedUsername;
  String? _status;
  String? _error;
  String? _userId;
  String? _email;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  bool get _signedOut => widget.signedOut && !_sessionRestored;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_signedOut) {
      _loading = false;
      unawaited(_listenForSignIn());
    } else {
      unawaited(_loadProfile());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    _nameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_oauthWaiting) return;
    _oauthWaiting = false;
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!mounted || _googleLinked) return;
      setState(() {
        _linking = false;
        _signingIn = false;
        _status = _text(
          'Google sign-in was not completed.',
          'No se completó el acceso con Google.',
        );
      });
    });
  }

  Future<void> _loadProfile() async {
    try {
      await AuthService.ensureSession();
      final auth = SupabaseService.client.auth;
      _profiles = PlayerProfileRepository();
      _authSubscription ??= auth.onAuthStateChange.listen(_onAuthStateChanged);
      final user = auth.currentUser;
      final username = await _profiles.loadUsername();
      if (!mounted) return;

      final saved = username ?? 'Player';
      final googleLinked = _hasGoogleIdentity(user);
      final suggested = googleLinked ? _googleDisplayName(user) : null;
      setState(() {
        _savedUsername = saved;
        _nameController.text = saved == 'Player' && suggested != null
            ? suggested
            : saved;
        _userId = user?.id;
        _email = user?.email;
        _googleLinked = googleLinked;
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][LOAD] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _text(
          'The profile could not be loaded. Check your connection.',
          'No se pudo cargar el perfil. Revisa tu conexión.',
        );
      });
    }
  }

  Future<void> _listenForSignIn() async {
    try {
      await SupabaseService.initialize();
      final auth = SupabaseService.client.auth;
      _profiles = PlayerProfileRepository();
      _authSubscription ??= auth.onAuthStateChange.listen(_onAuthStateChanged);
      if (auth.currentUser != null) {
        _applyAuthenticatedUser(auth.currentUser);
      }
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][AUTH_LISTENER] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _onAuthStateChanged(AuthState _) =>
      _applyAuthenticatedUser(SupabaseService.client.auth.currentUser);

  void _applyAuthenticatedUser(User? user) {
    final linked = _hasGoogleIdentity(user);
    final restoredSession = _signedOut && user != null;
    final switchedPlayer = !_loading && user != null && user.id != _userId;
    if (!mounted) return;

    setState(() {
      if (restoredSession) _sessionRestored = true;
      _googleLinked = linked;
      if (linked) _oauthWaiting = false;
      _linking = linked ? false : _linking;
      _signingIn = linked ? false : _signingIn;
      _userId = user?.id;
      _email = user?.email;
      if (linked) {
        final suggested = _googleDisplayName(user);
        if (suggested != null && _savedUsername == 'Player') {
          _nameController.text = suggested;
          _status = _text(
            'Google name loaded. Save it to show it in the community ranking.',
            'Se cargó el nombre de Google. Guárdalo para mostrarlo en la clasificación.',
          );
        } else {
          _status = _text(
            'Google account linked to this player.',
            'Cuenta de Google vinculada a este jugador.',
          );
        }
      }
    });
    if (restoredSession) widget.onAuthenticated?.call();
    if (switchedPlayer) unawaited(_reloadProfileForCurrentPlayer());
  }

  Future<void> _reloadProfileForCurrentPlayer() async {
    try {
      final username = await _profiles.loadUsername();
      final user = SupabaseService.client.auth.currentUser;
      if (!mounted || user == null || user.id != _userId) return;
      final saved = username ?? 'Player';
      final suggested = _googleDisplayName(user);
      setState(() {
        _savedUsername = saved;
        _nameController.text = saved == 'Player' && suggested != null
            ? suggested
            : saved;
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][RELOAD] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _linkGoogle() async {
    setState(() {
      _linking = true;
      _error = null;
      _status = null;
    });

    try {
      final launched = await AuthService.linkGoogleIdentity();
      if (!mounted) return;
      setState(() {
        _oauthWaiting = launched;
        _linking = launched;
        _status = launched
            ? _text(
                'Continue with Google, then return to Bounce Factory.',
                'Continúa con Google y después vuelve a Bounce Factory.',
              )
            : _text(
                'Google could not be opened. Check the Supabase provider setup.',
                'No se pudo abrir Google. Revisa la configuración del proveedor en Supabase.',
              );
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][GOOGLE_LINK] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      final message = error.toString().toLowerCase();
      final alreadyUsed =
          message.contains('already linked') ||
          message.contains('identity is already');
      final notConfigured =
          message.contains('provider') || message.contains('identity linking');
      setState(() {
        _linking = false;
        _oauthWaiting = false;
        _error = alreadyUsed
            ? _text(
                'This Google account belongs to another player. The accounts were not merged.',
                'Esta cuenta de Google pertenece a otro jugador. No se combinaron las cuentas.',
              )
            : notConfigured
            ? _text(
                'Google sign-in is not ready. Check the Supabase provider setup.',
                'Google todavía no está listo. Revisa la configuración del proveedor en Supabase.',
              )
            : _text(
                'Google could not be linked. Check your connection and try again.',
                'No se pudo vincular Google. Revisa tu conexión e inténtalo de nuevo.',
              );
      });
    }
  }

  Future<void> _saveUsername() async {
    final value = _nameController.text.trim();
    if (value.isEmpty ||
        value.length > PlayerProfileRepository.maxUsernameLength) {
      setState(() {
        _error = _text(
          'Enter a name with up to 24 characters.',
          'Escribe un nombre de hasta 24 caracteres.',
        );
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _status = null;
    });
    try {
      final username = await _profiles.updateUsername(value);
      if (!mounted) return;
      setState(() {
        _savedUsername = username;
        _nameController.text = username;
        _saving = false;
        _status = _text(
          'Name saved. It will appear in the community ranking.',
          'Nombre guardado. Aparecerá en la clasificación de la comunidad.',
        );
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][SAVE] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _text(
          'The name could not be saved. Check your connection and try again.',
          'No se pudo guardar el nombre. Revisa tu conexión e inténtalo de nuevo.',
        );
      });
    }
  }

  Future<void> _signInWithExistingGoogleAccount() async {
    final confirmed = _signedOut
        ? true
        : await showDialog<bool>(
            context: context,
            builder: (context) => BounceAlertDialog(
              title: Text(
                _text('Use a Google account', 'Usar una cuenta de Google'),
              ),
              content: Text(
                _text(
                  'This switches to another player account. Accounts are never merged. If this Google account already has a saved game, you will choose between keeping this device\'s progress or using the cloud save. If you choose the cloud save, this device\'s guest progress is replaced. If the Google account has no saved game, this device\'s progress is saved to it.',
                  'Esto cambia a otra cuenta de jugador. Las cuentas nunca se combinan. Si esta cuenta de Google ya tiene una partida guardada, podrás elegir entre conservar el progreso de este dispositivo o usar la partida de la nube. Si eliges la nube, el progreso de invitado de este dispositivo se reemplaza. Si la cuenta de Google no tiene partida, el progreso de este dispositivo se guardará en ella.',
                ),
              ),
              actions: [
                WoodPlaqueDialogButton(
                  label: _text('Cancel', 'Cancelar'),
                  onPressed: () => Navigator.pop(context, false),
                ),
                WoodPlaqueDialogButton(
                  label: _text('Continue', 'Continuar'),
                  onPressed: () => Navigator.pop(context, true),
                ),
              ],
            ),
          );
    if (confirmed != true || !mounted) return;

    setState(() {
      _signingIn = true;
      _error = null;
      _status = null;
    });
    try {
      final launched = await AuthService.signInWithGoogle();
      if (!mounted) return;
      setState(() {
        _oauthWaiting = launched;
        _signingIn = launched;
        _status = launched
            ? _text(
                'Continue with Google, then return to Bounce Factory.',
                'Continúa con Google y después vuelve a Bounce Factory.',
              )
            : _text(
                'Google could not be opened. Check the Supabase provider setup.',
                'No se pudo abrir Google. Revisa la configuración del proveedor en Supabase.',
              );
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][GOOGLE_SIGN_IN] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _oauthWaiting = false;
        _error = _text(
          'Google sign-in could not start. Check the provider setup and try again.',
          'No se pudo iniciar con Google. Revisa la configuración del proveedor e inténtalo de nuevo.',
        );
      });
    }
  }

  Future<void> _continueAsGuest() async {
    setState(() {
      _signingIn = true;
      _error = null;
    });
    try {
      await AuthService.ensureSession();
      if (!mounted) return;
      setState(() {
        _sessionRestored = true;
        _signingIn = false;
        _status = _text(
          'Guest session restored.',
          'Se restauró la sesión de invitado.',
        );
      });
      widget.onAuthenticated?.call();
      unawaited(_loadProfile());
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][GUEST_SIGN_IN] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _error = _text(
          'The guest session could not be restored.',
          'No se pudo restaurar la sesión de invitado.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_signedOut) {
      return BounceAlertDialog(
        title: Text(_text('Profile', 'Perfil')),
        content: Text(
          _text(
            'You are signed out. Sign in with Google or continue as a guest.',
            'La sesión está cerrada. Ingresa con Google o continúa como invitado.',
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            label: _signingIn
                ? _text('Opening Google…', 'Abriendo Google…')
                : _text('Sign in with Google', 'Ingresar con Google'),
            icon: Icons.login_rounded,
            onPressed: _signingIn ? null : _signInWithExistingGoogleAccount,
          ),
          WoodPlaqueDialogButton(
            label: _text('Continue as guest', 'Continuar como invitado'),
            onPressed: _signingIn ? null : _continueAsGuest,
          ),
        ],
      );
    }

    final hasChanges =
        _savedUsername != null && _nameController.text.trim() != _savedUsername;
    return BounceAlertDialog(
      title: Text(_text('Profile', 'Perfil')),
      maxWidth: 430,
      scrollable: true,
      content: _content(context),
      actions: [
        if (!_loading && !_googleLinked)
          WoodPlaqueDialogButton(
            label: _linking
                ? _text('Opening Google…', 'Abriendo Google…')
                : _text('Link Google', 'Vincular Google'),
            icon: Icons.account_circle_outlined,
            onPressed: _linking || _signingIn || _saving ? null : _linkGoogle,
          ),
        if (!_loading && !_googleLinked)
          WoodPlaqueDialogButton(
            label: _signingIn
                ? _text('Opening Google…', 'Abriendo Google…')
                : _text('Sign in with Google', 'Ingresar con Google'),
            icon: Icons.login_rounded,
            onPressed: _linking || _signingIn || _saving
                ? null
                : _signInWithExistingGoogleAccount,
          ),
        if (!_loading && !_signedOut)
          WoodPlaqueDialogButton(
            label: _saving
                ? _text('Saving…', 'Guardando…')
                : _text('Save name', 'Guardar nombre'),
            icon: Icons.save_outlined,
            onPressed: _saving || _linking || _signingIn || !hasChanges
                ? null
                : _saveUsername,
          ),
        if (!_loading &&
            _googleLinked &&
            widget.cloudSaveEnabled &&
            widget.cloudSaveStatus != null)
          ValueListenableBuilder<PlayerSaveCloudStatus>(
            valueListenable: widget.cloudSaveStatus!,
            builder: (context, status, _) => WoodPlaqueDialogButton(
              label: status == PlayerSaveCloudStatus.syncing
                  ? _text('Syncing…', 'Sincronizando…')
                  : _text('Sync now', 'Sincronizar ahora'),
              icon: Icons.cloud_sync_outlined,
              onPressed: status == PlayerSaveCloudStatus.syncing
                  ? null
                  : widget.onSyncCloudSave,
            ),
          ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    if (_loading) {
      return Text(_text('Loading profile…', 'Cargando perfil…'));
    }
    if (_error != null && _userId == null) return Text(_error!);

    final user = SupabaseService.client.auth.currentUser;
    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _googleLinked
              ? _text('Google account linked', 'Cuenta de Google vinculada')
              : _text('Guest player', 'Jugador invitado'),
          textAlign: TextAlign.center,
          style: labelStyle,
        ),
        if (_email case final email?) ...[
          const SizedBox(height: 2),
          Text(email, textAlign: TextAlign.center),
        ],
        if (_googleLinked && !widget.cloudSaveEnabled) ...[
          const SizedBox(height: 8),
          Text(
            _text(
              'Cloud save is disabled for the laboratory profile.',
              'El guardado en la nube está desactivado para el perfil de laboratorio.',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: FactoryPalette.plaqueMuted),
          ),
        ],
        if (_googleLinked &&
            widget.cloudSaveEnabled &&
            widget.cloudSaveStatus != null) ...[
          const SizedBox(height: 8),
          ValueListenableBuilder<PlayerSaveCloudStatus>(
            valueListenable: widget.cloudSaveStatus!,
            builder: (context, status, _) => Text(
              _cloudSaveStatusText(status),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: FactoryPalette.plaqueMuted,
              ),
            ),
          ),
        ],
        if (_userId case final userId?) ...[
          const SizedBox(height: 6),
          SelectableText(
            '${_text('Player ID', 'ID del jugador')}: $userId',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: FactoryPalette.plaqueMuted),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          _text(
            'Name shown in the community ranking',
            'Nombre en la clasificación de la comunidad',
          ),
          textAlign: TextAlign.center,
          style: labelStyle,
        ),
        const SizedBox(height: 4),
        WoodPlaqueTextFormField(
          fieldKey: const ValueKey('player-profile-username'),
          controller: _nameController,
          plaqueType: WoodPlaqueTextFormFieldType.longRectangle,
          maxLines: 1,
          enabled: !_saving && !_linking && !_signingIn,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            LengthLimitingTextInputFormatter(
              PlayerProfileRepository.maxUsernameLength,
            ),
            FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
          ],
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: FactoryPalette.plaqueText,
            fontWeight: FontWeight.w800,
          ),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: _text('Your name', 'Tu nombre'),
            helperText: _text(
              'Up to 24 characters. Other players can see it.',
              'Hasta 24 caracteres. Los demás jugadores podrán verlo.',
            ),
            helperMaxLines: 2,
            helperStyle: const TextStyle(color: FactoryPalette.plaqueMuted),
          ),
          onEditingComplete: _nameController.text.trim() != _savedUsername
              ? _saveUsername
              : null,
        ),
        if (_status != null) ...[
          const SizedBox(height: 6),
          Text(
            _status!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: FactoryPalette.plaqueText),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xffffd9d3)),
          ),
        ],
        if (user == null)
          Text(_text('No active player session.', 'No hay una sesión activa.')),
      ],
    );
  }

  bool _hasGoogleIdentity(User? user) =>
      user?.identities?.any((identity) => identity.provider == 'google') ??
      false;

  /// Sugerencia de apodo: solo el primer nombre de Google, nunca el nombre
  /// completo. El jugador decide si lo guarda y puede editarlo.
  String? _googleDisplayName(User? user) {
    if (user == null) return null;
    final identities = user.identities ?? const <UserIdentity>[];
    for (final identity in identities) {
      if (identity.provider != 'google') continue;
      final data = identity.identityData ?? const <String, dynamic>{};
      for (final key in const ['given_name', 'full_name', 'name']) {
        final value = data[key];
        if (value is! String) continue;
        final firstName = value.trim().split(RegExp(r'\s+')).first;
        if (firstName.isEmpty) continue;
        return firstName.length > PlayerProfileRepository.maxUsernameLength
            ? firstName.substring(0, PlayerProfileRepository.maxUsernameLength)
            : firstName;
      }
    }
    return null;
  }

  String _cloudSaveStatusText(PlayerSaveCloudStatus status) => switch (status) {
    PlayerSaveCloudStatus.idle => _text(
      'Cloud save is waiting to sync.',
      'La partida está pendiente de sincronizar.',
    ),
    PlayerSaveCloudStatus.syncing => _text(
      'Saving progress to the cloud…',
      'Guardando el progreso en la nube…',
    ),
    PlayerSaveCloudStatus.synced => _text(
      'Progress is saved in the cloud.',
      'El progreso está guardado en la nube.',
    ),
    PlayerSaveCloudStatus.offline => _text(
      'No connection. Progress remains saved on this device.',
      'Sin conexión. El progreso sigue guardado en este dispositivo.',
    ),
    PlayerSaveCloudStatus.conflict => _text(
      'This device and the cloud have different progress.',
      'Este dispositivo y la nube tienen progresos distintos.',
    ),
    PlayerSaveCloudStatus.error => _text(
      'Cloud save failed. Your local progress is safe.',
      'Falló el guardado en la nube. Tu progreso local está a salvo.',
    ),
  };

  String _text(String english, String spanish) => _spanish ? spanish : english;
}
