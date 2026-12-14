import 'package:flutter/material.dart';

import 'package:bounce_ball/app/bounce_factory_app.dart';

export 'app/bounce_factory_app.dart' show BounceBall;
export 'features/factory/presentation/factory_screen.dart' show FactoryScreen;

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  debugPrint('========== BOUNCE FACTORY ==========');
  debugPrint('[BOOT] Starting application');
  debugPrint('[ENV] URL configured: ${url.isNotEmpty}');
  debugPrint('[ENV] Key configured: ${key.isNotEmpty}');
  debugPrint('[ENV] URL length: ${url.length}');
  debugPrint('[ENV] Key length: ${key.length}');
  debugPrint('[ENV] Valid HTTPS: ${url.startsWith('https://')}');
  debugPrint('[ENV] Publishable key: ${key.startsWith('sb_publishable_')}');
  debugPrint('====================================');

  runApp(const BounceBall());
}
