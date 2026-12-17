import 'community_artwork.dart';
import 'community_boosts.dart';
import 'community_pet.dart';

class CommunityRoom {
  CommunityRoom.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      status = json['status'] as String,
      artwork = CommunityArtwork.fromJson(
        Map<String, dynamic>.from(json['artwork'] as Map),
      ),
      target = (json['target_pixels'] as num).toDouble(),
      accumulated = (json['accumulated_pixels'] as num).toDouble(),
      rate = (json['pixels_per_second'] as num).toDouble(),
      endsAt = DateTime.parse(json['ends_at'] as String),
      calculatedAt = DateTime.parse(json['last_calculated_at'] as String),
      nextReturnAt = DateTime.tryParse(
        json['next_return_at']?.toString() ?? '',
      ),
      serverTime = DateTime.tryParse(json['server_time']?.toString() ?? ''),
      myContribution = (json['my_contribution'] as num?)?.toDouble() ?? 0,
      playerCount = (json['player_count'] as num?)?.toInt(),
      petCount = (json['pet_count'] as num?)?.toInt(),
      myPetCount = (json['my_pet_count'] as num?)?.toInt(),
      petSettings = switch (json['pet_settings']) {
        final Map settings => CommunityPetSettings.fromJson(
          Map<String, dynamic>.from(settings),
        ),
        _ => null,
      },
      activePets = {
        for (final Map pet in (json['active_pets'] as List?) ?? const [])
          pet['pet_id'] as String: (pet['quantity'] as num).toInt(),
      },
      availableSlots = (json['available_slots'] as num?)?.toInt(),
      maxPlayers = (json['max_players'] as num?)?.toInt() ?? 100,
      joinable = json['is_joinable'] as bool?,
      isMember = json['is_member'] as bool?,
      boosts = CommunityBoosts.tryParse(json);

  factory CommunityRoom.forArtwork(
    CommunityArtwork artwork, {
    Map<String, dynamic>? state,
  }) {
    final values = state ?? const <String, dynamic>{};
    final hasRoom =
        (values['id'] ?? values['room_id'])?.toString().isNotEmpty == true;
    return CommunityRoom.fromJson({
      ...values,
      'id': values['id']?.toString() ?? '',
      'status': values['status']?.toString() ?? 'catalog',
      'artwork': values['artwork'] is Map
          ? values['artwork']
          : {
              'id': artwork.id,
              'name': artwork.name,
              'description': artwork.description,
              'image_path': artwork.imagePath,
              'width': artwork.width,
              'height': artwork.height,
              'required_pixels': artwork.requiredPixels,
            },
      'target_pixels': values['target_pixels'] ?? artwork.requiredPixels,
      'accumulated_pixels': values['accumulated_pixels'] ?? 0,
      'pixels_per_second': values['pixels_per_second'] ?? 0,
      'ends_at': values['ends_at'] ?? '9999-12-31T00:00:00Z',
      'last_calculated_at':
          values['last_calculated_at'] ?? '1970-01-01T00:00:00Z',
      'player_count': values['player_count'] ?? (hasRoom ? null : 0),
      'pet_count': values['pet_count'] ?? (hasRoom ? null : 0),
    });
  }

  factory CommunityRoom.placeholder() => CommunityRoom.fromJson({
    'id': '',
    'status': 'loading',
    'artwork': {
      'id': '',
      'name': '…',
      'image_path': '',
      'width': 1,
      'height': 1,
    },
    'target_pixels': 0,
    'accumulated_pixels': 0,
    'pixels_per_second': 0,
    'ends_at': '1970-01-01T00:00:00Z',
    'last_calculated_at': '1970-01-01T00:00:00Z',
  });
  final String id, status;
  final CommunityArtwork artwork;
  final double target, accumulated, rate;
  final DateTime endsAt, calculatedAt;
  final DateTime? nextReturnAt, serverTime;
  final double myContribution;
  final int? playerCount;
  final int? petCount, myPetCount;
  final CommunityPetSettings? petSettings;
  final Map<String, int> activePets;
  final int? availableSlots;
  final int maxPlayers;
  final bool? joinable;
  final bool? isMember;

  /// Boosts comunitarios; null si el servidor aún no los entrega.
  final CommunityBoosts? boosts;
  bool get hasRoom => id.isNotEmpty;

  int? get openSlots =>
      availableSlots ??
      (playerCount == null
          ? null
          : (maxPlayers - playerCount!).clamp(0, maxPlayers).toInt());

  bool get isJoinable => joinable ?? openSlots == null || openSlots! > 0;

  CommunityRoom withHeartbeat(Map<String, dynamic> heartbeat) {
    final heartbeatMap = <String, dynamic>{
      'id': id,
      'status': status,
      'artwork': {
        'id': artwork.id,
        'name': artwork.name,
        'description': artwork.description,
        'image_path': artwork.imagePath,
        'width': artwork.width,
        'height': artwork.height,
        'required_pixels': artwork.requiredPixels,
      },
      'target_pixels': target,
      'accumulated_pixels': accumulated,
      'pixels_per_second': rate,
      'ends_at': endsAt.toIso8601String(),
      'last_calculated_at': calculatedAt.toIso8601String(),
      'next_return_at': nextReturnAt?.toIso8601String(),
      'server_time': heartbeat['server_time'] ?? serverTime?.toIso8601String(),
      'my_contribution': myContribution,
      'player_count': heartbeat['player_count'] ?? playerCount,
      'pet_count': petCount,
      'my_pet_count': myPetCount,
      'pet_settings': petSettings?.toJson(),
      'active_pets': [
        for (final entry in activePets.entries)
          {'pet_id': entry.key, 'quantity': entry.value},
      ],
      'available_slots': heartbeat['available_slots'] ?? availableSlots,
      'max_players': heartbeat['max_players'] ?? maxPlayers,
      'is_joinable': joinable,
      'is_member': isMember,
      ...?boosts?.toJson(),
    };
    return CommunityRoom.fromJson(heartbeatMap);
  }

  double progressAt(DateTime? now) {
    if (!hasRoom) return 0;
    var pixels = accumulated;
    if (now != null && status == 'active') {
      var until = now.isBefore(endsAt) ? now : endsAt;
      if (nextReturnAt != null && nextReturnAt!.isBefore(until)) {
        until = nextReturnAt!;
      }
      // Al terminar un boost el ritmo baja: se deja de extrapolar ahí y la
      // siguiente lectura del servidor retoma con el ritmo correcto.
      final boostEnd = boosts?.nextEnd;
      if (boostEnd != null && boostEnd.isBefore(until)) until = boostEnd;
      final seconds = until.difference(calculatedAt).inMilliseconds / 1000;
      if (seconds > 0) pixels += rate * seconds;
    }
    return target <= 0 ? 0 : (pixels / target).clamp(0.0, 1.0).toDouble();
  }
}
