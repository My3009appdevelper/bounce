import 'dart:async';
import '../../core/services/server_clock_service.dart';
import 'package:flutter/material.dart';
import 'community_inventory.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/cards/community_artwork_card.dart';
import '../../shared/artwork/fruit_palette.dart';
import 'community_controller.dart';
import 'community_repository.dart';
import 'community_room_card.dart';
import 'community_room_screen.dart';
import 'models/community_room.dart';
import '../scenarios/community_artwork_scenario_map.dart';
import '../scenarios/scenario_ground_backdrop.dart';
import '../scenarios/scenario_repository.dart';
import '../scenarios/scenario_scene_view.dart';
import '../scenarios/scenario_definition.dart';
import '../social/social_sync.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({
    super.key,
    required this.inventory,
    required this.tabs,
    required this.tabIndex,
    this.sync,
  });
  final TabController tabs;
  final int tabIndex;
  final CommunityInventory inventory;

  /// El latido con el que se recargan las salas mientras se ven.
  final SocialSync? sync;
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _loaded = false;
  final _controller = CommunityController();
  CommunityInventory get _inventory => widget.inventory;
  final _clock = ServerClockService();
  Timer? _timer;
  final _sinceLoad = Stopwatch()..start();
  final _rooms = <CommunityRoom>[];
  final _openingArtworks = <String>{};
  bool _busy = false;
  Object? _error;
  bool get es => Localizations.localeOf(context).languageCode == 'es';
  String t(String en, String sp) => es ? sp : en;
  @override
  void initState() {
    super.initState();
    widget.tabs.addListener(_tabChanged);
    widget.sync?.addListener(_synced);
    _rooms.addAll(CommunityRepository.cachedFirstPage);
    _load(reset: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          widget.tabs.index != widget.tabIndex ||
          !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      // Solo mueve las cuentas regresivas; las salas llegan con el latido.
      setState(() {});
    });
  }

  void _synced() {
    if (!mounted ||
        widget.tabs.index != widget.tabIndex ||
        !(ModalRoute.of(context)?.isCurrent ?? false) ||
        // Al entrar ya se cargó: no repetir enseguida.
        _sinceLoad.elapsed < const Duration(seconds: 10)) {
      return;
    }
    _load(reset: true);
  }

  void _tabChanged() {
    if (widget.tabs.index == widget.tabIndex && !widget.tabs.indexIsChanging) {
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    widget.tabs.removeListener(_tabChanged);
    widget.sync?.removeListener(_synced);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    _sinceLoad.reset();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      try {
        await _inventory.reconcile();
      } catch (e) {
        debugPrint('[COMMUNITY] Reconcile: $e');
      }
      final page = await _controller.load();
      if (!mounted) return;
      setState(() {
        if (page.isNotEmpty && page.first.serverTime != null) {
          _clock.synchronize(page.first.serverTime!);
        }
        _loaded = true;
        _rooms.clear();
        _rooms.addAll(page);
      });
    } catch (e, stackTrace) {
      debugPrint('[COMMUNITY_UI][ERROR] $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _error = e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openArtwork(CommunityRoom candidate) async {
    final artworkId = candidate.artwork.id;
    if (artworkId.isEmpty || _openingArtworks.contains(artworkId)) return;

    setState(() => _openingArtworks.add(artworkId));
    try {
      final assignment = await _controller.repository.joinArtwork(
        artworkId,
        fallback: candidate,
      );
      if (!mounted) return;
      ScenarioDefinition? initialScenario;
      try {
        final scene = await ScenarioRepository().load(
          CommunityArtworkScenarioMap.scenarioIdForArtwork(artworkId),
        );
        if (!mounted) return;
        await Future.wait([
          ScenarioGroundBackdrop.prepareAsset(context, scene.groundAsset),
          ScenarioSceneView.prepareGroundAsset(scene.groundAsset),
        ]);
        initialScenario = scene;
      } catch (error, stackTrace) {
        debugPrint('[COMMUNITY_UI][SCENE_PRELOAD] $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CommunityRoomScreen(
            roomId: assignment.room.id,
            inventory: _inventory,
            repository: _controller.repository,
            initialRoom: assignment.room,
            initialScenario: initialScenario,
            membershipReserved: assignment.reserved,
          ),
        ),
      );
      if (mounted) await _load(reset: true);
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY_UI][ERROR] Could not enter artwork: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (mounted) setState(() => _openingArtworks.remove(artworkId));
    }
  }

  Widget _catalogSection(
    String title,
    List<CommunityRoom> rooms, {
    Set<String> completedArtworkIds = const {},
  }) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              color: FactoryPalette.plaqueText,
              fontWeight: FontWeight.w900,
              shadows: const [
                Shadow(
                  color: FactoryPalette.woodShadow,
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
        if (rooms.isNotEmpty)
          SizedBox(
            height: CommunityArtworkCard.cardHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              itemCount: rooms.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final room = rooms[index];
                final artworkId = room.artwork.id;
                final isCompleted = completedArtworkIds.contains(artworkId);
                return CommunityCatalogRoomCard(
                  key: ValueKey('community-catalog-$artworkId'),
                  room: room,
                  progress: isCompleted ? 1 : room.progressAt(_clock.now),
                  showProgress: !isCompleted,
                  onTap:
                      artworkId.isEmpty || _openingArtworks.contains(artworkId)
                      ? null
                      : () => _openArtwork(room),
                );
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final newArtworks = <CommunityRoom>[];
    final inProgress = <CommunityRoom>[];
    final completed = <CommunityRoom>[];
    final completedArtworkIds = <String>{};
    final unlockedArtworkIds =
        widget.inventory.home.progress.communityUnlockedArtworkIds;

    for (final room in _rooms) {
      final artworkId = room.artwork.id;
      final fraction = room.progressAt(_clock.now);

      final isMyConstruction =
          room.isMember == true ||
          room.isMember == null &&
              (widget.inventory.activePets.any(
                (assignment) => assignment.roomId == room.id,
              ));
      final isActivelyBuilding =
          room.hasRoom &&
          isMyConstruction &&
          (room.status == 'active' || room.status == 'waiting') &&
          fraction < 1;
      final isCompletedByMe =
          unlockedArtworkIds.contains(artworkId) ||
          isMyConstruction && (room.status == 'completed' || fraction >= 1);

      if (isActivelyBuilding) {
        inProgress.add(room);
      } else if (isCompletedByMe) {
        completed.add(room);
      } else {
        newArtworks.add(room);
      }
    }

    inProgress.sort(
      (a, b) => b.progressAt(_clock.now).compareTo(a.progressAt(_clock.now)),
    );
    for (final room in completed) {
      completedArtworkIds.add(room.artwork.id);
    }
    final myConstructions = [...inProgress, ...completed];

    return FactoryGrass(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (_error != null) ...[
            Text(
              t(
                'Could not connect. Home is still available.',
                'No se pudo conectar. Hogar sigue disponible.',
              ),
            ),
            TextButton(
              onPressed: _busy ? null : () => _load(reset: true),
              child: Text(t('Retry', 'Reintentar')),
            ),
          ],
          if (_rooms.isEmpty && !_loaded)
            _catalogSection(t('New', 'Nuevas'), [CommunityRoom.placeholder()]),
          if (newArtworks.isNotEmpty)
            _catalogSection(t('New', 'Nuevas'), newArtworks),
          if (myConstructions.isNotEmpty)
            _catalogSection(
              t('My constructions', 'Mis construcciones'),
              myConstructions,
              completedArtworkIds: completedArtworkIds,
            ),
          if (_loaded && !_busy && _error == null && _rooms.isEmpty)
            Text(t('No rooms available', 'No hay salas disponibles')),
        ],
      ),
    );
  }
}
