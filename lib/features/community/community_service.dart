import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../pets/catalog/pet_catalog.dart';

class CommunityRpcUnavailableException implements Exception {
  const CommunityRpcUnavailableException(this.name, this.cause);

  final String name;
  final PostgrestException cause;

  @override
  String toString() => 'Community RPC unavailable: $name';
}

class CommunityService {
  Future<dynamic> _rpc(
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    final stopwatch = Stopwatch()..start();

    debugPrint('[COMMUNITY] Request started: $name');

    try {
      debugPrint('[COMMUNITY] Verifying authentication...');

      await AuthService.ensureSession();

      debugPrint('[RPC] Calling: $name');
      debugPrint('[RPC] Parameter names: ${params.keys.toList()}');

      final response = await SupabaseService.client
          .rpc(name, params: params)
          .timeout(const Duration(seconds: 20));

      debugPrint('[RPC][OK] $name');
      debugPrint('[RPC] Response type: ${response.runtimeType}');

      if (response is List) {
        debugPrint('[RPC] Records received: ${response.length}');
      }

      if (response is Map) {
        debugPrint('[RPC] Response fields: ${response.keys.toList()}');
      }

      return response;
    } on PostgrestException catch (error, stackTrace) {
      debugPrint('[RPC][ERROR] $name');
      debugPrint('[RPC] Code: ${error.code}');
      debugPrint('[RPC] Message: ${error.message}');
      debugPrint('[RPC] Details: ${error.details}');
      debugPrint('[RPC] Hint: ${error.hint}');
      debugPrintStack(stackTrace: stackTrace);

      rethrow;
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][ERROR] $name');
      debugPrint('[COMMUNITY] $error');
      debugPrintStack(stackTrace: stackTrace);

      rethrow;
    } finally {
      stopwatch.stop();

      debugPrint(
        '[COMMUNITY] $name finished in '
        '${stopwatch.elapsedMilliseconds} ms',
      );
    }
  }

  Future<dynamic> _rpcOrUnavailable(
    String name, [
    Map<String, dynamic> params = const {},
  ]) async {
    try {
      return await _rpc(name, params);
    } on PostgrestException catch (error) {
      if (_isMissingRpc(error)) {
        throw CommunityRpcUnavailableException(name, error);
      }
      rethrow;
    }
  }

  static bool _isMissingRpc(PostgrestException error) {
    final code = error.code?.toUpperCase();
    final message = error.message.toLowerCase();
    return code == 'PGRST202' ||
        message.contains('could not find the function') ||
        message.contains('function') && message.contains('does not exist');
  }

  Future<dynamic> artworks() => _rpcOrUnavailable('get_community_artworks', {
    'p_limit': 50,
    'p_offset': 0,
  });

  Future<dynamic> rooms(int offset) => _rpcOrUnavailable(
    'get_community_rooms',
    {'p_limit': 20, 'p_offset': offset},
  );

  Future<dynamic> room(String id) =>
      _rpcOrUnavailable('get_community_room', {'p_room_id': id});

  Future<dynamic> leaderboard(String id) =>
      _rpcOrUnavailable('get_community_leaderboard', {'p_room_id': id});

  Future<dynamic> joinArtwork(String artworkId) =>
      _rpcOrUnavailable('join_community_artwork', {'p_artwork_id': artworkId});

  Future<dynamic> leaveRoom(String roomId) =>
      _rpcOrUnavailable('leave_community_room', {'p_room_id': roomId});

  Future<dynamic> heartbeatRoom(String roomId) =>
      _rpcOrUnavailable('heartbeat_community_room', {'p_room_id': roomId});

  Future<dynamic> assignPets(
    String room,
    Map<String, int> pixels,
    String request,
  ) async {
    await _registerPets();
    return _rpcOrUnavailable('assign_community_pets', {
      'p_room_id': room,
      'p_pet_pixels': pixels,
      'p_request_id': request,
    });
  }

  /// El catálogo de mascotas es el del juego: se le avisa al servidor de las
  /// que haya. Si falla, las que ya conoce se pueden mandar igual.
  Future<void> _registerPets() async {
    try {
      await _rpcOrUnavailable('register_community_pets', {
        'p_pets': {for (final pet in homePets) pet.id: pet.basePixels},
      });
    } catch (error) {
      debugPrint('[COMMUNITY][PETS] $error');
    }
  }

  Future<dynamic> recallPet(String assignmentId) => _rpcOrUnavailable(
    'recall_community_pet',
    {'p_assignment_id': assignmentId},
  );

  Future<dynamic> syncPetLevels(Map<String, int> pixels) =>
      _rpcOrUnavailable('sync_community_pet_levels', {'p_pet_pixels': pixels});

  Future<dynamic> activateBoost(String roomId, String requestId) =>
      _rpcOrUnavailable('activate_community_boost', {
        'p_room_id': roomId,
        'p_request_id': requestId,
      });

  Future<dynamic> claimReward(String roomId) =>
      _rpcOrUnavailable('claim_community_reward', {'p_room_id': roomId});

  Future<dynamic> playerState() =>
      _rpcOrUnavailable('get_player_community_state');

  Future<List<Map<String, dynamic>>> activeArtworks() async {
    await AuthService.ensureSession();

    final response = await SupabaseService.client
        .from('community_artworks')
        .select('id,required_pixels')
        .eq('active', true)
        .order('created_at')
        .timeout(const Duration(seconds: 20));

    return [for (final row in response) Map<String, dynamic>.from(row)];
  }
}
