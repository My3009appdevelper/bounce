import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'community_service.dart';
import 'models/community_artwork.dart';
import 'models/community_boosts.dart';
import 'models/community_member.dart';
import 'models/community_room.dart';

class CommunityRoomAssignment {
  const CommunityRoomAssignment({required this.room, required this.reserved});

  final CommunityRoom room;
  final bool reserved;
}

class CommunityRepository {
  CommunityRepository({CommunityService? service})
    : _service = service ?? CommunityService();

  final CommunityService _service;
  static List<CommunityRoom> cachedFirstPage = const [];
  static Future<List<CommunityRoom>>? _firstPage;
  static Future<List<CommunityRoom>>? _catalogPage;

  Future<List<CommunityRoom>> catalog({int offset = 0}) {
    if (offset != 0) return Future.value(const []);

    return _catalogPage ??= _fetchCatalog()
        .then((page) {
          cachedFirstPage = page;
          return page;
        })
        .whenComplete(() => _catalogPage = null);
  }

  /// Legacy room paging remains available while the artwork catalog RPC is
  /// being deployed remotely.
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
      await CommunityRepository().catalog();
    } catch (_) {}
  }

  Future<List<CommunityRoom>> _fetchCatalog() async {
    try {
      final parsed = _parseCatalog(await _service.artworks());
      return _hydrateCatalog(_deduplicateByArtwork(parsed));
    } on CommunityRpcUnavailableException {
      debugPrint(
        '[COMMUNITY] get_community_artworks is unavailable; '
        'using the legacy catalog fallback',
      );
      return _legacyCatalog();
    } on FormatException catch (error, stackTrace) {
      debugPrint('[COMMUNITY][ERROR] Invalid artwork catalog: $error');
      debugPrintStack(stackTrace: stackTrace);
      return _legacyCatalog();
    }
  }

  Future<List<CommunityRoom>> _legacyCatalog() async {
    List<CommunityRoom> legacyRooms = const [];
    try {
      legacyRooms = await _fetch(0);
    } on CommunityRpcUnavailableException {
      debugPrint('[COMMUNITY] Legacy room catalog is unavailable');
    }

    try {
      final artworks = await _service.activeArtworks();
      final roomsByArtwork = <String, List<CommunityRoom>>{};
      for (final room in legacyRooms) {
        roomsByArtwork.putIfAbsent(room.artwork.id, () => []).add(room);
      }

      final result = <CommunityRoom>[];
      for (final json in artworks) {
        final artwork = CommunityArtwork.fromJson(json);
        final candidates = roomsByArtwork[artwork.id] ?? const [];
        result.add(
          candidates.isEmpty
              ? CommunityRoom.forArtwork(artwork)
              : _preferRoom(candidates),
        );
      }

      if (result.isNotEmpty || (artworks.isEmpty && legacyRooms.isEmpty)) {
        return result;
      }
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY] Active artwork fallback failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    return _deduplicateByArtwork(legacyRooms);
  }

  Future<List<CommunityRoom>> _fetch(int offset) async {
    final page = (await _service.rooms(offset) as List)
        .map((e) => CommunityRoom.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    // Compatibility with older catalog RPCs that omit total counts.
    for (var i = 0; i < page.length; i++) {
      if (page[i].playerCount == null || page[i].petCount == null) {
        try {
          page[i] = await room(page[i].id);
        } catch (_) {}
      }
    }
    return page;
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

  Future<Map<String, dynamic>> claimReward(String roomId) async {
    final raw = await _service.claimReward(roomId);
    if (raw is! Map) throw const FormatException('Invalid community reward');
    return Map<String, dynamic>.from(raw);
  }

  Future<CommunityRoomAssignment> joinArtwork(
    String artworkId, {
    CommunityRoom? fallback,
  }) async {
    try {
      final raw = await _service.joinArtwork(artworkId);
      final roomMap = _joinRoomMap(raw, fallback?.artwork);

      if (roomMap != null) {
        return CommunityRoomAssignment(
          room: CommunityRoom.fromJson(roomMap),
          reserved: true,
        );
      }

      final roomId = _roomId(raw);
      if (roomId != null) {
        return CommunityRoomAssignment(
          room: await room(roomId),
          reserved: true,
        );
      }

      throw const FormatException(
        'join_community_artwork returned no room assignment',
      );
    } on CommunityRpcUnavailableException {
      if (fallback?.hasRoom == true) {
        return CommunityRoomAssignment(room: fallback!, reserved: false);
      }
      rethrow;
    }
  }

  Future<void> leaveRoom(String roomId) => _service.leaveRoom(roomId);

  /// Identificador para una activación de boost. El mismo identificador se
  /// puede reenviar sin duplicar el boost si no se sabe si la petición llegó.
  static String newBoostRequestId() => const Uuid().v4();

  /// Activa un boost comunitario y devuelve la sala ya actualizada.
  /// Lanza [CommunityBoostException] cuando el servidor lo rechaza.
  Future<CommunityRoom> activateBoost(
    String roomId, {
    required String requestId,
  }) async {
    final dynamic raw;
    try {
      raw = await _service.activateBoost(roomId, requestId);
    } on PostgrestException catch (error) {
      final failure = CommunityBoostException.fromServer(
        error.message,
        error.details?.toString(),
      );
      if (failure.failure == CommunityBoostFailure.unknown) rethrow;
      throw failure;
    }
    final map = _firstMap(raw);
    if (map == null) throw const FormatException('Invalid boost response');
    return CommunityRoom.fromJson(map);
  }

  Future<CommunityRoom?> heartbeatRoom(
    String roomId, {
    CommunityArtwork? artwork,
    CommunityRoom? current,
  }) async {
    final raw = await _service.heartbeatRoom(roomId);
    final response = _firstMap(raw);
    if (response?['active'] == false) {
      return response?['reason'] == 'room_unavailable' ? room(roomId) : null;
    }
    final roomMap = _joinRoomMap(raw, artwork);
    if (roomMap != null) return CommunityRoom.fromJson(roomMap);
    if (current != null && response != null) {
      return current.withHeartbeat(response);
    }
    return room(roomId);
  }

  List<CommunityRoom> _parseCatalog(dynamic raw) {
    final items = _catalogItems(raw);
    final rooms = <CommunityRoom>[];

    for (final item in items) {
      final artworkMap = _artworkMap(item);
      if (artworkMap == null) continue;

      final artwork = CommunityArtwork.fromJson(artworkMap);
      final roomMap = _catalogRoomMap(item, artworkMap);
      rooms.add(CommunityRoom.forArtwork(artwork, state: roomMap));
    }

    return rooms;
  }

  List<Map<String, dynamic>> _catalogItems(dynamic raw) {
    if (raw is List) {
      return [
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }

    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final key in const ['artworks', 'items', 'catalog', 'data']) {
        final value = map[key];
        if (value is List) {
          return [
            for (final item in value)
              if (item is Map) Map<String, dynamic>.from(item),
          ];
        }
      }
      return [map];
    }

    throw const FormatException('Unexpected community artwork catalog');
  }

  Map<String, dynamic>? _artworkMap(Map<String, dynamic> item) {
    for (final key in const ['artwork', 'setup']) {
      final value = item[key];
      if (value is Map) return Map<String, dynamic>.from(value);
    }

    if (item['image_path'] != null && item['name'] != null) {
      if (item['id'] != null || item['artwork_id'] == null) return item;
      return {...item, 'id': item['artwork_id']};
    }

    if (item['artwork_id'] != null) {
      return {
        'id': item['artwork_id'],
        'name': item['name'] ?? '',
        'image_path': item['image_path'] ?? '',
        'width': item['width'] ?? 1,
        'height': item['height'] ?? 1,
        'required_pixels': item['required_pixels'],
      };
    }

    return null;
  }

  Map<String, dynamic>? _catalogRoomMap(
    Map<String, dynamic> item,
    Map<String, dynamic> artworkMap,
  ) {
    Map<String, dynamic>? candidate;

    for (final key in const [
      'room',
      'candidate_room',
      'assigned_room',
      'room_state',
    ]) {
      final value = item[key];
      if (value is Map) {
        candidate = Map<String, dynamic>.from(value);
        break;
      }
    }

    if (candidate == null && item['rooms'] is List) {
      final rooms = [
        for (final value in item['rooms'] as List)
          if (value is Map) Map<String, dynamic>.from(value),
      ];
      if (rooms.isNotEmpty) {
        candidate = rooms.firstWhere(_looksJoinable, orElse: () => rooms.first);
      }
    }

    if (candidate == null && _looksLikeRoom(item)) {
      candidate = Map<String, dynamic>.from(item);
    }

    final normalized = <String, dynamic>{...?candidate};
    if (normalized['id'] == null && normalized['room_id'] != null) {
      normalized['id'] = normalized['room_id'];
    }
    final nestedArtwork = normalized['artwork'];
    if (nestedArtwork is! Map ||
        nestedArtwork['image_path'] == null ||
        nestedArtwork['name'] == null) {
      normalized['artwork'] = artworkMap;
    }

    for (final key in const [
      'player_count',
      'pet_count',
      'server_time',
      'available_slots',
      'max_players',
      'is_joinable',
      'is_member',
    ]) {
      if (normalized[key] == null && item[key] != null) {
        normalized[key] = item[key];
      }
    }

    return normalized;
  }

  bool _looksLikeRoom(Map<String, dynamic> value) =>
      value['target_pixels'] != null ||
      value['accumulated_pixels'] != null ||
      value['ends_at'] != null ||
      value['room_id'] != null;

  bool _looksJoinable(Map<String, dynamic> value) {
    final explicit = value['is_joinable'];
    if (explicit is bool) return explicit;

    final slots = value['available_slots'];
    if (slots is num) return slots.toInt() > 0;

    final players = value['player_count'];
    final max = value['max_players'];
    if (players is num && max is num) return players < max;

    return true;
  }

  List<CommunityRoom> _deduplicateByArtwork(Iterable<CommunityRoom> rooms) {
    final byArtwork = <String, CommunityRoom>{};
    for (final room in rooms) {
      final key = room.artwork.id.isNotEmpty ? room.artwork.id : room.id;
      if (key.isEmpty) continue;

      final previous = byArtwork[key];
      if (previous == null || _shouldPrefer(room, previous)) {
        byArtwork[key] = room;
      }
    }
    return byArtwork.values.toList(growable: false);
  }

  CommunityRoom _preferRoom(Iterable<CommunityRoom> rooms) {
    var selected = rooms.first;
    for (final room in rooms.skip(1)) {
      if (_shouldPrefer(room, selected)) selected = room;
    }
    return selected;
  }

  bool _shouldPrefer(CommunityRoom candidate, CommunityRoom current) {
    if (candidate.isJoinable != current.isJoinable) {
      return candidate.isJoinable;
    }
    if (candidate.hasRoom != current.hasRoom) return candidate.hasRoom;

    final candidateSlots = candidate.openSlots;
    final currentSlots = current.openSlots;
    if (candidateSlots != null && currentSlots != null) {
      return candidateSlots > currentSlots;
    }
    return false;
  }

  Future<List<CommunityRoom>> _hydrateCatalog(
    List<CommunityRoom> catalog,
  ) async {
    final hydrated = <CommunityRoom>[];
    for (final candidate in catalog) {
      if (candidate.hasRoom &&
          (candidate.playerCount == null || candidate.petCount == null)) {
        try {
          hydrated.add(await room(candidate.id));
          continue;
        } catch (error, stackTrace) {
          debugPrint('[COMMUNITY] Candidate room details unavailable: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      hydrated.add(candidate);
    }
    return hydrated;
  }

  Map<String, dynamic>? _joinRoomMap(dynamic raw, [CommunityArtwork? artwork]) {
    final map = _firstMap(raw);
    if (map == null) return null;

    Map<String, dynamic>? roomMap;
    for (final key in const [
      'room',
      'candidate_room',
      'assigned_room',
      'room_state',
    ]) {
      final value = map[key];
      if (value is Map) {
        roomMap = Map<String, dynamic>.from(value);
        break;
      }
    }

    roomMap ??= _looksLikeRoom(map) ? Map<String, dynamic>.from(map) : null;
    if (roomMap == null) return null;

    if (roomMap['target_pixels'] == null ||
        roomMap['ends_at'] == null ||
        roomMap['last_calculated_at'] == null) {
      return null;
    }

    if (roomMap['id'] == null && roomMap['room_id'] != null) {
      roomMap['id'] = roomMap['room_id'];
    }
    final nestedArtwork = roomMap['artwork'];
    if (artwork != null &&
        (nestedArtwork is! Map ||
            nestedArtwork['image_path'] == null ||
            nestedArtwork['name'] == null)) {
      roomMap['artwork'] = {
        'id': artwork.id,
        'name': artwork.name,
        'description': artwork.description,
        'image_path': artwork.imagePath,
        'width': artwork.width,
        'height': artwork.height,
        'required_pixels': artwork.requiredPixels,
      };
    }
    return roomMap;
  }

  Map<String, dynamic>? _firstMap(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return Map<String, dynamic>.from(raw.first as Map);
    }
    return null;
  }

  String? _roomId(dynamic raw) {
    final map = _firstMap(raw);
    final value = map?['room_id'] ?? map?['id'];
    final id = value?.toString().trim();
    return id == null || id.isEmpty ? null : id;
  }
}
