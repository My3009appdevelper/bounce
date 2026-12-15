import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'supabase_service.dart';

class AuthService {
  static Future<void>? _pending;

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
    );
  }

  /// Signs into a Google account that already has a player profile.
  /// Unlike [linkGoogleIdentity], this intentionally changes the active
  /// Supabase user and must only be offered after explaining that accounts
  /// are not merged.
  static Future<bool> signInWithGoogle() async {
    await SupabaseService.initialize();
    return SupabaseService.client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.authRedirectUrl,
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
