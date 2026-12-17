import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/device_identity.dart';

/// Quién juega la cuenta ahora. La cuenta de Google puede estar vinculada en
/// varios celulares, pero solo uno es el activo: el último que abrió el juego.
class ActiveDeviceService {
  ActiveDeviceService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  /// Declara este celular como el que juega la cuenta. Devuelve true si antes
  /// había otro celular activo (este le quitó el lugar).
  Future<bool> claim() async {
    final tookOver = await _supabase.rpc<dynamic>(
      'claim_active_device',
      params: {'p_device_id': await DeviceIdentity.id()},
    );
    return tookOver == true;
  }

  /// true mientras este celular siga siendo el que juega la cuenta.
  Future<bool> isActive() async {
    final active = await _supabase.rpc<dynamic>(
      'check_active_device',
      params: {'p_device_id': await DeviceIdentity.id()},
    );
    return active == true;
  }
}
