import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/auth_service.dart';
import '../../core/services/supabase_service.dart';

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

  Future<dynamic> rooms(int offset) =>
      _rpc('get_community_rooms', {'p_limit': 20, 'p_offset': offset});

  Future<dynamic> room(String id) =>
      _rpc('get_community_room', {'p_room_id': id});

  Future<dynamic> leaderboard(String id) =>
      _rpc('get_community_leaderboard', {'p_room_id': id});

  Future<dynamic> loan(String room, List balls, int hours, String request) =>
      _rpc('loan_community_balls', {
        'p_room_id': room,
        'p_balls': balls,
        'p_duration_hours': hours,
        'p_request_id': request,
      });
  Future<dynamic> returnLoan(String id) =>
      _rpc('return_community_balls', {'p_loan_id': id});

  Future<dynamic> playerState() => _rpc('get_player_community_state');
}
