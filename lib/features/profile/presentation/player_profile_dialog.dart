import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../community/community_square_action_button.dart';
import '../../../shared/widgets/wood_plaque_text_form_field.dart';
import '../data/player_profile_repository.dart';
import '../data/player_save_sync_coordinator.dart';
import 'character_selector.dart';
import 'google_login_button.dart';

class PlayerProfileDialog extends StatefulWidget {
  const PlayerProfileDialog({
    super.key,
    this.cloudSaveStatus,
    this.onSyncCloudSave,
  });

  final ValueListenable<PlayerSaveCloudStatus>? cloudSaveStatus;
  final VoidCallback? onSyncCloudSave;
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
  bool _oauthWaiting = false;
  bool _lastOAuthWasLink = false;
  // Cada intento de Google tiene su número: un regreso viejo no pisa al nuevo.
  int _oauthAttempt = 0;
  bool _googleLinked = false;
  String? _savedUsername;
  int? _savedCharacter;
  int? _character;
  String? _status;
  String? _error;
  String? _userId;
  String? _email;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  bool get _busy => _linking || _signingIn;
  bool get _nameChanged =>
      _savedUsername != null && _nameController.text.trim() != _savedUsername;
  bool get _characterChanged => _character != _savedCharacter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadProfile());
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
    unawaited(
      _checkGoogleReturn(wasLinking: _lastOAuthWasLink, attempt: _oauthAttempt),
    );
  }

  /// Decide qué pasó al volver de Google: vinculó, ingresó o se canceló.
  Future<void> _checkGoogleReturn({
    required bool wasLinking,
    required int attempt,
  }) async {
    // El callback de Google puede llegar un poco después de volver a la app.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted || attempt != _oauthAttempt) return;

    User? user;
    try {
      user = (await SupabaseService.client.auth.getUser()).user;
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][GOOGLE_RETURN] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    if (!mounted) return;

    setState(() {
      _linking = false;
      _signingIn = false;
    });
    _applyAuthenticatedUser(user ?? SupabaseService.client.auth.currentUser);

    final linked =
        user != null && !user.isAnonymous && _hasGoogleIdentity(user);
    if (linked) return;
    // Si la cuenta ya era de otro jugador, AuthService entra con ella solo.
    if (wasLinking) return;
    setState(() {
      _status = _text(
        'Google sign-in was not completed.',
        'No se completó el acceso con Google.',
      );
    });
  }

  /// La cuenta de Google ya pertenece a otro jugador. El mismo botón entra
  /// con ella, sin preguntar antes. Solo se hace una vez por intento de vincular.
  Future<void> _continueWithExistingGoogleAccount() async {
    if (!mounted || !_lastOAuthWasLink) return;
    _lastOAuthWasLink = false;
    _oauthWaiting = false;
    setState(() => _linking = false);
    await _signInWithExistingGoogleAccount();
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
      await _loadCharacter();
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

  /// Aparte del nombre: si falla, el perfil se abre igual sin el selector.
  Future<void> _loadCharacter() async {
    try {
      final character = await _profiles.loadCharacter();
      if (!mounted) return;
      setState(() {
        _savedCharacter = character;
        _character = character;
      });
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][CHARACTER] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _onAuthStateChanged(AuthState _) =>
      _applyAuthenticatedUser(SupabaseService.client.auth.currentUser);

  void _applyAuthenticatedUser(User? user) {
    final linked = _hasGoogleIdentity(user);
    final switchedPlayer = !_loading && user != null && user.id != _userId;
    if (!mounted) return;

    setState(() {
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
        }
      }
    });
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
      await _loadCharacter();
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

    _lastOAuthWasLink = true;
    _oauthAttempt++;
    try {
      final launched = await AuthService.continueWithGoogle();
      if (!mounted) return;
      setState(() {
        _oauthWaiting = launched;
        _linking = launched;
        _status = launched
            ? _text(
                'Sign in with Google, then return to Bounce Factory.',
                'Ingresa con Google y después vuelve a Bounce Factory.',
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
      if (alreadyUsed) {
        unawaited(_continueWithExistingGoogleAccount());
        return;
      }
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

  /// Guarda lo que cambió: el personaje, el nombre o ambos.
  Future<void> _saveProfile() async {
    if (_characterChanged && !await _saveCharacter()) return;
    if (mounted && _nameChanged) await _saveUsername();
  }

  Future<bool> _saveCharacter() async {
    final character = _character!;
    setState(() {
      _saving = true;
      _error = null;
      _status = null;
    });
    try {
      await _profiles.updateCharacter(character);
      if (!mounted) return false;
      setState(() {
        _savedCharacter = character;
        _saving = false;
        _status = _text(
          'Saved. Your friends will see this character.',
          'Guardado. Tus amigos verán este personaje.',
        );
      });
      return true;
    } catch (error, stackTrace) {
      debugPrint('[PROFILE][SAVE_CHARACTER] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return false;
      setState(() {
        _saving = false;
        _error = _text(
          'The character could not be saved. Check your connection and try again.',
          'No se pudo guardar el personaje. Revisa tu conexión e inténtalo de nuevo.',
        );
      });
      return false;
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
    _lastOAuthWasLink = false;
    _oauthAttempt++;
    if (!mounted) return;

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
                'Sign in with Google, then return to Bounce Factory.',
                'Ingresa con Google y después vuelve a Bounce Factory.',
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

  @override
  Widget build(BuildContext context) {
    return BounceAlertDialog(
      title: Text(_text('Profile', 'Perfil')),
      maxWidth: 430,
      scrollable: true,
      content: _content(context),
      actions: [
        if (!_loading && !_googleLinked)
          GoogleLoginButton(
            busy: _linking || _signingIn,
            onPressed: _busy || _saving ? null : _linkGoogle,
          ),
        if (!_loading)
          CommunitySquareActionButton(
            image: GameIcon.save,
            tooltip: _saving
                ? _text('Saving…', 'Guardando…')
                : _text('Save', 'Guardar'),
            onPressed: (_nameChanged || _characterChanged) && !_saving && !_busy
                ? _saveProfile
                : null,
          ),
        if (!_loading && _googleLinked && widget.cloudSaveStatus != null)
          ValueListenableBuilder<PlayerSaveCloudStatus>(
            valueListenable: widget.cloudSaveStatus!,
            builder: (context, status, _) => CommunitySquareActionButton(
              icon: Icons.cloud_sync_outlined,
              tooltip: status == PlayerSaveCloudStatus.syncing
                  ? _text('Syncing…', 'Sincronizando…')
                  : _text('Sync now', 'Sincronizar ahora'),
              onPressed: status == PlayerSaveCloudStatus.syncing || _busy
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
        // El plaque mide 320 px fijos: se escala para caber en pantallas chicas.
        FittedBox(fit: BoxFit.scaleDown, child: _nameField(context)),
        const SizedBox(height: 10),
        if (_character case final character?) ...[
          Text(
            _text('Your visiting character', 'Tu personaje de visita'),
            textAlign: TextAlign.center,
            style: labelStyle,
          ),
          const SizedBox(height: 4),
          CharacterSelector(
            selected: character,
            spanish: _spanish,
            onSelected: _saving
                ? null
                : (value) => setState(() => _character = value),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          _googleLinked
              ? _text('Google account', 'Cuenta de Google')
              : _text('Guest player', 'Jugador invitado'),
          textAlign: TextAlign.center,
          style: labelStyle,
        ),
        if (_email case final email?) ...[
          const SizedBox(height: 2),
          Text(email, textAlign: TextAlign.center),
        ],
        if (_googleLinked && widget.cloudSaveStatus != null) ...[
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
        if (user == null)
          Text(_text('No active player session.', 'No hay una sesión activa.')),
      ],
    );
  }

  Widget _nameField(BuildContext context) => WoodPlaqueTextFormField(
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
        'Other players will be able to see it.',
        'Los demás jugadores podrán verlo.',
      ),
      helperStyle: const TextStyle(color: FactoryPalette.plaqueMuted),
    ),
    onEditingComplete: _nameController.text.trim() != _savedUsername
        ? _saveUsername
        : null,
  );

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
