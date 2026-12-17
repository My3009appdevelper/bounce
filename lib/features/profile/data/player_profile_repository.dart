import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_service.dart';

class PlayerProfileRepository {
  PlayerProfileRepository({SupabaseClient? client})
    : _client = client ?? SupabaseService.client;

  static const maxUsernameLength = 24;

  final SupabaseClient _client;

  Future<String?> loadUsername() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final row = await _client
        .from('profiles')
        .select('username')
        .eq('id', userId)
        .maybeSingle();
    return row?['username'] as String?;
  }

  /// Personaje con el que me ven al visitar a un amigo.
  Future<int> loadCharacter() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 1;

    final row = await _client
        .from('profiles')
        .select('visitor_character')
        .eq('id', userId)
        .maybeSingle();
    return (row?['visitor_character'] as num?)?.toInt() ?? 1;
  }

  Future<void> updateCharacter(int character) =>
      _client.rpc('set_my_character', params: {'p_character': character});

  Future<String> updateUsername(String value) async {
    final username = value.trim();
    if (username.isEmpty ||
        username.length > maxUsernameLength ||
        RegExp(r'[\u0000-\u001F\u007F]').hasMatch(username)) {
      throw const FormatException('Invalid player name');
    }

    final result = await _client.rpc(
      'update_my_profile',
      params: {'p_username': username},
    );
    if (result is! String || result != username) {
      throw const FormatException('The profile name was not confirmed');
    }
    return username;
  }
}
