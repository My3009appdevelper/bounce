class CommunityReward {
  CommunityReward.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      artworkId = json['artwork_id'] as String,
      roomId = json['room_id'] as String;
  final String id, artworkId, roomId;
}
