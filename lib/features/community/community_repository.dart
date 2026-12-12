import 'community_service.dart';
import 'models/community_room.dart';
import 'models/community_member.dart';

class CommunityRepository {
  CommunityRepository({CommunityService? service})
    : _service = service ?? CommunityService();
  final CommunityService _service;
  static List<CommunityRoom> cachedFirstPage = const [];
  static Future<List<CommunityRoom>>? _firstPage;
  Future<List<CommunityRoom>> rooms(int offset) {
    if (offset != 0) return _fetch(offset);
    return _firstPage ??= _fetch(0)
        .then((page) {
          cachedFirstPage = page;
          return page;
        })
        .whenComplete(() => _firstPage = null);
  }

  static Future<void> preload() async {
    try {
      await CommunityRepository().rooms(0);
    } catch (_) {}
  }

  Future<List<CommunityRoom>> _fetch(int offset) async {
    final page = (await _service.rooms(offset) as List)
        .map((e) => CommunityRoom.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    // Compatibility with older catalog RPCs that omit total counts.
    for (var i = 0; i < page.length; i++) {
      if (page[i].playerCount == null || page[i].ballCount == null) {
        try {
          page[i] = await room(page[i].id);
        } catch (_) {}
      }
    }
    return page;
  }

  Future<Map<String, int>> myBallCounts() async {
    final state = await _service.playerState();
    if (state is! Map || state['loans'] is! List) {
      throw const FormatException('Unexpected player state loans');
    }
    final counts = <String, int>{};
    final now = DateTime.parse(state['server_time'].toString());
    for (final loan in state['loans'] as List) {
      if (loan['returned_at'] != null ||
          !DateTime.parse(loan['return_at'].toString()).isAfter(now))
        continue;
      final id = loan['room_id'] as String;
      final count =
          (loan['ball_count'] as num?)?.toInt() ??
          (loan['balls'] as List).fold<int>(
            0,
            (sum, b) => sum + (b['quantity'] as num).toInt(),
          );
      counts[id] = (counts[id] ?? 0) + count;
    }
    return counts;
  }

  Future<CommunityRoom> room(String id) async => CommunityRoom.fromJson(
    Map<String, dynamic>.from(await _service.room(id) as Map),
  );
  Future<List<CommunityMember>> leaderboard(String id) async =>
      (await _service.leaderboard(id) as List)
          .map(
            (e) =>
                CommunityMember.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
}
