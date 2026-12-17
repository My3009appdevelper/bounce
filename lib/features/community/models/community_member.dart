/// Relación con quien aparece en la clasificación. [unavailable]: invitado, no
/// usa Amigos. Sin dato (yo mismo o servidor sin Amigos) queda en null.
enum CommunityFriendState { none, pending, friend, unavailable }

class CommunityMember {
  CommunityMember.fromJson(Map<String, dynamic> json)
    : username = json['username'] as String? ?? 'Player',
      position = (json['position'] as num?)?.toInt() ?? 0,
      contribution = (json['contributed_pixels'] as num).toDouble(),
      isMe = json['is_me'] == true,
      userId = json['user_id'] as String?,
      friendState = CommunityFriendState.values
          .asNameMap()[json['friend_state']];
  final String username;
  final int position;
  final double contribution;
  final bool isMe;
  final String? userId;
  final CommunityFriendState? friendState;
}
