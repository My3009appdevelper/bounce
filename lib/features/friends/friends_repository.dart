import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import 'home_visitors.dart';
import 'home_visitors_cache.dart';

class FriendPlayer {
  const FriendPlayer({required this.userId, required this.username});

  FriendPlayer.fromJson(Map<String, dynamic> json)
    : userId = json['user_id'] as String,
      username = json['username'] as String? ?? 'Player';

  final String userId;
  final String username;
}

/// Regalo que me dejó un amigo y todavía no recojo. [material] es el id de un
/// material; [username] no viene al recogerlo.
class FriendGift {
  const FriendGift({
    required this.material,
    required this.amount,
    this.username = '',
  });

  FriendGift.fromJson(Map<String, dynamic> json)
    : material = json['material'] as String,
      amount = (json['amount'] as num).toInt(),
      username = json['username'] as String? ?? '';

  final String material;
  final int amount;
  final String username;
}

/// Qué premio queda al visitar a un amigo (se renueva cada 24 horas).
class FriendVisit {
  const FriendVisit({
    this.canReward = false,
    this.collected = const {},
    this.gifted = false,
  });

  factory FriendVisit.fromJson(Map<String, dynamic> json) => FriendVisit(
    canReward: json['can_reward'] == true,
    collected: {
      for (final id in json['collected'] as List? ?? const []) id as String,
    },
    gifted: json['gifted'] == true,
  );

  /// Globitos que se pueden recoger en una visita con premio.
  static const maxBubbles = 3;

  final bool canReward;

  /// Mascotas cuyo globito ya se recogió.
  final Set<String> collected;
  final bool gifted;
}

/// Mi código y mis listas de Amigos.
class FriendsOverview {
  const FriendsOverview({
    required this.code,
    this.maxFriends = 50,
    this.friends = const [],
    this.incoming = const [],
    this.outgoing = const [],
    this.blocked = const [],
    this.gifts = const [],
  });

  factory FriendsOverview.fromJson(Map<String, dynamic> json) {
    List<FriendPlayer> players(String key) => [
      for (final row in json[key] as List? ?? const [])
        FriendPlayer.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
    return FriendsOverview(
      code: json['code'] as String,
      maxFriends: (json['max_friends'] as num?)?.toInt() ?? 50,
      friends: players('friends'),
      incoming: players('incoming'),
      outgoing: players('outgoing'),
      blocked: players('blocked'),
      gifts: [
        for (final row in json['gifts'] as List? ?? const [])
          FriendGift.fromJson(Map<String, dynamic>.from(row as Map)),
      ],
    );
  }

  final String code;
  final int maxFriends;
  final List<FriendPlayer> friends;
  final List<FriendPlayer> incoming;
  final List<FriendPlayer> outgoing;
  final List<FriendPlayer> blocked;
  final List<FriendGift> gifts;

  /// El código en dos grupos, más fácil de dictar: K7PQ-M2XA.
  String get formattedCode =>
      code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;
}

/// Resultado de mandar una solicitud. [accepted] es verdadero cuando la otra
/// persona ya me había mandado la suya y quedamos como amigos.
typedef FriendRequestResult = ({bool accepted, String username});

/// Lo necesario para dibujar el Home de un amigo.
class FriendHome {
  const FriendHome({
    required this.username,
    this.layout,
    this.landLevel,
    this.petPixels = const {},
    this.workingPetIds = const {},
    this.visit = const FriendVisit(),
  });

  factory FriendHome.fromJson(Map<String, dynamic> json) => FriendHome(
    username: json['username'] as String? ?? 'Player',
    layout: switch (json['layout']) {
      final Map layout => Map<String, dynamic>.from(layout),
      _ => null,
    },
    landLevel: (json['land_level'] as num?)?.toInt(),
    petPixels: {
      for (final entry in (json['pet_pixels'] as Map? ?? const {}).entries)
        if (entry.value case final num pixels)
          entry.key as String: pixels.toInt(),
    },
    workingPetIds: {
      for (final id in json['working_pet_ids'] as List? ?? const [])
        id as String,
    },
    visit: switch (json['visit']) {
      final Map visit => FriendVisit.fromJson(Map<String, dynamic>.from(visit)),
      _ => const FriendVisit(),
    },
  );

  final String username;

  /// Distribución activa tal como se guardó; null si aún no ha subido ninguna.
  final Map<String, dynamic>? layout;
  final int? landLevel;
  final Map<String, int> petPixels;
  final Set<String> workingPetIds;
  final FriendVisit visit;
}

class FriendsRepository {
  FriendsRepository({SupabaseClient? client}) : _injected = client;

  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? SupabaseService.client;

  /// Amigos pide cuenta vinculada: un invitado no guarda en la nube.
  bool get hasAccount {
    if (_injected == null && !SupabaseService.isReady) return false;
    final user = _client.auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  Stream<Object?> get accountChanges =>
      _injected == null && !SupabaseService.isReady
      ? const Stream.empty()
      : _client.auth.onAuthStateChange;

  Future<FriendsOverview> load() async =>
      FriendsOverview.fromJson(_map(await _client.rpc('get_friends')));

  Future<FriendRequestResult> sendRequest(String code) async => _result(
    await _client.rpc('send_friend_request', params: {'p_code': code}),
  );

  Future<FriendRequestResult> sendRoomRequest(
    String roomId,
    String userId,
  ) async => _result(
    await _client.rpc(
      'send_room_friend_request',
      params: {'p_room_id': roomId, 'p_user_id': userId},
    ),
  );

  Future<void> respond(String userId, {required bool accept}) => _client.rpc(
    'respond_friend_request',
    params: {'p_user_id': userId, 'p_accept': accept},
  );

  Future<void> remove(String userId) =>
      _client.rpc('remove_friend', params: {'p_user_id': userId});

  Future<void> block(String userId) =>
      _client.rpc('block_player', params: {'p_user_id': userId});

  Future<void> unblock(String userId) =>
      _client.rpc('unblock_player', params: {'p_user_id': userId});

  Future<FriendHome> home(String userId) async => FriendHome.fromJson(
    _map(await _client.rpc('get_friend_home', params: {'p_user_id': userId})),
  );

  /// El servidor lleva la cuenta de globitos; la cantidad la pone el juego.
  Future<void> collectVisitMaterial(String userId, String petId) => _client.rpc(
    'collect_visit_material',
    params: {'p_friend_id': userId, 'p_pet_id': petId},
  );

  Future<void> leaveGift(String userId) =>
      _client.rpc('leave_friend_gift', params: {'p_friend_id': userId});

  /// Amigos que están ahora en mi casa, con lo que le queda a cada uno. Sin
  /// internet devuelve, de [cache], los que ya habían llegado.
  Future<List<FriendVisitor>> claimVisitors({HomeVisitorsCache? cache}) async {
    if (!hasAccount) return const [];
    final userId = _client.auth.currentUser!.id;
    List<Map<String, dynamic>> rows;
    try {
      final response = await _client
          .rpc(
            'claim_home_visitors',
            params: {
              'p_limit': VisitorSettings.maxVisitors,
              'p_stay_seconds': VisitorSettings.stay.inSeconds,
              'p_long_stay_seconds': VisitorSettings.longStay.inSeconds,
            },
          )
          // Con mala señal no se queda esperando: usa la copia.
          .timeout(const Duration(seconds: 10));
      rows = [
        for (final row in response as List)
          Map<String, dynamic>.from(row as Map),
      ];
      await cache?.save(userId, rows);
    } catch (error) {
      if (cache == null) rethrow;
      debugPrint('[HOME][VISITORS_OFFLINE] $error');
      rows = await cache.load(userId);
    }
    return rows.map(FriendVisitor.fromJson).toList();
  }

  /// Marca como recogidos todos mis regalos y dice cuáles eran.
  Future<List<FriendGift>> claimGifts() async => [
    for (final row in await _client.rpc('claim_friend_gifts') as List)
      FriendGift.fromJson(Map<String, dynamic>.from(row as Map)),
  ];

  static Map<String, dynamic> _map(Object? value) {
    if (value is! Map) throw const FormatException('Invalid friends response');
    return Map<String, dynamic>.from(value);
  }

  static FriendRequestResult _result(Object? value) {
    final json = _map(value);
    return (
      accepted: json['status'] == 'accepted',
      username: json['username'] as String? ?? 'Player',
    );
  }
}

String friendRequestMessage(
  FriendRequestResult result, {
  required bool spanish,
}) => result.accepted
    ? (spanish
          ? '¡${result.username} y tú ya son amigos!'
          : 'You and ${result.username} are now friends!')
    : (spanish
          ? 'Solicitud enviada a ${result.username}.'
          : 'Request sent to ${result.username}.');

/// Los errores del servidor, en palabras del jugador.
String friendErrorMessage(Object error, {required bool spanish}) {
  final code = error is PostgrestException ? error.message : '';
  final (english, spanishText) = switch (code) {
    'friend_not_found' => (
      'No player found with that code.',
      'No encontramos a nadie con ese código.',
    ),
    'friend_self' => ('That is your own code.', 'Ese es tu propio código.'),
    'friend_already' => ('You are already friends.', 'Ya son amigos.'),
    'friend_pending' => (
      'You already sent that request.',
      'Ya le mandaste solicitud.',
    ),
    'friend_limit' => ('You already have 50 friends.', 'Ya tienes 50 amigos.'),
    'friend_limit_other' => (
      'That player cannot take more friends.',
      'Esa persona ya no puede tener más amigos.',
    ),
    'friend_inbox_full' => (
      'That player has too many pending requests.',
      'Esa persona tiene demasiadas solicitudes sin responder.',
    ),
    'friend_sent_full' => (
      'You have too many unanswered requests. Cancel some first.',
      'Tienes muchas solicitudes sin respuesta. Cancela algunas.',
    ),
    'friend_request_gone' => (
      'That request is no longer available.',
      'Esa solicitud ya no está.',
    ),
    'friend_not_friends' => ('You are no longer friends.', 'Ya no son amigos.'),
    'friend_visit_limit' => (
      'You already used your 5 rewarded visits for today.',
      'Ya usaste tus 5 visitas con premio de hoy.',
    ),
    'friend_visit_collected' || 'friend_visit_full' => (
      'You already collected that today.',
      'Eso ya lo recogiste hoy.',
    ),
    'friend_gift_done' => (
      'You already left a gift today.',
      'Ya le dejaste regalo hoy.',
    ),
    'friends_account_required' => (
      'Link your account to use Friends.',
      'Vincula tu cuenta para usar Amigos.',
    ),
    'session_ended' => (
      'Your session is open on another device.',
      'Tu cuenta está abierta en otro dispositivo.',
    ),
    _ => (
      'Could not connect. Try again.',
      'No se pudo conectar. Inténtalo otra vez.',
    ),
  };
  return spanish ? spanishText : english;
}
