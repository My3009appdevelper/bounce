import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/services/supabase_service.dart';

/// "¿Qué hay nuevo?" tal como lo cuenta el servidor.
@immutable
class SocialSummary {
  const SocialSummary({
    this.friendRequests = 0,
    this.friends = 0,
    this.outgoing = 0,
    this.gifts = 0,
    this.visitors = 0,
    this.boostedVisitors = 0,
    this.returnedPets = 0,
  });

  factory SocialSummary.fromJson(Map<String, dynamic> json) {
    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    return SocialSummary(
      friendRequests: count('friend_requests'),
      friends: count('friends'),
      outgoing: count('outgoing'),
      gifts: count('gifts'),
      visitors: count('visitors'),
      boostedVisitors: count('boosted_visitors'),
      returnedPets: count('returned_pets'),
    );
  }

  final int friendRequests;
  final int friends;
  final int outgoing;
  final int gifts;

  /// Visitantes que aún no he visto pasar por Home.
  final int visitors;

  /// Visitantes que ya están y ganaron más tiempo al interactuar.
  final int boostedVisitors;

  /// Mascotas que volvieron de Comunidad desde la última vez que la abrí.
  final int returnedPets;

  /// Cambia cuando cambia algo de las listas de Amigos.
  (int, int, int, int) get friendsStamp =>
      (friendRequests, friends, outgoing, gifts);

  SocialSummary withoutReturnedPets() => SocialSummary(
    friendRequests: friendRequests,
    friends: friends,
    outgoing: outgoing,
    gifts: gifts,
    visitors: visitors,
    boostedVisitors: boostedVisitors,
  );
}

/// El único reloj de las novedades sociales. Cada [interval] (y al volver al
/// juego) hace una sola consulta y avisa; los numeritos del menú salen de
/// [summary] y la pantalla que se esté viendo decide si vuelve a cargar.
///
/// Si algún día los avisos llegan al instante (Supabase Realtime), se cambia
/// aquí sin tocar las pantallas.
class SocialSync extends ChangeNotifier {
  SocialSync({
    Future<SocialSummary?> Function()? fetch,
    Future<void> Function()? markSeen,
    this.interval = defaultInterval,
  }) : _fetch = fetch ?? _fetchFromServer,
       _markSeen = markSeen ?? _markSeenOnServer;

  /// Cada cuánto se pregunta qué hay nuevo. Para cambiarlo basta con editarlo.
  static const defaultInterval = Duration(seconds: 30);

  final Future<SocialSummary?> Function() _fetch;
  final Future<void> Function() _markSeen;
  final Duration interval;

  SocialSummary _summary = const SocialSummary();
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;

  SocialSummary get summary => _summary;

  /// Solo pregunta mientras el juego está abierto.
  void setActive(bool active) {
    if (active == (_timer != null)) return;
    _timer?.cancel();
    _timer = null;
    if (!active) return;
    _timer = Timer.periodic(interval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  /// Pregunta ya. Avisa aunque no haya novedades o no haya internet: cada
  /// latido sirve también para que la pantalla visible reintente.
  Future<void> refresh() async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      final next = await _fetch();
      if (next != null) _summary = next;
    } catch (error) {
      debugPrint('[SOCIAL] $error');
    } finally {
      _busy = false;
    }
    if (!_disposed) notifyListeners();
  }

  /// Ya vi Comunidad: se apaga su aviso.
  Future<void> markCommunitySeen() async {
    if (_summary.returnedPets == 0 || _disposed) return;
    _summary = _summary.withoutReturnedPets();
    notifyListeners();
    try {
      await _markSeen();
    } catch (error) {
      debugPrint('[SOCIAL][SEEN] $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  static Future<SocialSummary?> _fetchFromServer() async {
    if (!SupabaseService.isReady ||
        SupabaseService.client.auth.currentUser == null) {
      return null;
    }
    final raw = await SupabaseService.client
        .rpc('get_social_summary')
        .timeout(const Duration(seconds: 10));
    return SocialSummary.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  static Future<void> _markSeenOnServer() async {
    if (!SupabaseService.isReady) return;
    await SupabaseService.client.rpc('mark_community_seen');
  }
}
