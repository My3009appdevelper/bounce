import 'community_artwork.dart';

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
      playerCount = (json['player_count'] as num?)?.toInt(),
      ballCount = (json['ball_count'] as num?)?.toInt(),
      arenaWidth =
          ((json['arena'] as Map?)?['width'] as num?)?.toDouble() ?? 400,
      arenaHeight =
          ((json['arena'] as Map?)?['height'] as num?)?.toDouble() ?? 400,
      activeBalls = ((json['active_balls'] as List?) ?? const [])
          .map(
            (e) => CommunityBallGroup.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(growable: false);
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
  final int? playerCount, ballCount;
  final double arenaWidth, arenaHeight;
  final List<CommunityBallGroup> activeBalls;
  double progressAt(DateTime? now) {
    var pixels = accumulated;
    if (now != null && status == 'active') {
      var until = now.isBefore(endsAt) ? now : endsAt;
      if (nextReturnAt != null && nextReturnAt!.isBefore(until))
        until = nextReturnAt!;
      final seconds = until.difference(calculatedAt).inMilliseconds / 1000;
      if (seconds > 0) pixels += rate * seconds;
    }
    return target <= 0 ? 0 : (pixels / target).clamp(0.0, 1.0).toDouble();
  }
}

class CommunityBallGroup {
  CommunityBallGroup.fromJson(Map<String, dynamic> json)
    : id = '${json['loan_id']}:${json['group_index']}',
      fruitId = json['fruit_id'] as String,
      level = (json['level'] as num).toInt(),
      quantity = (json['quantity'] as num).toInt(),
      diameter = (json['diameter'] as num).toDouble(),
      speed = (json['speed'] as num).toDouble(),
      returnAt = DateTime.parse(json['return_at'] as String);
  final String id, fruitId;
  final int level, quantity;
  final double diameter, speed;
  final DateTime returnAt;
}
