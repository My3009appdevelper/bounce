import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'device_identity.dart';

class SupabaseService {
  static bool _ready = false;
  static Future<void>? _initializing;

  static bool get isReady => _ready;

  static Future<void> initialize() async {
    debugPrint('[SUPABASE] Initialization requested');

    if (_ready) {
      debugPrint('[SUPABASE] Already initialized');
      return;
    }

    debugPrint(
      '[SUPABASE] Configuration available: '
      '${SupabaseConfig.configured}',
    );

    if (!SupabaseConfig.configured) {
      debugPrint('[SUPABASE][ERROR] Missing environment variables');

      throw StateError(
        'Supabase configuration missing. Check launch.json '
        'and env/development.json.',
      );
    }

    await (_initializing ??= _initialize());
  }

  static Future<void> _initialize() async {
    final stopwatch = Stopwatch()..start();

    try {
      debugPrint('[SUPABASE] Initializing SDK...');

      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
        // El servidor compara este id con el celular activo de la cuenta y
        // rechaza guardados de los demás.
        headers: {'x-device-id': await DeviceIdentity.id()},
      );

      _ready = true;

      debugPrint('[SUPABASE][OK] SDK initialized');
      debugPrint(
        '[SUPABASE] Initialization time: '
        '${stopwatch.elapsedMilliseconds} ms',
      );

      debugPrint(
        '[SUPABASE] Existing session: '
        '${client.auth.currentSession != null}',
      );
    } catch (error, stackTrace) {
      debugPrint('[SUPABASE][ERROR] $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } finally {
      stopwatch.stop();
      _initializing = null;
    }
  }

  static SupabaseClient get client => Supabase.instance.client;
}
