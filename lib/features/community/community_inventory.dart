import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/services/auth_service.dart';
import '../../core/services/server_clock_service.dart';
import '../../core/services/supabase_service.dart';
import '../home/domain/home_simulation.dart';
import '../pets/catalog/pet_catalog.dart';
import 'community_service.dart';
import 'models/community_pet.dart';
import 'models/community_room.dart';

@immutable
class CommunityCompletionEvent {
  const CommunityCompletionEvent({required this.room, required this.petIds});

  final CommunityRoom room;
  final List<String> petIds;
}

/// Keeps pet assignments durable while offline and reconciles them with
/// Supabase. Legacy ball reservations are cleared after a successful sync.
class CommunityInventory {
  CommunityInventory(
    this.home,
    this.persist, {
    CommunityService? service,
    Future<void> Function()? ensureSession,
    String? Function()? currentUserId,
  }) : _service = service ?? CommunityService(),
       _ensureSession = ensureSession ?? AuthService.ensureSession,
       _currentUserIdOf = currentUserId ?? _supabaseUserId {
    _restoreCachedPetState();
  }

  final HomeSimulation home;
  final Future<void> Function() persist;
  final CommunityService _service;
  final Future<void> Function() _ensureSession;
  final String? Function() _currentUserIdOf;
  final _petClock = ServerClockService();
  final ValueNotifier<Set<String>> workingPetIds = ValueNotifier(const {});
  final ValueNotifier<List<CommunityCompletionEvent>> completionEvents =
      ValueNotifier(const []);
  final Stopwatch _petSyncElapsed = Stopwatch()..start();
  Timer? _petExpiryTimer;
  Duration? _lastPetStateElapsed;
  String? _playerStateOwner;
  List<CommunityPetAssignment>? _petAssignments;
  final Map<String, Set<String>> _pendingCompletionChecks = {};
  final Set<String> _queuedCompletionRoomIds = {};

  bool busy = false;

  String? get _currentUserId => _currentUserIdOf();

  static String? _supabaseUserId() => SupabaseService.isReady
      ? SupabaseService.client.auth.currentUser?.id
      : null;

  bool get hasPlayerState =>
      _playerStateOwner != null && _playerStateOwner == _currentUserId;

  bool get hasPetState => hasPlayerState && _petAssignments != null;

  DateTime? get serverNow => _petClock.now;

  bool get shouldRefreshPetState =>
      _petAssignments?.isNotEmpty == true &&
      (_lastPetStateElapsed == null ||
          _petSyncElapsed.elapsed - _lastPetStateElapsed! >=
              const Duration(seconds: 15));

  Iterable<CommunityPetAssignment> get activePets {
    final now = _petClock.now;
    return hasPetState && now != null
        ? _petAssignments!.where((pet) => pet.returnAt.isAfter(now))
        : const [];
  }

  void dispose() {
    _petExpiryTimer?.cancel();
    workingPetIds.dispose();
    completionEvents.dispose();
  }

  void dismissCompletion(String roomId) {
    completionEvents.value = List.unmodifiable([
      for (final event in completionEvents.value)
        if (event.room.id != roomId) event,
    ]);
  }

  void publishCompletion(CommunityRoom room, Iterable<String> petIds) {
    if (room.status != 'completed' ||
        room.myContribution <= 0 ||
        !_queuedCompletionRoomIds.add(room.id)) {
      return;
    }
    completionEvents.value = List.unmodifiable([
      ...completionEvents.value,
      CommunityCompletionEvent(
        room: room,
        petIds: List.unmodifiable(petIds.toSet()),
      ),
    ]);
  }

  void _restoreCachedPetState() {
    final userId = home.progress.communityPetStateUserId;
    if (userId == null || _currentUserId != null && _currentUserId != userId) {
      return;
    }

    try {
      _petAssignments = [
        for (final assignment in home.progress.communityPetAssignments)
          CommunityPetAssignment.fromJson(assignment),
      ];
      _playerStateOwner = userId;
      _petClock.synchronize(DateTime.now().toUtc());
      _publishWorkingPetIds();
    } catch (error) {
      debugPrint('[COMMUNITY] Cached pet assignments are invalid: $error');
    }
  }

  void _publishWorkingPetIds() {
    final now = _petClock.now;
    final activeIds = <String>{
      if (now != null)
        for (final assignment in _petAssignments ?? const [])
          if (assignment.returnAt.isAfter(now)) assignment.petId,
    };
    final current = workingPetIds.value;
    if (current.length != activeIds.length ||
        activeIds.any((id) => !current.contains(id))) {
      workingPetIds.value = Set.unmodifiable(activeIds);
    }

    _petExpiryTimer?.cancel();
    if (now == null) return;
    DateTime? nextReturn;
    for (final assignment in _petAssignments ?? const []) {
      if (assignment.returnAt.isAfter(now) &&
          (nextReturn == null || assignment.returnAt.isBefore(nextReturn))) {
        nextReturn = assignment.returnAt;
      }
    }
    if (nextReturn != null) {
      _petExpiryTimer = Timer(
        nextReturn.difference(now),
        _publishWorkingPetIds,
      );
    }
  }

  bool _matchesPetCache(
    String userId,
    List<CommunityPetAssignment> assignments,
  ) {
    final cached = home.progress.communityPetAssignments;
    if (home.progress.communityPetStateUserId != userId ||
        cached.length != assignments.length) {
      return false;
    }
    for (var index = 0; index < assignments.length; index++) {
      final expected = assignments[index].toJson();
      final existing = cached[index];
      if (expected.length != existing.length ||
          expected.entries.any((entry) => existing[entry.key] != entry.value)) {
        return false;
      }
    }
    return true;
  }

  Iterable<CommunityPetAssignment> petsInRoom(String roomId) =>
      activePets.where((pet) => pet.roomId == roomId);

  Map<PetDefinition, int> get availablePetLevels {
    final workingIds = activePets.map((pet) => pet.petId).toSet();
    return {
      for (final pet in homePets)
        if (home.isUnlocked(pet) && !workingIds.contains(pet.id))
          pet: pet.levelAt(home.progress.homeConstruction(pet.id)),
    };
  }

  String _uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> assignPets(String roomId, Set<String> petIds) async {
    if (busy || !hasPetState) throw StateError('Pet assignments unavailable');
    final pixels = {
      for (final pet in availablePetLevels.keys)
        if (petIds.contains(pet.id))
          pet.id: home.progress.homeConstruction(pet.id),
    };
    if (pixels.isEmpty || pixels.length != petIds.length) {
      throw StateError('Invalid pet selection');
    }
    await _changePets(() => _service.assignPets(roomId, pixels, _uuid()));
  }

  Future<void> recallPet(String id) async {
    if (busy || !activePets.any((pet) => pet.id == id)) {
      throw StateError('Pet assignment unavailable');
    }
    await _changePets(() => _service.recallPet(id));
  }

  /// Regresa todas las mascotas activas de la cuenta actual. Se usa al cerrar
  /// sesión de invitado: el avance ya ganado queda en el servidor y las
  /// mascotas dejan de generar. Si no se puede leer o regresar alguna, lanza
  /// error para que el cierre de sesión no continúe.
  Future<void> recallAllPets() async {
    await _waitUntilIdle();
    await reconcile();
    if (!hasPetState) throw StateError('Pet state unavailable');
    final rooms = {for (final pet in activePets) pet.roomId};
    var attemptsLeft = activePets.length;
    while (activePets.isNotEmpty) {
      if (attemptsLeft-- <= 0) throw StateError('Pets are still working');
      await recallPet(activePets.first.id);
    }
    await _leaveRooms(rooms);
  }

  /// Libera al instante el lugar en las salas donde el juego regresó todas las
  /// mascotas por su cuenta (cerrar sesión, cambiar de cuenta). Un retiro
  /// manual conserva el lugar el plazo habitual. Si la sala aún tiene mascotas
  /// del jugador, el servidor no la libera.
  Future<void> _leaveRooms(Iterable<String> roomIds) async {
    for (final roomId in roomIds.toSet()) {
      try {
        await _service.leaveRoom(roomId);
      } on Object catch (error) {
        debugPrint('[COMMUNITY] Releasing room $roomId: $error');
      }
    }
  }

  /// Regresa las mascotas de la cuenta que el progreso de este dispositivo no
  /// tiene desbloqueadas. Se usa al elegir "progreso de este dispositivo" al
  /// entrar a una cuenta: la partida de la nube se reemplaza, pero las
  /// asignaciones de Comunidad viven en el servidor y quedarían trabajando con
  /// mascotas que ya no existen en la partida.
  Future<void> recallUnownedPets() async {
    await _waitUntilIdle();
    await reconcile();
    if (!hasPetState) throw StateError('Pet state unavailable');
    final rooms = <String>{};
    for (final assignment in List.of(activePets)) {
      final pet = petForId(assignment.petId);
      if (pet != null && home.isUnlocked(pet)) continue;
      await recallPet(assignment.id);
      rooms.add(assignment.roomId);
    }
    await _leaveRooms(rooms);
  }

  Future<void> _waitUntilIdle() async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (busy) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('A community pet request is still running');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> syncPetLevels() async {
    if (busy || !hasPetState) return;
    final updated = <String, int>{};
    for (final assignment in activePets) {
      final pet = petForId(assignment.petId);
      if (pet == null) continue;
      final pixels = home.progress.homeConstruction(pet.id);
      if (pet.levelAt(pixels) > assignment.level) updated[pet.id] = pixels;
    }
    if (updated.isEmpty) return;
    await _changePets(() => _service.syncPetLevels(updated));
  }

  Future<void> _changePets(Future<dynamic> Function() request) async {
    final userId = _playerStateOwner!;
    busy = true;
    try {
      await _ensureSession();
      if (userId != _currentUserId) {
        throw StateError('Community account changed');
      }
      final raw = await request();
      if (raw is! Map || raw['pet_assignments'] is! List) {
        throw const FormatException('Invalid community pet state');
      }
      if (_applyPetState(Map<String, dynamic>.from(raw), userId)) {
        await persist();
      }
    } finally {
      busy = false;
    }
  }

  bool _applyPetState(Map<String, dynamic> state, String userId) {
    if (_currentUserId != userId) throw StateError('Community account changed');
    final assignments = state['pet_assignments'];
    final serverTime = DateTime.tryParse('${state['server_time']}');
    if (assignments is! List ||
        assignments.any((assignment) => assignment is! Map) ||
        serverTime == null) {
      throw const FormatException('Invalid community pet state');
    }

    final nextAssignments = [
      for (final Map assignment in assignments)
        CommunityPetAssignment.fromJson(Map<String, dynamic>.from(assignment)),
    ];
    final changed = !_matchesPetCache(userId, nextAssignments);
    _petAssignments = nextAssignments;
    _petClock.synchronize(serverTime);
    _playerStateOwner = userId;
    _lastPetStateElapsed = _petSyncElapsed.elapsed;
    home.progress
      ..communityPetStateUserId = userId
      ..communityPetAssignments = [
        for (final assignment in nextAssignments) assignment.toJson(),
      ];
    _publishWorkingPetIds();
    return changed;
  }

  void _captureCompletedAssignments(
    Iterable<CommunityPetAssignment> previousAssignments,
  ) {
    final currentAssignmentIds = {
      for (final assignment in _petAssignments ?? const []) assignment.id,
    };
    for (final assignment in previousAssignments) {
      if (currentAssignmentIds.contains(assignment.id)) continue;
      _pendingCompletionChecks
          .putIfAbsent(assignment.roomId, () => <String>{})
          .add(assignment.petId);
    }
  }

  Future<void> _resolveCompletionChecks() async {
    for (final entry in _pendingCompletionChecks.entries.toList()) {
      try {
        final raw = await _service.room(entry.key);
        if (raw is! Map) {
          throw const FormatException('Invalid community room response');
        }
        final room = CommunityRoom.fromJson(Map<String, dynamic>.from(raw));
        publishCompletion(room, entry.value);
        _pendingCompletionChecks.remove(entry.key);
      } catch (error) {
        // Keep the candidate for the next player-state sync if the network is
        // temporarily unavailable. This lookup must not block pet recovery.
        debugPrint('[COMMUNITY][COMPLETION] Room lookup failed: $error');
      }
    }
  }

  Future<void> reconcile() async {
    if (busy) return;
    busy = true;
    try {
      await _ensureSession();
      final userId = _currentUserId!;
      final previousAssignments = List<CommunityPetAssignment>.of(
        _petAssignments ?? const [],
      );
      final raw = await _service.playerState();
      if (raw is! Map) {
        throw const FormatException('Unexpected player state');
      }

      final state = Map<String, dynamic>.from(raw);
      final petStateChanged = _applyPetState(state, userId);
      _captureCompletedAssignments(previousAssignments);
      var changed = _syncUnlocks(state['unlocked_artworks']);
      if (petStateChanged) changed = true;
      // Supabase retired community ball loans during the pet-construction
      // cutover. Remove any legacy local reservations after pet state sync.
      if (home.progress.communityReservations.isNotEmpty) {
        home.progress.communityReservations.clear();
        changed = true;
      }
      if (changed) await persist();
      await _resolveCompletionChecks();
    } finally {
      busy = false;
    }
  }

  bool _syncUnlocks(Object? raw) {
    if (raw is! List) return false;
    var changed = false;
    for (final value in raw) {
      if (value is Map && value['artwork_id'] is String) {
        changed =
            home.progress.unlockCommunityArtwork(
              value['artwork_id'] as String,
            ) ||
            changed;
      }
    }
    return changed;
  }
}
