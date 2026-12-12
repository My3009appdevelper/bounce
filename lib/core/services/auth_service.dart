import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

class AuthService {
  static Future<void>? _pending;

  static Future<void> ensureSession() async {
    debugPrint('[AUTH] Session requested');

    await (_pending ??= _signIn());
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
