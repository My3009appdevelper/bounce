import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/widgets/wood_plaque_snackbar.dart';
import 'community_boost_panel.dart';
import 'community_inventory.dart';
import '../friends/friends_repository.dart';
import 'community_leaderboard_dialog.dart';
import 'community_pets.dart';
import 'community_square_action_button.dart';
import '../scenarios/community_scenario_preview.dart';
import '../scenarios/scenario_definition.dart';
import 'community_service.dart';
import '../../core/services/server_clock_service.dart';
import 'community_repository.dart';
import 'community_room_card.dart';
import 'models/community_boosts.dart';
import 'models/community_room.dart';
import 'models/community_member.dart';

class CommunityRoomScreen extends StatefulWidget {
  const CommunityRoomScreen({
    super.key,
    required this.roomId,
    required this.inventory,
    required this.repository,
    this.initialRoom,
    this.initialScenario,
    this.membershipReserved = false,
  });
  final String roomId;
  final CommunityInventory inventory;
  final CommunityRoom? initialRoom;
  final ScenarioDefinition? initialScenario;
  final bool membershipReserved;
  final CommunityRepository repository;
  @override
  State<CommunityRoomScreen> createState() => _CommunityRoomScreenState();
}

class _CommunityRoomScreenState extends State<CommunityRoomScreen>
    with WidgetsBindingObserver {
  final _clock = ServerClockService();
  CommunityRoom? _room;
  List<CommunityMember> _leaders = [];
  Timer? _timer;
  Timer? _heartbeatTimer;
  bool _busy = false, _failed = false;
  bool _heartbeatBusy = false;
  bool _heartbeatUnavailable = false;
  bool _membershipReserved = false;
  bool _appActive = true;
  bool _closing = false;
  bool _leaveAttempted = false;
  bool _rewardAttempted = false;
  bool _boostBusy = false;
  String? _boostRequestId;
  int _ticks = 0;
  late String _activeRoomId;
  bool get es => Localizations.localeOf(context).languageCode == 'es';
  String t(String en, String sp) => es ? sp : en;
  @override
  void initState() {
    super.initState();
    _activeRoomId = widget.roomId;
    _membershipReserved = widget.membershipReserved;
    WidgetsBinding.instance.addObserver(this);
    _room = widget.initialRoom;
    if (_room?.serverTime != null) _clock.synchronize(_room!.serverTime!);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (++_ticks % 15 == 0 && (ModalRoute.of(context)?.isCurrent ?? false)) {
        _load();
      }
    });
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final workingPetIds = {
        for (final pet in widget.inventory.petsInRoom(_activeRoomId)) pet.petId,
      }.toList();
      final room = await widget.repository.room(_activeRoomId);
      if (!mounted) return;
      if (room.serverTime != null) _clock.synchronize(room.serverTime!);
      setState(() => _room = room);

      try {
        await widget.inventory.reconcile();
      } catch (e) {
        debugPrint('[COMMUNITY] Reconcile: $e');
      }
      if (workingPetIds.isNotEmpty) {
        widget.inventory.publishCompletion(room, workingPetIds);
      }

      if (room.status == 'completed' &&
          room.myContribution > 0 &&
          !_rewardAttempted) {
        try {
          await widget.repository.claimReward(_activeRoomId);
          _rewardAttempted = true;
          await widget.inventory.reconcile();
        } on CommunityRpcUnavailableException {
          _rewardAttempted = true;
          debugPrint('[COMMUNITY] Reward RPC is not deployed yet');
        } catch (error, stackTrace) {
          debugPrint('[COMMUNITY][REWARD] $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }

      var leaders = _leaders;
      try {
        leaders = await widget.repository.leaderboard(_activeRoomId);
      } catch (error) {
        if (room.status != 'completed') rethrow;
        debugPrint('[COMMUNITY][LEADERBOARD] $error');
      }
      if (mounted) setState(() => _leaders = leaders);
      _startHeartbeat();
    } catch (error, stackTrace) {
      debugPrint('[ROOM_UI][ERROR] $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _heartbeatTimer?.cancel();
    if (!_closing) unawaited(_releaseMembershipIfNeeded());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (_appActive) {
      _startHeartbeat();
      if (mounted && !_busy) unawaited(_load());
    } else {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
  }

  bool get _hasLocalParticipation {
    final room = _room;
    if (room == null) return false;
    return widget.inventory.hasPetState
        ? widget.inventory.petsInRoom(_activeRoomId).isNotEmpty
        : (room.myPetCount ?? 0) > 0;
  }

  void _startHeartbeat() {
    if (!_membershipReserved ||
        !_appActive ||
        _room?.status != 'active' ||
        _heartbeatUnavailable ||
        _hasLocalParticipation ||
        _closing) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      return;
    }

    if (_heartbeatTimer != null) return;

    unawaited(_heartbeatNow());
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_heartbeatNow()),
    );
  }

  Future<void> _heartbeatNow() async {
    if (!mounted ||
        !_appActive ||
        !_membershipReserved ||
        _room?.status != 'active' ||
        _hasLocalParticipation ||
        _heartbeatUnavailable ||
        _heartbeatBusy ||
        _closing) {
      return;
    }

    _heartbeatBusy = true;
    try {
      final updated = await widget.repository.heartbeatRoom(
        _activeRoomId,
        artwork: _room?.artwork,
        current: _room,
      );
      if (!mounted) return;
      if (updated == null) {
        await _rejoinAfterExpiry();
        return;
      }
      if (updated.serverTime != null) _clock.synchronize(updated.serverTime!);
      setState(() => _room = updated);
      if (updated.status != 'active') {
        _startHeartbeat();
        await _load();
      }
    } on CommunityRpcUnavailableException {
      _heartbeatUnavailable = true;
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      debugPrint('[COMMUNITY] Heartbeat RPC is not deployed yet');
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][ERROR] Heartbeat failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (_looksLikeExpiredMembership(error)) {
        await _rejoinAfterExpiry();
      }
    } finally {
      _heartbeatBusy = false;
    }
  }

  bool _looksLikeExpiredMembership(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('expired') ||
        message.contains('reservation') ||
        message.contains('membership') ||
        message.contains('not found');
  }

  Future<void> _rejoinAfterExpiry() async {
    final artworkId = _room?.artwork.id;
    if (artworkId == null || artworkId.isEmpty || !mounted) return;

    try {
      final assignment = await widget.repository.joinArtwork(
        artworkId,
        fallback: _room,
      );
      if (!mounted || !assignment.reserved) return;

      setState(() {
        _activeRoomId = assignment.room.id;
        _room = assignment.room;
        _membershipReserved = true;
        _heartbeatUnavailable = false;
      });
      _startHeartbeat();
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][ERROR] Could not renew room membership: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _releaseMembershipIfNeeded() async {
    if (_leaveAttempted ||
        !_membershipReserved ||
        _hasLocalParticipation ||
        _activeRoomId.isEmpty) {
      return;
    }

    _leaveAttempted = true;
    try {
      await widget.repository.leaveRoom(_activeRoomId);
    } on CommunityRpcUnavailableException {
      debugPrint('[COMMUNITY] Leave RPC is not deployed yet');
    } catch (error, stackTrace) {
      debugPrint(
        '[COMMUNITY][ERROR] Could not release room membership: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _close() async {
    if (_closing) return;
    setState(() => _closing = true);
    try {
      await _releaseMembershipIfNeeded();
    } finally {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final canManagePets =
        room?.status == 'active' &&
        room?.petSettings != null &&
        widget.inventory.hasPetState &&
        !_busy &&
        !_failed &&
        !_closing;
    final progress =
        room?.progressAt(room.serverTime == null ? null : _clock.now) ?? 0.0;
    return PopScope<void>(
      canPop: !_closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF87A85C))),
            if (room != null)
              Positioned.fill(
                child: CommunityScenarioPreview(
                  key: ValueKey('construction-$_activeRoomId'),
                  artworkId: room.artwork.id,
                  petCounts: room.activePets,
                  myPetIds: [
                    for (final pet in widget.inventory.petsInRoom(
                      _activeRoomId,
                    ))
                      pet.petId,
                  ],
                  active: room.status == 'active',
                  initialScene: widget.initialScenario,
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final roomHeader = CommunityRoomCard(
                            room: room ?? CommunityRoom.placeholder(),
                            progress: progress,
                            onPlayersTap: _closing
                                ? null
                                : () => unawaited(_showLeaderboardDialog()),
                            onPetsTap: canManagePets
                                ? () => unawaited(_managePets(room!))
                                : null,
                          );
                          const headerGap = 3.0;
                          final singleRowWidth =
                              48 + headerGap + CommunityRoomCard.headerWidth;

                          final backButton = CommunitySquareActionButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: t('Back', 'Regresar'),
                            onPressed: _closing ? null : _close,
                          );

                          // El boost va en la esquina superior derecha, a
                          // la derecha de las placas; si no cabe ahí, baja el
                          // encabezado para que no se tapen.
                          final boost =
                              room != null &&
                                  room.status == 'active' &&
                                  room.boosts != null
                              ? CommunityBoostPanel(
                                  boosts: room.boosts!,
                                  now: _clock.now ?? DateTime.now(),
                                  spanish: es,
                                  busy: _boostBusy,
                                  onActivate:
                                      _closing ||
                                          !(_membershipReserved ||
                                              _hasLocalParticipation)
                                      ? null
                                      : () => unawaited(_activateBoost()),
                                )
                              : null;
                          final boostRoom = boost == null
                              ? 0.0
                              : headerGap + CommunityBoostPanel.offerDiameter;

                          if (constraints.maxWidth >=
                              singleRowWidth + boostRoom) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: CommunityRoomCard.headerHeight,
                                  child: Center(child: backButton),
                                ),
                                const SizedBox(width: headerGap),
                                roomHeader,
                                if (boost != null) ...[const Spacer(), boost],
                              ],
                            );
                          }

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [backButton, const Spacer(), ?boost],
                              ),
                              const SizedBox(height: 8),
                              Center(child: roomHeader),
                            ],
                          );
                        },
                      ),
                      if (_failed)
                        Text(
                          t(
                            'Connection failed; last known data shown.',
                            'Sin conexión; se muestran los últimos datos.',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _say(String text) {
    if (!mounted) return;
    WoodPlaqueSnackBar.show(context, text, replaceCurrent: true);
  }

  /// Activa un boost para toda la sala. El identificador se conserva si no se
  /// sabe si la petición llegó (error de red), así reintentar no duplica el
  /// boost; un rechazo del servidor sí lo descarta.
  Future<void> _activateBoost() async {
    if (_boostBusy || _room == null) return;
    setState(() => _boostBusy = true);
    final requestId = _boostRequestId ??=
        CommunityRepository.newBoostRequestId();
    try {
      final updated = await widget.repository.activateBoost(
        _activeRoomId,
        requestId: requestId,
      );
      _boostRequestId = null;
      if (!mounted) return;
      if (updated.serverTime != null) _clock.synchronize(updated.serverTime!);
      setState(() => _room = updated);
      final minutes = updated.boosts?.durationMinutes ?? 30;
      _say(
        t(
          'Boost on! +$minutes min of faster building for the whole room.',
          '¡Boost activo! +$minutes min de construcción más rápida para toda '
              'la sala.',
        ),
      );
    } on CommunityBoostException catch (error) {
      _boostRequestId = null;
      _say(_boostFailureText(error));
      if (mounted && !_busy) unawaited(_load());
    } on CommunityRpcUnavailableException {
      _boostRequestId = null;
      _say(
        t(
          'Boosts are not available yet.',
          'Los boosts aún no están disponibles.',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][BOOST] $error');
      debugPrintStack(stackTrace: stackTrace);
      _say(
        t(
          'Could not activate the boost. Try again.',
          'No se pudo activar el boost. Inténtalo de nuevo.',
        ),
      );
    } finally {
      if (mounted) setState(() => _boostBusy = false);
    }
  }

  String _boostFailureText(CommunityBoostException error) =>
      switch (error.failure) {
        CommunityBoostFailure.cooldown => t(
          'You helped recently. Wait a bit to boost again.',
          'Ayudaste hace poco. Espera un momento para volver a impulsar.',
        ),
        CommunityBoostFailure.dailyLimit => t(
          'You reached your daily boost limit.',
          'Llegaste a tu límite diario de boosts.',
        ),
        CommunityBoostFailure.roomFull => t(
          'The room already has the maximum number of boosts.',
          'La sala ya tiene el máximo de boosts.',
        ),
        CommunityBoostFailure.roomInactive => t(
          'This room is no longer active.',
          'Esta sala ya no está activa.',
        ),
        CommunityBoostFailure.notMember => t(
          'Join the room to boost it.',
          'Únete a la sala para impulsarla.',
        ),
        CommunityBoostFailure.receiptRequired => t(
          'Watch the ad to boost the room.',
          'Mira el anuncio para impulsar la sala.',
        ),
        CommunityBoostFailure.unknown => t(
          'Could not activate the boost.',
          'No se pudo activar el boost.',
        ),
      };

  Future<void> _managePets(CommunityRoom room) async {
    try {
      await showCommunityPets(
        context,
        inventory: widget.inventory,
        roomId: room.id,
        settings: room.petSettings!,
        onChanged: () {
          if (mounted) _startHeartbeat();
        },
      );
    } finally {
      if (mounted) await _load();
    }
  }

  Future<CommunityFriendRequest> _addFriend(CommunityMember member) async {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    try {
      final result = await FriendsRepository().sendRoomRequest(
        _activeRoomId,
        member.userId!,
      );
      return (
        sent: true,
        message: friendRequestMessage(result, spanish: spanish),
      );
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS][ROOM] $error');
      debugPrintStack(stackTrace: stackTrace);
      return (
        sent: false,
        message: friendErrorMessage(error, spanish: spanish),
      );
    }
  }

  Future<void> _showLeaderboardDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CommunityLeaderboardDialog(
        leaders: List<CommunityMember>.of(_leaders),
        onAddFriend: _addFriend,
      ),
    );
  }
}
