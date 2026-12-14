class CommunityMember {
  CommunityMember.fromJson(Map<String, dynamic> json)
    : username = json['username'] as String? ?? 'Player',
      position = (json['position'] as num?)?.toInt() ?? 0,
      contribution = (json['contributed_pixels'] as num).toDouble(),
      isMe = json['is_me'] == true;
  final String username;
  final int position;
  final double contribution;
  final bool isMe;
}
