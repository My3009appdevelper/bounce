class CommunityBallLoan {
  CommunityBallLoan.fromJson(Map<String,dynamic> json)
    : id = json['id'] as String, roomId = json['room_id'] as String,
      requestId = json['request_id'] as String,
      balls = (json['balls'] as List).map((e) => Map<String,dynamic>.from(e as Map)).toList(),
      returnAt = DateTime.parse(json['return_at'] as String),
      returnedAt = DateTime.tryParse(json['returned_at']?.toString() ?? '');
  final String id, roomId, requestId;
  final List<Map<String,dynamic>> balls;
  final DateTime returnAt;
  final DateTime? returnedAt;
}
