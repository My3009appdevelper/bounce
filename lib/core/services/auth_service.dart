import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'supabase_service.dart';

class AuthService {
  // Google muestra siempre el selector de cuentas. Sin esto, el navegador del
  // teléfono reutiliza la cuenta activa y no deja elegir otra.
  static const Map<String, String> _googleAccountChooser = {
    'prompt': 'select_account',
  };
  static Future<void>? _pending;
  static StreamSubscription<AuthState>? _linkWatch;
  static bool _linkAttemptPending = false;
  // La pantalla guarda la clave de salida del invitado antes de entrar a otra
  // cuenta. No cambia las mascotas: eso pasa al elegir Progreso de la nube.
  static Future<void> Function()? beforeEnteringExistingAccount;

  /// Botón único "Ingreso Google". Si la cuenta de Google es nueva, se
  /// vincula al jugador actual. Si ya pertenece a otro jugador, Supabase
  /// devuelve identity_already_exists y se entra con esa cuenta sin preguntar.
  static Future<bool> continueWithGoogle() async {
    await ensureSession();
    _linkWatch ??= SupabaseService.client.auth.onAuthStateChange.listen(
      (state) {
        final user = state.session?.user;
        if (user != null && !user.isAnonymous) _linkAttemptPending = false;
      },
      onError: (Object error) {
        if (!_linkAttemptPending || !isIdentityAlreadyExists(error)) return;
        _linkAttemptPending = false;
        unawaited(_signInAfterFailedLink());
      },
    );
    _linkAttemptPending = true;
    return linkGoogleIdentity();
  }

  static Future<void> _signInAfterFailedLink() async {
    try {
      await signInWithGoogle();
    } on Object catch (error, stackTrace) {
      debugPrint('[AUTH][GOOGLE_SIGN_IN] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Supabase informa identity_already_exists cuando la cuenta de Google ya
  /// pertenece a otro jugador y no se puede vincular.
  static bool isIdentityAlreadyExists(Object error) =>
      error is AuthException && error.statusCode == 'identity_already_exists';

  static Future<void> ensureSession() async {
    debugPrint('[AUTH] Session requested');

    await (_pending ??= _signIn());
  }

  /// Links Google to the existing anonymous player so the Supabase user ID,
  /// local save, and community participation remain attached to this account.
  static Future<bool> linkGoogleIdentity() async {
    await ensureSession();

    final auth = SupabaseService.client.auth;
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Authentication did not return a valid user');
    }

    final alreadyLinked =
        user.identities?.any((identity) => identity.provider == 'google') ??
        false;
    if (alreadyLinked) return false;

    if (!user.isAnonymous) {
      throw StateError(
        'Google can only be linked to the current guest account',
      );
    }

    return auth.linkIdentity(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.authRedirectUrl,
      queryParams: _googleAccountChooser,
    );
  }

  /// Signs into a Google account that already has a player profile.
  /// Unlike [linkGoogleIdentity], this intentionally changes the active
  /// Supabase user and must only be offered after explaining that accounts
  /// are not merged.
  static Future<bool> signInWithGoogle() async {
    await SupabaseService.initialize();
    await beforeEnteringExistingAccount?.call();
    return SupabaseService.client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.authRedirectUrl,
      queryParams: _googleAccountChooser,
    );
  }

  static Future<void> _signIn() async {
    final stopwatch = Stopwatch()..start();

    try {
      await SupabaseService.initialize();

      final auth = SupabaseService.client.auth;

      debugPrint('[AUTH] Checking existing session...');

      if (auth.currentSession == null) {
        debugPrint('[AUTH] No existing session');
        debugPrint('[AUTH] Starting anonymous sign-in...');

        final response = await auth.signInAnonymously();

        debugPrint('[AUTH] Session received: ${response.session != null}');

        debugPrint('[AUTH] User received: ${response.user != null}');
      } else {
        debugPrint('[AUTH] Existing session recovered');
      }

      final user = auth.currentUser;

      if (user == null || auth.currentSession == null) {
        throw StateError('Authentication did not return a valid session');
      }

      debugPrint('[AUTH][OK] User authenticated');
      debugPrint('[AUTH] User ID: ${user.id}');
      debugPrint('[AUTH] Anonymous: ${user.isAnonymous}');
      debugPrint('[AUTH] Elapsed time: ${stopwatch.elapsedMilliseconds} ms');
    } on AuthException catch (error, stackTrace) {
      debugPrint('[AUTH][ERROR] ${error.message}');
      debugPrint('[AUTH] Status code: ${error.statusCode}');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('[AUTH][ERROR] $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } finally {
      stopwatch.stop();
      _pending = null;
    }
  }
}
