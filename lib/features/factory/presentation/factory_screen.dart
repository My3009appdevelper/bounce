import 'dart:async';
import 'dart:io';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_text.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../settings/presentation/balance_editor.dart';
import '../game/bancal_layout.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../market/presentation/customer_arrival.dart';
import '../../boosts/presentation/boost_banner.dart';
import '../../market/domain/customer_market.dart' show CustomerOrder;
import '../../../core/config/development_profile.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/wood_plaque_snackbar.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../game/factory_game.dart';
import '../../home/domain/home_simulation.dart';
import '../../home/domain/home_floor_catalog.dart';
import '../../home/domain/home_object_catalog.dart';
import '../../home/presentation/factory_home.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../pets/presentation/pet_completion_dialog.dart';
import '../catalog/floor_catalog.dart' show FloorDefinition;
import '../../settings/domain/game_balance.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../domain/progress.dart';
import '../../../core/storage/save_store.dart';
import 'upgrade_page.dart';
import 'laboratory_previews_screen.dart';
import '../../community/community_inventory.dart';
import '../../community/community_completion_dialog.dart';
import '../../community/community_screen.dart';
import '../../community/community_repository.dart';
import '../../scenarios/scenario_editor_screen.dart';
import '../../scenarios/scenario_catalog.dart';
import '../../profile/presentation/link_progress_dialog.dart';
import '../../profile/presentation/player_profile_dialog.dart';
import '../../profile/data/player_save_repository.dart';
import '../../profile/data/player_save_snapshot.dart';
import '../../profile/data/player_save_sync_coordinator.dart';
import '../../scenarios/home_layout_repository.dart';

class _KeepAliveGame extends StatefulWidget {
  const _KeepAliveGame({required this.child});
  final Widget child;

  @override
  State<_KeepAliveGame> createState() => _KeepAliveGameState();
}

class _KeepAliveGameState extends State<_KeepAliveGame>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class FactoryScreen extends StatefulWidget {
  const FactoryScreen({
    required this.onLanguage,
    required this.onAppearance,
    this.openStore,
    super.key,
  });
  final ValueChanged<String> onLanguage;
  final ValueChanged<Appearance> onAppearance;
  final Future<SaveStore> Function()? openStore;

  @override
  State<FactoryScreen> createState() => _FactoryScreenState();
}

enum _GameTab { building, pets, home, community }

class _FactoryScreenState extends State<FactoryScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final TabController _tabs;
  _GameTab _selectedTab = _GameTab.building;
  SaveStore? _store;
  FactoryGame? _game;
  CommunityInventory? _communityInventory;
  Timer? _autosave;
  Timer? _laboratoryAutomationTimer;
  Timer? _cloudSaveTimer;
  Timer? _cloudSavePollTimer;
  // Invitación a vincular Google: una vez por sesión, 5 minutos después del
  // primer arte completado (o al abrir la app si ya estaba completado).
  static const _linkPromptDelay = Duration(minutes: 5);
  Timer? _linkPromptTimer;
  bool _linkPromptShown = false;
  StreamSubscription<AuthState>? _cloudSaveAuthSubscription;
  final ValueNotifier<PlayerSaveCloudStatus> _cloudSaveStatus = ValueNotifier(
    PlayerSaveCloudStatus.idle,
  );
  PlayerSaveSyncCoordinator? _cloudSaveCoordinator;
  DateTime? _lastCloudSaveSyncAt;
  String? _lastCloudSaveAuthUserId;
  String? _lastPromptedCloudConflict;
  bool _cloudSaveSyncing = false;
  bool _cloudSaveSyncPending = false;
  bool _cloudConflictDialogOpen = false;
  bool _restoringCloudSave = false;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _resetting = false;
  bool _completionOpen = false;
  bool _completionScheduled = false;
  bool _communityCompletionOpen = false;
  bool _communityCompletionScheduled = false;
  bool _petCelebrationOpen = false;
  bool _petCelebrationScheduled = false;
  bool _homeObjectCelebrationOpen = false;
  bool _homeObjectCelebrationScheduled = false;
  bool _refreshScheduled = false;
  bool _routeVisible = true;
  bool _drawerOpen = false;
  bool _communitySignedOut = false;
  bool _signingOut = false;
  bool _active = true;
  String? _homeEnvironmentAsset;
  String _selectedHomeFloorId = defaultHomeFloorId;
  bool _laboratoryAutomationEnabled = DevelopmentProfile.isLaboratory;
  bool _laboratoryAutoBoostsEnabled = false;
  bool _laboratoryClaimingBoost = false;
  int _laboratoryAutomationPurchases = 0;
  final List<({PixelArt art, List<Pigment?> balls})> _pendingCompletions = [];
  int _completedArt = 0;
  int _ballCount = 0;
  final Set<String> _knownUnlockedPetIds = {};
  final Set<String> _knownUnlockedHomeObjectAssetIds = {};
  final Set<String> _knownCompletedArtworkIds = {};
  final List<PetDefinition> _pendingPetCelebrations = [];
  final List<HomeUnlockableObjectDefinition> _pendingHomeObjectCelebrations =
      [];

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String en, String es) => _spanish ? es : en;

  String? get _chromeBackgroundAsset =>
      _selectedTab == _GameTab.home ? _homeEnvironmentAsset : null;

  void _homeEnvironmentChanged(String asset) {
    if (!mounted || _homeEnvironmentAsset == asset) return;
    setState(() => _homeEnvironmentAsset = asset);
  }

  bool get _hasCommunityWork =>
      _communityInventory?.workingPetIds.value.isNotEmpty == true;

  void _syncEngine() {
    final game = _game;
    if (game == null) return;
    if (_active &&
        !_resetting &&
        !_restoringCloudSave &&
        !_cloudConflictDialogOpen) {
      game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }

  void _tabChanged() {
    final tab = _GameTab.values[_tabs.index];
    if (tab == _selectedTab) return;
    setState(() => _selectedTab = tab);
    _scheduleCompletion();
    _schedulePetCelebration();
    _scheduleHomeObjectCelebration();
    _communityCompletionAvailable();
  }

  Future<void> _editBalance(FactoryGame game) async {
    final updated = await Navigator.of(context).push<GameBalance>(
      MaterialPageRoute(
        builder: (_) =>
            BalanceEditor(balance: game.progress.balance, spanish: _spanish),
      ),
    );
    if (!mounted || updated == null || !identical(_game, game)) return;
    game.applyBalance(updated);
    await _save();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _scheduleCompletion();
    _schedulePetCelebration();
    _scheduleHomeObjectCelebration();
    _communityCompletionAvailable();
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _GameTab.values.length, vsync: this)
      ..addListener(_tabChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final store = await (widget.openStore?.call() ?? _openLocalStore());
      final progress = await store.load(
        fallback: DevelopmentProfile.isLaboratory
            ? DevelopmentProfile.createFreshLaboratoryProgress
            : null,
      );
      if (DevelopmentProfile.isLaboratory) {
        // Persist the fixture immediately so the laboratory profile behaves
        // like a normal save from the first launch onward.
        await store.save(progress);
        debugPrint('[DEV] Laboratory profile loaded');
      }
      if (!mounted) return;
      final initialHomeFloor = homeFloorById(_selectedHomeFloorId);
      final backgroundWarmups = <Future<void>>[
        precacheImage(AssetImage(initialHomeFloor.groundAsset), context),
        precacheImage(AssetImage(initialHomeFloor.fenceAsset), context),
        if (progress.activeFloor.backgroundAsset case final background?)
          precacheImage(AssetImage(background), context),
      ];
      await Future.wait(backgroundWarmups);
      if (!mounted) return;
      final game = FactoryGame(progress, onEconomyChanged: _refresh);
      if (!_active) game.pauseEngine();
      setState(() {
        _store = store;
        _install(game);
      });
      unawaited(_initializeCloudSaveSync(store));
      _startLaboratoryAutomation();
      unawaited(CommunityRepository.preload());
      unawaited(_syncCommunityPets(refresh: true));
      if (progress.language case final String language) {
        widget.onLanguage(language);
      }
      widget.onAppearance(progress.appearance);
      _autosave = Timer.periodic(const Duration(seconds: 15), (_) {
        if (_active) {
          unawaited(_save());
          unawaited(_syncCommunityPets());
        }
      });
    } catch (error, stack) {
      debugPrint('Load failed: $error\n$stack');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<SaveStore> _openLocalStore() async =>
      DevelopmentProfile.openStore(await getApplicationSupportDirectory());

  int _customerRevision = 0;
  int _unlockedFloors = 0;

  void _install(FactoryGame game) {
    final previousGame = _game;
    previousGame?.home.unlockedPets.removeListener(_petUnlockCountChanged);
    previousGame?.home.unlockedHomeObjects.removeListener(
      _homeObjectUnlockCountChanged,
    );
    previousGame?.disposeArrivalClock();
    final previousInventory = _communityInventory;
    if (previousInventory != null) {
      previousInventory.workingPetIds.removeListener(_communityPetStateChanged);
      previousInventory.completionEvents.removeListener(
        _communityCompletionAvailable,
      );
      previousInventory.dispose();
    }
    _game = game;
    _communityInventory = CommunityInventory(game.home, () async {
      if (identical(_game, game) && !_resetting) {
        await _store!.save(game.progress);
        _scheduleCloudSaveSync();
      }
    });
    game.home.setWorkingCommunityPetIds(
      _communityInventory!.workingPetIds.value,
    );
    _knownUnlockedPetIds
      ..clear()
      ..addAll([
        for (final pet in homePets)
          if (game.home.isUnlocked(pet)) pet.id,
      ]);
    _knownUnlockedHomeObjectAssetIds
      ..clear()
      ..addAll(game.home.unlockedHomeObjectAssetIds);
    _knownCompletedArtworkIds
      ..clear()
      ..addAll([
        for (final art in game.progress.artworks)
          if (game.progress.isArtworkComplete(art)) art.id,
      ]);
    _pendingPetCelebrations.clear();
    _pendingHomeObjectCelebrations.clear();
    _pendingCompletions.clear();
    _petCelebrationOpen = false;
    _homeObjectCelebrationOpen = false;
    _homeObjectCelebrationScheduled = false;
    game.home.unlockedPets.addListener(_petUnlockCountChanged);
    game.home.unlockedHomeObjects.addListener(_homeObjectUnlockCountChanged);
    _communityInventory!.workingPetIds.addListener(_communityPetStateChanged);
    _communityInventory!.completionEvents.addListener(
      _communityCompletionAvailable,
    );
    _completionOpen = false;
    _completedArt = game.progress.completedArt;
    if (_completedArt > 0) _scheduleLinkPrompt();
    _ballCount = game.progress.ballCount;
    _customerRevision = game.customerRevision;
    _unlockedFloors = game.progress.arenaLevel;
  }

  Future<void> _syncCommunityPets({bool refresh = false}) async {
    final inventory = _communityInventory;
    final game = _game;
    if (inventory == null ||
        game == null ||
        !SupabaseConfig.configured ||
        !_active ||
        _resetting ||
        _communitySignedOut ||
        _signingOut) {
      return;
    }
    try {
      if (refresh ||
          !inventory.hasPlayerState ||
          inventory.shouldRefreshPetState) {
        final previousUnlocks = Set<String>.of(
          game.progress.communityUnlockedArtworkIds,
        );
        await inventory.reconcile();
        final currentUnlocks = game.progress.communityUnlockedArtworkIds;
        if (mounted &&
            identical(_game, game) &&
            (previousUnlocks.length != currentUnlocks.length ||
                !previousUnlocks.containsAll(currentUnlocks))) {
          setState(() {});
        }
      }
      if (mounted &&
          identical(_communityInventory, inventory) &&
          _active &&
          !_resetting &&
          !_communitySignedOut) {
        await inventory.syncPetLevels();
      }
    } catch (error) {
      debugPrint('[COMMUNITY] Pet synchronization: $error');
    }
  }

  void _communityCompletionAvailable() {
    if (!mounted ||
        !_active ||
        !_routeVisible ||
        _drawerOpen ||
        _resetting ||
        _completionOpen ||
        _petCelebrationOpen ||
        _homeObjectCelebrationOpen ||
        _communityCompletionOpen ||
        _communityCompletionScheduled) {
      return;
    }
    _communityCompletionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _communityCompletionScheduled = false;
      if (mounted) unawaited(_showCommunityCompletion());
    });
  }

  Future<void> _showCommunityCompletion() async {
    final inventory = _communityInventory;
    if (inventory == null ||
        !_active ||
        !_routeVisible ||
        _drawerOpen ||
        _resetting ||
        _completionOpen ||
        _petCelebrationOpen ||
        _homeObjectCelebrationOpen ||
        _communityCompletionOpen) {
      return;
    }
    final pending = inventory.completionEvents.value;
    if (pending.isEmpty) return;

    final event = pending.first;
    _communityCompletionOpen = true;
    try {
      if (!mounted || !identical(_communityInventory, inventory)) return;
      await CommunityCompletionDialog.show(context, room: event.room);
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][COMPLETION] $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (identical(_communityInventory, inventory)) {
        inventory.dismissCompletion(event.room.id);
      }
      _communityCompletionOpen = false;
      if (mounted) {
        if (inventory.completionEvents.value.isNotEmpty) {
          _communityCompletionAvailable();
        } else {
          _scheduleCompletion();
          _schedulePetCelebration();
        }
        _scheduleHomeObjectCelebration();
      }
    }
  }

  void _petUnlockCountChanged() {
    final game = _game;
    if (game == null) return;
    for (final pet in homePets) {
      if (game.home.isUnlocked(pet) && _knownUnlockedPetIds.add(pet.id)) {
        _pendingPetCelebrations.add(pet);
      }
    }
    _schedulePetCelebration();
  }

  void _homeObjectUnlockCountChanged() {
    final game = _game;
    if (game == null) return;
    for (final object in homeUnlockableObjects) {
      if (game.home.isHomeObjectUnlocked(object.assetId) &&
          _knownUnlockedHomeObjectAssetIds.add(object.assetId)) {
        _pendingHomeObjectCelebrations.add(object);
      }
    }
    _scheduleHomeObjectCelebration();
  }

  bool get _canShowPetCelebration =>
      _active &&
      _routeVisible &&
      _selectedTab == _GameTab.pets &&
      !_drawerOpen &&
      !_resetting &&
      !_completionOpen &&
      !_communityCompletionOpen &&
      !_petCelebrationOpen &&
      !_homeObjectCelebrationOpen &&
      !_homeObjectCelebrationScheduled;

  void _schedulePetCelebration() {
    if (_pendingPetCelebrations.isEmpty ||
        !_canShowPetCelebration ||
        _petCelebrationScheduled ||
        _communityInventory?.completionEvents.value.isNotEmpty == true) {
      return;
    }
    _petCelebrationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _petCelebrationScheduled = false;
      if (!mounted ||
          !_canShowPetCelebration ||
          _communityInventory?.completionEvents.value.isNotEmpty == true ||
          _pendingPetCelebrations.isEmpty) {
        return;
      }
      final game = _game;
      if (game == null) return;
      final pet = _pendingPetCelebrations.removeAt(0);
      _petCelebrationOpen = true;
      unawaited(_showPetCelebration(game, pet));
    });
  }

  Future<void> _showPetCelebration(FactoryGame game, PetDefinition pet) async {
    game.holdCustomers = true;
    try {
      await PetCompletionDialog.show(context, pet);
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        _petCelebrationOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
        _scheduleHomeObjectCelebration();
      }
    }
  }

  bool get _canShowHomeObjectCelebration =>
      _active &&
      _routeVisible &&
      _selectedTab == _GameTab.home &&
      !_drawerOpen &&
      !_resetting &&
      !_completionOpen &&
      !_communityCompletionOpen &&
      !_petCelebrationOpen &&
      !_homeObjectCelebrationOpen &&
      !_completionScheduled &&
      !_communityCompletionScheduled &&
      !_petCelebrationScheduled;

  void _scheduleHomeObjectCelebration() {
    if (_pendingHomeObjectCelebrations.isEmpty ||
        !_canShowHomeObjectCelebration ||
        _homeObjectCelebrationScheduled ||
        _petCelebrationScheduled ||
        _communityInventory?.completionEvents.value.isNotEmpty == true) {
      return;
    }
    _homeObjectCelebrationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _homeObjectCelebrationScheduled = false;
      if (!mounted ||
          !_canShowHomeObjectCelebration ||
          _communityInventory?.completionEvents.value.isNotEmpty == true ||
          _pendingHomeObjectCelebrations.isEmpty) {
        return;
      }
      final game = _game;
      if (game == null) return;
      final object = _pendingHomeObjectCelebrations.removeAt(0);
      _homeObjectCelebrationOpen = true;
      unawaited(_showHomeObjectCelebration(game, object));
    });
  }

  Future<void> _showHomeObjectCelebration(
    FactoryGame game,
    HomeUnlockableObjectDefinition object,
  ) async {
    game.holdCustomers = true;
    try {
      await loadScenarioCatalog();
      final asset = scenarioAssetById(object.assetId);
      if (asset?.path == null) {
        debugPrint('[HOME][COMPLETION] Missing image for ${object.assetId}');
        return;
      }
      if (!mounted || !identical(_game, game)) return;
      await CompletionCelebration.show(
        context,
        name: asset!.name(_spanish),
        image: Image.asset(
          asset.path!,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('[HOME][COMPLETION] $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        _homeObjectCelebrationOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
        _scheduleHomeObjectCelebration();
      }
    }
  }

  void _communityPetStateChanged() {
    final game = _game;
    final inventory = _communityInventory;
    if (game != null && inventory != null) {
      game.home.setWorkingCommunityPetIds(inventory.workingPetIds.value);
    }
    if (mounted) setState(() {});
  }

  void _refresh() {
    if (!mounted || _resetting) return;
    final binding = WidgetsBinding.instance;
    // Flame can call update(0) while its widget is laying out.
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_refreshScheduled) return;
      _refreshScheduled = true;
      binding.addPostFrameCallback((_) {
        _refreshScheduled = false;
        _refresh();
      });
      return;
    }
    final game = _game!;
    final progress = game.progress;
    final updated = progress.completedArt;
    if (updated > _completedArt) {
      // Solo el primer arte de la sesión inicia la cuenta de 5 minutos.
      if (_completedArt == 0) _scheduleLinkPrompt();
      final standsByArtwork = {
        for (final stand in progress.fruitStands) stand.art.id: stand,
      };
      for (final art in progress.artworks) {
        if (!progress.isArtworkComplete(art) ||
            !_knownCompletedArtworkIds.add(art.id)) {
          continue;
        }
        final stand = standsByArtwork[art.id];
        _pendingCompletions.add((
          art: art,
          balls: stand == null
              ? const <Pigment?>[]
              : [for (final entry in stand.physicalFleet) entry.ball.pigment],
        ));
      }
      _scheduleCompletion();
      _schedulePetCelebration();
    }
    if (progress.ballCount < _ballCount ||
        updated != _completedArt ||
        progress.arenaLevel != _unlockedFloors ||
        game.customerRevision != _customerRevision) {
      unawaited(_save());
    }
    _completedArt = updated;
    _ballCount = progress.ballCount;
    _customerRevision = game.customerRevision;
    _unlockedFloors = progress.arenaLevel;
    setState(() {});
  }

  bool get _canShowCompletion =>
      _active &&
      _routeVisible &&
      _selectedTab == _GameTab.building &&
      !_drawerOpen &&
      !_completionOpen &&
      !_communityCompletionOpen &&
      !_petCelebrationOpen &&
      !_homeObjectCelebrationOpen &&
      !_homeObjectCelebrationScheduled &&
      _communityInventory?.completionEvents.value.isEmpty != false &&
      !_resetting;

  void _scheduleCompletion() {
    if (_pendingCompletions.isEmpty ||
        !_canShowCompletion ||
        _completionScheduled) {
      return;
    }
    _completionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _completionScheduled = false;
      if (!mounted || !_canShowCompletion) return;
      if (_pendingCompletions.isEmpty) return;
      final game = _game;
      if (game == null) return;
      final finished = _pendingCompletions.removeAt(0);
      _completionOpen = true;
      unawaited(_showCompletedArtwork(game, finished.art, finished.balls));
    });
  }

  Future<void> _showCompletedArtwork(
    FactoryGame game,
    PixelArt artwork,
    List<Pigment?> balls,
  ) async {
    game.holdCustomers = true;
    try {
      await ArtworkDialog.showCompletion(context, artwork, balls);
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        _completionOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
        _scheduleHomeObjectCelebration();
      }
    }
  }

  Future<void> _save() async {
    final store = _store;
    final game = _game;
    if (_resetting || store == null || game == null) return;
    try {
      await store.save(game.progress);
      _scheduleCloudSaveSync();
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } catch (error, stack) {
      debugPrint('Save failed: $error\n$stack');
      if (mounted && !_saveFailed) setState(() => _saveFailed = true);
    }
  }

  void _setCloudSaveStatus(PlayerSaveCloudStatus status) {
    if (mounted) _cloudSaveStatus.value = status;
  }

  Future<void> _initializeCloudSaveSync(SaveStore store) async {
    if (DevelopmentProfile.isLaboratory || !SupabaseConfig.configured) return;
    try {
      await AuthService.ensureSession();
      if (!mounted || !identical(_store, store)) return;

      final client = SupabaseService.client;
      final coordinator = PlayerSaveSyncCoordinator(
        backend: PlayerSaveRepository(client: client),
        metadataRepository: FilePlayerSaveSyncMetadataRepository(
          store.directory,
        ),
      );
      _cloudSaveCoordinator = coordinator;
      _lastCloudSaveAuthUserId = coordinator.linkedUserId;
      _cloudSaveAuthSubscription = client.auth.onAuthStateChange.listen(
        (_) {
          final userId = coordinator.linkedUserId;
          if (userId == _lastCloudSaveAuthUserId) return;
          _lastCloudSaveAuthUserId = userId;
          _lastPromptedCloudConflict = null;
          if (userId == null) {
            _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
          } else {
            unawaited(_syncCloudSave(force: true));
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[SAVE SYNC][AUTH] $error');
          debugPrintStack(stackTrace: stackTrace);
        },
      );
      _cloudSavePollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
        if (_active) unawaited(_syncCloudSave());
      });

      if (coordinator.linkedUserId != null) {
        await _syncCloudSave(force: true);
      }
    } catch (error, stackTrace) {
      debugPrint('[SAVE SYNC][INIT] $error');
      debugPrintStack(stackTrace: stackTrace);
      _setCloudSaveStatus(
        _isNetworkError(error)
            ? PlayerSaveCloudStatus.offline
            : PlayerSaveCloudStatus.error,
      );
    }
  }

  void _scheduleCloudSaveSync() {
    if (!mounted ||
        DevelopmentProfile.isLaboratory ||
        !_active ||
        _restoringCloudSave ||
        _cloudSaveCoordinator?.linkedUserId == null) {
      return;
    }
    _cloudSaveSyncPending = true;
    final elapsed = _lastCloudSaveSyncAt == null
        ? const Duration(seconds: 2)
        : DateTime.now().difference(_lastCloudSaveSyncAt!);
    final wait = elapsed >= const Duration(seconds: 60)
        ? const Duration(seconds: 2)
        : const Duration(seconds: 60) - elapsed;
    _cloudSaveTimer?.cancel();
    _cloudSaveTimer = Timer(wait, () => unawaited(_syncCloudSave()));
  }

  Future<PlayerSaveSnapshot> _captureLocalPlayerSave() async {
    final game = _game;
    final store = _store;
    if (game == null || store == null) {
      throw StateError('The local game save is not ready');
    }
    final homeState = await HomeLayoutRepository(
      store.directory,
    ).exportCloudState();
    return PlayerSaveSnapshot.capture(
      progress: game.progress,
      homeState: homeState,
    );
  }

  Future<void> _syncCloudSave({bool force = false}) async {
    final coordinator = _cloudSaveCoordinator;
    if (DevelopmentProfile.isLaboratory || coordinator == null) return;
    if (_cloudSaveSyncing) {
      if (force) _cloudSaveSyncPending = true;
      return;
    }
    if (!mounted || _restoringCloudSave || _resetting) return;
    if (!force && !_active) return;
    if (!force &&
        _lastCloudSaveSyncAt != null &&
        DateTime.now().difference(_lastCloudSaveSyncAt!) <
            const Duration(seconds: 60)) {
      return;
    }

    final userId = coordinator.linkedUserId;
    if (userId == null) {
      _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
      return;
    }

    _cloudSaveTimer?.cancel();
    _cloudSaveSyncing = true;
    _cloudSaveSyncPending = false;
    _setCloudSaveStatus(PlayerSaveCloudStatus.syncing);
    try {
      final store = _store;
      final game = _game;
      if (store == null || game == null) {
        _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
        return;
      }
      final homeRepository = HomeLayoutRepository(store.directory);
      final localSnapshot = await _captureLocalPlayerSave();
      final hasLocalState =
          localSnapshot.hasMeaningfulProgress ||
          await homeRepository.hasMeaningfulSavedState();
      final result = await coordinator.synchronize(
        localSnapshot: localSnapshot,
        hasLocalState: hasLocalState,
      );

      switch (result.action) {
        case PlayerSaveSyncAction.skipped:
        case PlayerSaveSyncAction.noLocalOrCloudSave:
          _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
          break;
        case PlayerSaveSyncAction.synchronized:
          _lastPromptedCloudConflict = null;
          _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
          break;
        case PlayerSaveSyncAction.restoreCloud:
          final remote = result.remoteSave;
          if (remote == null) {
            throw const FormatException('Missing cloud save to restore');
          }
          await _restoreCloudSave(remote);
          _lastPromptedCloudConflict = null;
          _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
          break;
        case PlayerSaveSyncAction.conflict:
          final remote = result.remoteSave;
          if (remote == null) {
            throw const FormatException('Missing cloud save conflict data');
          }
          _setCloudSaveStatus(PlayerSaveCloudStatus.conflict);
          await _showCloudSaveConflict(remote, localSnapshot);
          break;
      }
    } catch (error, stackTrace) {
      debugPrint('[SAVE SYNC] $error');
      debugPrintStack(stackTrace: stackTrace);
      _setCloudSaveStatus(
        _isNetworkError(error)
            ? PlayerSaveCloudStatus.offline
            : PlayerSaveCloudStatus.error,
      );
    } finally {
      _lastCloudSaveSyncAt = DateTime.now();
      _cloudSaveSyncing = false;
      if (mounted) _syncEngine();
      if (_cloudSaveSyncPending && mounted && _active) {
        _cloudSaveSyncPending = false;
        unawaited(_syncCloudSave(force: true));
      }
    }
  }

  Future<void> _showCloudSaveConflict(
    RemotePlayerSave remote,
    PlayerSaveSnapshot localSnapshot, {
    bool force = false,
  }) async {
    final coordinator = _cloudSaveCoordinator;
    if (!mounted || coordinator == null || _cloudConflictDialogOpen) return;
    final conflictUserId = coordinator.linkedUserId;
    if (conflictUserId == null) return;
    final conflictKey =
        '${coordinator.linkedUserId}:'
        '${remote.revision}:'
        '${PlayerSaveSyncCoordinator.fingerprint(localSnapshot)}';
    if (!force && conflictKey == _lastPromptedCloudConflict) return;
    _lastPromptedCloudConflict = conflictKey;
    _cloudConflictDialogOpen = true;
    _syncEngine();
    String? choice;
    try {
      choice = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => BounceAlertDialog(
          title: Text(
            _text('Choose a saved game', 'Elige una partida'),
            textAlign: TextAlign.center,
          ),
          content: Text(
            _text(
              'This device and your Google account both have game progress. Choose which save to keep. The other save will be replaced only after you confirm.',
              'Este dispositivo y tu cuenta de Google tienen progreso. Elige qué partida conservar. La otra se reemplazará únicamente después de que confirmes.',
            ),
            textAlign: TextAlign.center,
          ),
          actions: [
            WoodPlaqueDialogButton(
              label: _text('Keep this device', 'Conservar este dispositivo'),
              onPressed: () => Navigator.pop(context, 'local'),
            ),
            WoodPlaqueDialogButton(
              label: _text('Use cloud save', 'Usar partida de la nube'),
              onPressed: () => Navigator.pop(context, 'cloud'),
            ),
            WoodPlaqueDialogButton(
              label: _text('Decide later', 'Decidir después'),
              onPressed: () => Navigator.pop(context, 'later'),
            ),
          ],
        ),
      );
    } finally {
      _cloudConflictDialogOpen = false;
    }

    if (!mounted || coordinator.linkedUserId != conflictUserId) return;
    if (choice == null || choice == 'later') return;
    if (choice == 'cloud') {
      await _restoreCloudSave(remote);
      _lastPromptedCloudConflict = null;
      _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
      return;
    }

    try {
      final currentLocalSave = await _captureLocalPlayerSave();
      if (!mounted || coordinator.linkedUserId != conflictUserId) return;
      final result = await coordinator.keepLocalSave(
        localSnapshot: currentLocalSave,
        expectedCloudRevision: remote.revision,
      );
      if (result.action == PlayerSaveSyncAction.synchronized) {
        _lastPromptedCloudConflict = null;
        _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
      } else if (result.action == PlayerSaveSyncAction.conflict &&
          result.remoteSave != null) {
        _setCloudSaveStatus(PlayerSaveCloudStatus.conflict);
        await _showCloudSaveConflict(
          result.remoteSave!,
          currentLocalSave,
          force: true,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[SAVE SYNC][KEEP LOCAL] $error');
      debugPrintStack(stackTrace: stackTrace);
      _setCloudSaveStatus(
        _isNetworkError(error)
            ? PlayerSaveCloudStatus.offline
            : PlayerSaveCloudStatus.error,
      );
    }
  }

  Future<void> _restoreCloudSave(RemotePlayerSave remote) async {
    final store = _store;
    final currentGame = _game;
    final coordinator = _cloudSaveCoordinator;
    if (!mounted ||
        store == null ||
        currentGame == null ||
        coordinator == null) {
      return;
    }

    final restoringUserId = coordinator.linkedUserId;
    if (restoringUserId == null) return;
    final repository = HomeLayoutRepository(store.directory);
    final previousProgress = currentGame.progress;
    Map<String, dynamic>? previousHomeState;
    FactoryGame? restoredGame;
    var homeWasReplaced = false;
    var localProgressWasReplaced = false;
    var installed = false;
    _restoringCloudSave = true;
    _syncEngine();
    try {
      previousHomeState = await repository.exportCloudState();
      if (coordinator.linkedUserId != restoringUserId) {
        throw StateError('The active Google account changed during restore');
      }
      final restoredProgress = remote.snapshot.restoreProgress();
      final newGame = FactoryGame(restoredProgress, onEconomyChanged: _refresh)
        ..pauseEngine();
      restoredGame = newGame;
      await repository.restoreCloudState(
        remote.snapshot.homeState,
        unlockedArtworkIds: restoredProgress.communityUnlockedArtworkIds,
        unlockedLocalObjectAssetIds: newGame.home.unlockedHomeObjectAssetIds,
      );
      homeWasReplaced = true;
      if (coordinator.linkedUserId != restoringUserId) {
        throw StateError('The active Google account changed during restore');
      }
      final selectedLayoutId = await repository.loadSelectedLayoutId();
      final layouts = await repository.loadLayouts(
        unlockedArtworkIds: restoredProgress.communityUnlockedArtworkIds,
        unlockedLocalObjectAssetIds: newGame.home.unlockedHomeObjectAssetIds,
      );
      final selectedLayout = layouts.firstWhere(
        (layout) => layout.id == selectedLayoutId,
      );
      if (!mounted) throw StateError('The game screen was closed');

      if (coordinator.linkedUserId != restoringUserId) {
        throw StateError('The active Google account changed during restore');
      }
      await store.save(restoredProgress);
      localProgressWasReplaced = true;
      if (!mounted || coordinator.linkedUserId != restoringUserId) {
        throw StateError('The active Google account changed during restore');
      }
      setState(() {
        _install(newGame);
        _homeEnvironmentAsset = selectedLayout.groundAsset;
        _saveFailed = false;
      });
      installed = true;
      if (restoredProgress.language case final String language) {
        widget.onLanguage(language);
      }
      widget.onAppearance(restoredProgress.appearance);
      try {
        await coordinator.markCloudSaveRestored(remote);
      } catch (error, stackTrace) {
        debugPrint('[SAVE SYNC][RESTORE METADATA] $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      unawaited(_syncCommunityPets(refresh: true));
    } catch (error, stackTrace) {
      final rollbackHomeState = previousHomeState;
      if (!installed && homeWasReplaced && rollbackHomeState != null) {
        try {
          await repository.restoreCloudState(
            rollbackHomeState,
            unlockedArtworkIds: previousProgress.communityUnlockedArtworkIds,
            unlockedLocalObjectAssetIds:
                currentGame.home.unlockedHomeObjectAssetIds,
          );
        } catch (rollbackError, rollbackStackTrace) {
          debugPrint('[SAVE SYNC][HOME ROLLBACK] $rollbackError');
          debugPrintStack(stackTrace: rollbackStackTrace);
        }
      }
      if (!installed && localProgressWasReplaced) {
        try {
          await store.save(previousProgress);
        } catch (rollbackError, rollbackStackTrace) {
          debugPrint('[SAVE SYNC][PROGRESS ROLLBACK] $rollbackError');
          debugPrintStack(stackTrace: rollbackStackTrace);
        }
      }
      if (!installed) restoredGame?.disposeArrivalClock();
      debugPrint('[SAVE SYNC][RESTORE] $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } finally {
      _restoringCloudSave = false;
      _syncEngine();
    }
  }

  bool _isNetworkError(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is HandshakeException ||
        error is HttpException) {
      return true;
    }
    final message = error.toString().toLowerCase();
    return message.contains('socketexception') ||
        message.contains('failed host lookup') ||
        message.contains('network is unreachable') ||
        message.contains('connection refused') ||
        message.contains('timed out') ||
        message.contains('failed to fetch');
  }

  void _buy(Upgrade upgrade) {
    if (!_resetting && _game?.buy(upgrade) == true) unawaited(_save());
  }

  void _startLaboratoryAutomation() {
    if (!DevelopmentProfile.isLaboratory) return;
    _laboratoryAutomationTimer?.cancel();
    _laboratoryAutomationTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _runLaboratoryAutomation(),
    );
  }

  void _toggleLaboratoryAutomation() {
    if (!DevelopmentProfile.isLaboratory || _resetting) return;
    final enabled = !_laboratoryAutomationEnabled;
    setState(() => _laboratoryAutomationEnabled = enabled);
    if (!enabled) {
      _laboratoryAutomationPurchases = 0;
      unawaited(_save());
    }
  }

  void _toggleLaboratoryAutoBoosts() {
    if (!DevelopmentProfile.isLaboratory || _resetting) return;
    final enabled = !_laboratoryAutoBoostsEnabled;
    setState(() => _laboratoryAutoBoostsEnabled = enabled);
    if (enabled) _claimLaboratoryBoostIfAvailable();
  }

  void _claimLaboratoryBoostIfAvailable() {
    if (!DevelopmentProfile.isLaboratory ||
        !_laboratoryAutoBoostsEnabled ||
        _laboratoryClaimingBoost ||
        !_active ||
        !_routeVisible ||
        _drawerOpen ||
        _resetting) {
      return;
    }
    final game = _game;
    final offer = game?.boosts.offer;
    if (game == null || offer == null) return;

    _laboratoryClaimingBoost = true;
    try {
      game.claimBoost(offer);
      unawaited(_save());
    } finally {
      _laboratoryClaimingBoost = false;
    }
  }

  void _runLaboratoryAutomation() {
    final game = _game;
    if (!DevelopmentProfile.isLaboratory ||
        !_active ||
        !_routeVisible ||
        _drawerOpen ||
        _resetting ||
        game == null) {
      return;
    }

    _claimLaboratoryBoostIfAvailable();
    if (!_laboratoryAutomationEnabled) return;

    final progress = game.progress;
    final actions = <({BigInt cost, int order, int Function() execute})>[];
    void add(BigInt cost, int Function() execute) =>
        actions.add((cost: cost, order: actions.length, execute: execute));

    for (final stand in progress.fruitStands) {
      if (progress.canBuy(Upgrade.ball, stand: stand)) {
        add(
          progress.price(Upgrade.ball, stand: stand),
          () => game.buyBalls(stand: stand, maximum: 10),
        );
      }
    }

    for (final floor in progress.catalog.floors.take(progress.arenaLevel)) {
      if (progress.canUpgradeArrival(floor)) {
        add(
          progress.arrivalUpgradePrice(floor),
          () =>
              _applyMarketUpgrade(
                floor,
                progress.upgradeArrival,
                persist: false,
              )
              ? 1
              : 0,
        );
      }
      if (progress.canUpgradeTruckArrival(floor)) {
        add(
          progress.truckArrivalUpgradePrice(floor),
          () =>
              _applyMarketUpgrade(
                floor,
                progress.upgradeTruckArrival,
                persist: false,
              )
              ? 1
              : 0,
        );
      }
      if (progress.canUpgradeShipArrival(floor)) {
        add(
          progress.shipArrivalUpgradePrice(floor),
          () =>
              _applyMarketUpgrade(
                floor,
                progress.upgradeShipArrival,
                persist: false,
              )
              ? 1
              : 0,
        );
      }
      for (final kind in MarketOrderKind.values.skip(3)) {
        if (progress.canUpgradeExtra(floor, kind)) {
          add(
            progress.extraPrice(floor, kind),
            () =>
                _applyMarketUpgrade(
                  floor,
                  (target) => progress.upgradeExtra(target, kind),
                  persist: false,
                )
                ? 1
                : 0,
          );
        }
      }
    }

    if (actions.isEmpty) return;
    actions.sort((a, b) {
      final cost = a.cost.compareTo(b.cost);
      return cost == 0 ? a.order.compareTo(b.order) : cost;
    });
    final bought = actions.first.execute();
    if (bought <= 0) return;
    _laboratoryAutomationPurchases += bought;
    if (_laboratoryAutomationPurchases >= 100) {
      _laboratoryAutomationPurchases = 0;
      unawaited(_save());
    }
  }

  Future<void> _reset({
    bool freshLaboratory = false,
    bool unlockedLaboratory = false,
  }) async {
    if ((freshLaboratory || unlockedLaboratory) &&
        !DevelopmentProfile.isLaboratory) {
      return;
    }
    if (_game == null || _resetting) return;
    if (!DevelopmentProfile.isLaboratory && _hasCommunityWork) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(
          freshLaboratory
              ? _text(
                  'Restart the laboratory from zero?',
                  '¿Reiniciar el laboratorio desde cero?',
                )
              : unlockedLaboratory
              ? _text(
                  'Load the unlocked laboratory profile?',
                  '¿Cargar el perfil de laboratorio desbloqueado?',
                )
              : _text('Reset progress?', '¿Reiniciar la partida?'),
          textAlign: TextAlign.center,
        ),
        content: Text(
          freshLaboratory
              ? _text(
                  'The laboratory will start like a new game: first fruit, one ball, no gold or upgrades. Automatic purchases will be enabled. Your normal game will not change.',
                  'El laboratorio comenzará como una partida nueva: primera fruta, una bola, sin oro ni mejoras. Las compras automáticas estarán activadas. Tu partida normal no cambiará.',
                )
              : unlockedLaboratory
              ? _text(
                  'Unlocks all fruit and pets, gives 10 million gold, and assigns descending pet levels by catalog order. Each fruit starts with one ball and automatic purchases are enabled. Only the laboratory save changes.',
                  'Desbloquea todas las frutas y mascotas, agrega 10 millones de oro y asigna niveles descendentes a las mascotas según el orden del catálogo. Cada fruta comienza con una bola y las compras automáticas quedan activadas. Solo cambia el guardado del laboratorio.',
                )
              : _text(
                  'Your gold, upgrades, balls, pigments and album will be erased. Community pet assignments remain linked to your account.',
                  'Se borrarán el oro, las mejoras, las bolas, los pigmentos y el álbum. Las mascotas asignadas a construcciones seguirán vinculadas a tu cuenta.',
                ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, false),
            label: _text('Cancel', 'Cancelar'),
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, true),
            label: freshLaboratory
                ? _text('Start from zero', 'Empezar desde cero')
                : unlockedLaboratory
                ? _text('Load profile', 'Cargar perfil')
                : _text('Reset', 'Reiniciar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = _game!;
    final fresh =
        (freshLaboratory
              ? DevelopmentProfile.createFreshLaboratoryProgress(
                  balance: previous.progress.balance,
                )
              : unlockedLaboratory
              ? DevelopmentProfile.createUnlockedLaboratoryProgress(
                  balance: previous.progress.balance,
                )
              : Progress(balance: previous.progress.balance))
          ..language = previous.progress.language
          ..appearance = previous.progress.appearance;
    if (DevelopmentProfile.isLaboratory) {
      fresh.communityUnlockedArtworkIds.addAll(
        previous.progress.communityUnlockedArtworkIds,
      );
      fresh.communityPetStateUserId = previous.progress.communityPetStateUserId;
      fresh.communityPetAssignments = [
        for (final assignment in previous.progress.communityPetAssignments)
          Map<String, dynamic>.from(assignment),
      ];
    }
    var committed = false;
    setState(() => _resetting = true);
    previous.pauseEngine();
    try {
      await _store!.save(fresh);
      committed = true;
      if (!mounted) return;
      final game = FactoryGame(fresh, onEconomyChanged: _refresh)
        ..pauseEngine();
      setState(() {
        _install(game);
        _saveFailed = false;
        if (freshLaboratory || unlockedLaboratory) {
          _laboratoryAutomationEnabled = true;
          _laboratoryAutomationPurchases = 0;
        }
      });
      ScaffoldMessenger.of(context).clearSnackBars();
      // Both slots must contain the new run so backup recovery cannot revive it.
      await _store!.save(fresh);
    } catch (error, stack) {
      debugPrint('Reset failed: $error\n$stack');
      if (mounted) {
        if (committed) setState(() => _saveFailed = true);
        WoodPlaqueSnackBar.show(
          context,
          committed
              ? _text(
                  'Reset completed. The backup could not be saved.',
                  'Partida reiniciada. No se pudo guardar el respaldo.',
                )
              : _text(
                  'Could not reset progress.',
                  'No se pudo reiniciar la partida.',
                ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _resetting = false);
        _syncEngine();
        if (committed) _scheduleCloudSaveSync();
        _scheduleCompletion();
        _schedulePetCelebration();
        _scheduleHomeObjectCelebration();
        _communityCompletionAvailable();
        unawaited(_syncCommunityPets(refresh: true));
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active == _active) return;
    setState(() => _active = active);
    _syncEngine();
    if (active) {
      _scheduleCompletion();
      _schedulePetCelebration();
      _scheduleHomeObjectCelebration();
      _communityCompletionAvailable();
      unawaited(_syncCommunityPets(refresh: true));
      unawaited(_syncCloudSave(force: true));
    } else {
      unawaited(_save().then((_) => _syncCloudSave(force: true)));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkPromptTimer?.cancel();
    _game?.home.unlockedPets.removeListener(_petUnlockCountChanged);
    _game?.home.unlockedHomeObjects.removeListener(
      _homeObjectUnlockCountChanged,
    );
    _communityInventory?.workingPetIds.removeListener(
      _communityPetStateChanged,
    );
    _communityInventory?.completionEvents.removeListener(
      _communityCompletionAvailable,
    );
    _communityInventory?.dispose();
    _autosave?.cancel();
    _laboratoryAutomationTimer?.cancel();
    _cloudSaveTimer?.cancel();
    _cloudSavePollTimer?.cancel();
    unawaited(_cloudSaveAuthSubscription?.cancel());
    _cloudSaveStatus.dispose();
    _tabs.dispose();
    _game?.disposeArrivalClock();
    unawaited(_save());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return FactoryGrass(
      backgroundAsset: _chromeBackgroundAsset,
      child: Scaffold(
        onDrawerChanged: (open) {
          setState(() => _drawerOpen = open);
          _scheduleCompletion();
          _schedulePetCelebration();
          _scheduleHomeObjectCelebration();
          _communityCompletionAvailable();
        },
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: factoryPlaqueText,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          leadingWidth: 56,
          leading: Builder(
            builder: (context) => WoodPlaqueButton(
              size: WoodPlaqueSize.medium,
              variant: WoodPlaqueConfig.buildingMenuButton,
              tooltip: _text('Open menu', 'Abrir menú'),
              onPressed: () => Scaffold.of(context).openDrawer(),
              child: const Icon(
                Icons.menu_rounded,
                color: factoryPlaqueText,
                size: 25,
              ),
            ),
          ),
          titleSpacing: 0,
          title: game == null ? null : _factoryHud(game),
          actions: [
            if (DevelopmentProfile.isLaboratory && game != null)
              IconButton(
                key: const ValueKey('laboratory-automation-toggle'),
                tooltip: _laboratoryAutomationEnabled
                    ? _text(
                        'Pause automatic purchases',
                        'Pausar compras automáticas',
                      )
                    : _text(
                        'Resume automatic purchases',
                        'Reanudar compras automáticas',
                      ),
                onPressed: _resetting ? null : _toggleLaboratoryAutomation,
                icon: Icon(
                  _laboratoryAutomationEnabled
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill,
                  color: _laboratoryAutomationEnabled
                      ? FactoryPalette.purchaseGlow
                      : FactoryPalette.plaqueMuted,
                ),
              ),
            if (DevelopmentProfile.isLaboratory && game != null)
              IconButton(
                key: const ValueKey('laboratory-auto-boosts-toggle'),
                tooltip: _laboratoryAutoBoostsEnabled
                    ? _text(
                        'Disable automatic boosts',
                        'Desactivar boosts automáticos',
                      )
                    : _text(
                        'Activate boosts automatically',
                        'Activar boosts automáticamente',
                      ),
                onPressed: _resetting ? null : _toggleLaboratoryAutoBoosts,
                icon: Icon(
                  _laboratoryAutoBoostsEnabled
                      ? Icons.flash_on_rounded
                      : Icons.flash_off_rounded,
                  color: _laboratoryAutoBoostsEnabled
                      ? FactoryPalette.purchaseGlow
                      : FactoryPalette.plaqueMuted,
                ),
              ),
          ],
        ),
        bottomNavigationBar: game == null ? null : _gameBottomNavigationBar(),
        drawer: Drawer(
          clipBehavior: Clip.antiAlias,
          child: FactoryGrass(
            backgroundAsset: _chromeBackgroundAsset,
            shaded: true,
            child: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        _drawerOption(
                          _text('Profile', 'Perfil'),
                          Icons.person_outline,
                          () {
                            Navigator.pop(context);
                            _showProfile();
                          },
                        ),
                        _drawerHeading(_text('Appearance', 'Apariencia')),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final appearance in Appearance.values)
                              _drawerSquare(
                                switch (appearance) {
                                  Appearance.system => _text(
                                    'System',
                                    'Sistema',
                                  ),
                                  Appearance.light => _text('Light', 'Claro'),
                                  Appearance.dark => _text('Dark', 'Oscuro'),
                                },
                                Icon(
                                  switch (appearance) {
                                    Appearance.system =>
                                      Icons.settings_brightness,
                                    Appearance.light => Icons.light_mode,
                                    Appearance.dark => Icons.dark_mode,
                                  },
                                  color: factoryPlaqueText,
                                  size: 25,
                                ),
                                game?.progress.appearance == appearance,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        setState(
                                          () => game.progress.appearance =
                                              appearance,
                                        );
                                        widget.onAppearance(appearance);
                                        unawaited(_save());
                                      },
                              ),
                          ],
                        ),
                        _drawerHeading(_text('Language', 'Idioma')),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final language in ['en', 'es'])
                              _drawerSquare(
                                language == 'es' ? 'Español' : 'English',
                                Text(
                                  language == 'es' ? '🇲🇽' : '🇺🇸',
                                  style: const TextStyle(fontSize: 25),
                                ),
                                Localizations.localeOf(context).languageCode ==
                                    language,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        game.progress.language = language;
                                        widget.onLanguage(language);
                                        unawaited(_save());
                                      },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _drawerHeading(_text('Actions', 'Acciones')),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (DevelopmentProfile.isLaboratory) ...[
                              _drawerSquare(
                                _text(
                                  'Restart laboratory from zero',
                                  'Reiniciar laboratorio desde cero',
                                ),
                                const Icon(
                                  Icons.restart_alt,
                                  color: factoryPlaqueText,
                                ),
                                null,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        unawaited(
                                          _reset(freshLaboratory: true),
                                        );
                                      },
                              ),
                              _drawerSquare(
                                _text(
                                  'Load unlocked laboratory profile',
                                  'Cargar perfil de laboratorio desbloqueado',
                                ),
                                const Icon(
                                  Icons.auto_awesome,
                                  color: factoryPlaqueText,
                                ),
                                null,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        unawaited(
                                          _reset(unlockedLaboratory: true),
                                        );
                                      },
                              ),
                              _drawerSquare(
                                _text(
                                  'Celebration previews',
                                  'Vista previa de felicitaciones',
                                ),
                                const Icon(
                                  Icons.slideshow_rounded,
                                  color: factoryPlaqueText,
                                ),
                                null,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const LaboratoryPreviewsScreen(),
                                          ),
                                        );
                                      },
                              ),
                              _drawerSquare(
                                _text(
                                  'Scenario editor',
                                  'Editor de escenarios',
                                ),
                                const Icon(
                                  Icons.landscape_outlined,
                                  color: factoryPlaqueText,
                                ),
                                null,
                                game == null
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const ScenarioEditorScreen(),
                                          ),
                                        );
                                      },
                              ),
                              _drawerSquare(
                                _text('Game settings', 'Ajustes'),
                                const Icon(
                                  Icons.tune,
                                  color: factoryPlaqueText,
                                ),
                                null,
                                game == null || _resetting
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        unawaited(_editBalance(game));
                                      },
                              ),
                            ],
                            _drawerSquare(
                              _text('Sign out', 'Cerrar sesión'),
                              const Icon(
                                Icons.logout,
                                color: factoryPlaqueText,
                              ),
                              null,
                              _signingOut ||
                                      _communitySignedOut ||
                                      _hasCommunityWork
                                  ? null
                                  : () {
                                      Navigator.pop(context);
                                      unawaited(_signOut());
                                    },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: game == null
              ? _tabFrame(context, _loading())
              : LayoutBuilder(
                  builder: (context, bounds) {
                    game.home.area = HomeSimulation.corralArea(bounds.biggest);
                    return TabBarView(
                      controller: _tabs,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _KeepAliveGame(child: _play(context, game)),
                        FactoryHome(
                          game.progress,
                          floor: homeFloorById(_selectedHomeFloorId),
                          simulation: game.home,
                          workingCommunityPetIds:
                              _communityInventory!.workingPetIds,
                          key: ObjectKey(game),
                          pageAnimation: _tabs.animation,
                          active: _active && _routeVisible && !_drawerOpen,
                        ),
                        ScenarioEditorScreen.home(
                          key: ObjectKey(game),
                          profileDirectory: _store!.directory,
                          homeSimulation: game.home,
                          workingCommunityPetIds:
                              _communityInventory!.workingPetIds,
                          active:
                              _active &&
                              _routeVisible &&
                              !_drawerOpen &&
                              _selectedTab == _GameTab.home,
                          unlockedArtworkIds: Set<String>.of(
                            game.progress.communityUnlockedArtworkIds,
                          ),
                          onHomeEnvironmentChanged: _homeEnvironmentChanged,
                          onHomeProgressChanged: () => unawaited(_save()),
                        ),
                        _communitySignedOut
                            ? Center(
                                child: FilledButton(
                                  onPressed: _signingOut
                                      ? null
                                      : () => setState(
                                          () => _communitySignedOut = false,
                                        ),
                                  child: Text(
                                    _text(
                                      'Connect to Community',
                                      'Conectar a Comunidad',
                                    ),
                                  ),
                                ),
                              )
                            : CommunityScreen(
                                key: ObjectKey(game),
                                tabs: _tabs,
                                inventory: _communityInventory!,
                              ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _tabFrame(BuildContext context, Widget child) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.orientationOf(context) == Orientation.landscape
            ? 800
            : 520,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: child,
      ),
    ),
  );

  Widget _loading() {
    if (!_loadFailed) return const CircularProgressIndicator();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _text('Could not load your game.', 'No se pudo abrir la partida.'),
        ),
        TextButton(
          onPressed: () {
            setState(() => _loadFailed = false);
            unawaited(_load());
          },
          child: Text(_text('Retry', 'Reintentar')),
        ),
      ],
    );
  }

  Future<void> _showHomeFloorSelector() async {
    final floor = await showDialog<HomeFloorDefinition>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        title: Text(_text('Select floor', 'Selecciona un piso')),
        maxWidth: 360,
        scrollable: true,
        content: Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final option in homeFloorDefinitions)
              _homeFloorSelectorOption(dialogContext, option),
          ],
        ),
      ),
    );
    if (!mounted || floor == null || floor.id == _selectedHomeFloorId) return;
    final floorBackgrounds = <Future<void>>[
      precacheImage(AssetImage(floor.groundAsset), context),
      precacheImage(AssetImage(floor.fenceAsset), context),
    ];
    await Future.wait(floorBackgrounds);
    if (!mounted) return;
    setState(() => _selectedHomeFloorId = floor.id);
  }

  Widget _homeFloorSelectorOption(
    BuildContext dialogContext,
    HomeFloorDefinition floor,
  ) {
    const side = 106.0;
    final selected = floor.id == _selectedHomeFloorId;

    return Tooltip(
      message: floor.title(_spanish),
      child: SizedBox.square(
        dimension: side,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('home-floor-option-${floor.id}'),
            onTap: () => Navigator.pop(dialogContext, floor),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                FruitEmblem(
                  fruit: Image.asset(
                    floor.previewAsset,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                  ),
                  plaque: Text(floor.name(_spanish)),
                  showCaptionBelowCircle: true,
                ),
                if (selected)
                  const Positioned(
                    top: 0,
                    right: 0,
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: factoryPlaqueText,
                      size: 19,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _factoryHud(FactoryGame game) {
    final floor = game.displayedFloor;
    final selectedHomeFloor = homeFloorById(_selectedHomeFloorId);
    final number = formatWholeNumber(
      game.progress.catalog.floors.indexOf(floor) + 1,
    );
    return FactoryHud(
      floorTitle: _selectedTab == _GameTab.pets
          ? selectedHomeFloor.title(_spanish)
          : _text(
              'Floor $number: ${floor.name(false)}',
              'Piso $number: ${floor.name(true)}',
            ),
      gold: formatCoins(game.progress.coins),
      incomeRate: formatCompactMoney(game.wholeCoinsPerSecond),
      onFloorPressed: _selectedTab == _GameTab.pets
          ? _showHomeFloorSelector
          : null,
    );
  }

  Widget _play(BuildContext context, FactoryGame game) {
    final progress = game.progress;
    final floor = game.displayedFloor;
    final floorIndex = progress.catalog.floors.indexOf(floor);
    final orders = game.displayedCustomers;
    game.visualTheme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, viewport) {
        final contentWidth = math.min(viewport.maxWidth, 520.0);
        return Center(
          child: SizedBox(
            width: contentWidth,
            child: Column(
              children: [
                if (floor.backgroundAsset != null &&
                    floor.entranceAspectRatio != null)
                  _entrance(game, floor, contentWidth),
                Expanded(
                  child: SingleChildScrollView(
                    key: const PageStorageKey('play-scroll'),
                    child: Column(
                      children: [
                        if (progress.arenaLevel > 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: _text(
                                  'Previous floor',
                                  'Piso anterior',
                                ),
                                onPressed: floorIndex > 0
                                    ? () => game.selectFloor(
                                        progress.catalog.floors[floorIndex - 1],
                                      )
                                    : null,
                                icon: const Icon(Icons.chevron_left),
                              ),
                              IconButton(
                                tooltip: _text('Next floor', 'Piso siguiente'),
                                onPressed: floorIndex + 1 < progress.arenaLevel
                                    ? () => game.selectFloor(
                                        progress.catalog.floors[floorIndex + 1],
                                      )
                                    : null,
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: LayoutBuilder(
                            builder: (context, bounds) => _customerQueue(
                              game,
                              orders,
                              bounds.maxWidth,
                              customerCapacity: progress.queueCapacity(floor),
                              floor: floor,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _marketTiles(game, floor, lockedOnly: true),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: BancalLayout.scrollHeight(
                            contentWidth,
                            floor.columnCount,
                            game.displayedArenas.length,
                          ),
                          child: _standBeds(game),
                        ),
                        if (_saveFailed)
                          TextButton(
                            onPressed: () => unawaited(_save()),
                            child: Text(
                              _text(
                                'Save failed · Retry',
                                'Error al guardar · Reintentar',
                              ),
                            ),
                          ),

                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _entrance(FactoryGame game, FloorDefinition floor, double width) {
    final ratio = floor.entranceAspectRatio!;
    return SizedBox(
      key: const ValueKey('fixed-entrance'),
      width: width,
      height: width / ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            floor.backgroundAsset!,
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.none,
            excludeFromSemantics: true,
          ),
          BoostBanner(
            manager: game.boosts,
            spanish: _spanish,
            onClaim: (kind) {
              game.claimBoost(kind);
              unawaited(_save());
            },
            onDismiss: game.dismissBoost,
          ),
        ],
      ),
    );
  }

  Widget _customerQueue(
    FactoryGame game,
    List<CustomerOrder> orders,
    double width, {
    required int customerCapacity,
    required FloorDefinition floor,
  }) {
    const columns = 5;
    final kinds = MarketOrderKind.values
        .where((k) => game.progress.marketUnlocked(floor, k))
        .toList()
        .reversed
        .toList();
    final rows = kinds.length;
    final positions = <int, CustomerOrder>{};
    for (final (row, kind) in kinds.indexed) {
      for (final (index, order)
          in orders.where((o) => o.kind == kind).take(4).indexed) {
        positions[row * columns + index] = order;
      }
    }
    final slotWidth = math.min(74.0, (width / columns).floorToDouble());
    final slotHeight = slotWidth;
    const rowGap = 4.0;
    final markerSize = math.max(0.0, math.min(slotWidth, slotHeight) - 4);
    final colors = Theme.of(context).colorScheme;

    Widget place(int slot, Widget child, {Key? key}) => Positioned(
      key: key,
      left: (slot % columns) * slotWidth,
      top: (slot ~/ columns) * (slotHeight + rowGap),
      width: slotWidth,
      height: slotHeight,
      child: Semantics(sortKey: OrdinalSortKey(slot.toDouble()), child: child),
    );

    return Center(
      child: SizedBox(
        key: const ValueKey('customer-queue-space'),
        width: slotWidth * columns,
        height: slotHeight * rows + rowGap * (rows - 1),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var slot = 0; slot < rows * columns; slot++)
              if (slot % columns < 4)
                place(
                  slot,
                  Center(
                    child: SizedBox.square(
                      dimension: markerSize,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.onSurface.withValues(alpha: .07),
                          border: Border.all(
                            color: colors.onSurface.withValues(alpha: .24),
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  key: ValueKey('market-slot-$slot'),
                ),
            for (final (row, kind) in kinds.indexed)
              place(
                row * columns + 4,
                _marketTiles(game, floor, onlyKind: kind),
              ),
            for (final entry in positions.entries)
              place(
                entry.key,
                ValueListenableBuilder<int>(
                  valueListenable: game.arrivalClock,
                  builder: (context, value, child) {
                    return CustomerArrival(
                      order: entry.value,
                      spanish: _spanish,
                      onExpress: () {
                        game.claimExpress(entry.value);
                        unawaited(_save());
                      },
                    );
                  },
                ),
                key: ObjectKey(entry.value),
              ),
          ],
        ),
      ),
    );
  }

  Widget _marketTiles(
    FactoryGame game,
    FloorDefinition floor, {
    MarketOrderKind? onlyKind,
    bool lockedOnly = false,
  }) => MarketUpgrades(
    game.progress,
    floor: floor,
    arrivalClock: game.arrivalClock,
    arrivalProgress: game.arrivalProgress,
    onlyKind: onlyKind,
    lockedOnly: lockedOnly,
    onSpeedUpCustomers: _marketUpgrade(floor, game.progress.upgradeArrival),
    onSpeedUpTrucks: _marketUpgrade(floor, game.progress.upgradeTruckArrival),
    onSpeedUpShips: _marketUpgrade(floor, game.progress.upgradeShipArrival),
    onExtra: (kind) =>
        _marketUpgrade(floor, (f) => game.progress.upgradeExtra(f, kind)),
  );

  VoidCallback? _marketUpgrade(
    FloorDefinition floor,
    bool Function(FloorDefinition) buy,
  ) => _resetting ? null : () => _applyMarketUpgrade(floor, buy);

  bool _applyMarketUpgrade(
    FloorDefinition floor,
    bool Function(FloorDefinition) buy, {
    bool persist = true,
  }) {
    final game = _game;
    if (_resetting || game == null) return false;
    final previous = {
      for (final kind in MarketOrderKind.values.skip(3))
        kind: game.progress.marketUnlocked(floor, kind),
    };
    final hadTrucks = game.progress.truckArrivalUnlocked(floor);
    final hadShips = game.progress.shipArrivalUnlocked(floor);
    if (!buy(floor)) return false;
    for (final entry in previous.entries) {
      if (!entry.value && game.progress.marketUnlocked(floor, entry.key)) {
        game.prepareFirstArrival(floor, entry.key);
      }
    }
    if (!hadTrucks && game.progress.truckArrivalUnlocked(floor)) {
      game.prepareFirstArrival(floor, MarketOrderKind.truck);
    }
    if (!hadShips && game.progress.shipArrivalUnlocked(floor)) {
      game.prepareFirstArrival(floor, MarketOrderKind.ship);
    }
    if (mounted) setState(() {});
    if (persist) unawaited(_save());
    return true;
  }

  Widget _drawerHeading(String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Center(
      child: WoodPlaque(
        size: WoodPlaqueSize.medium,
        variant: WoodPlaqueConfig.buildingHeader,
        child: WoodPlaqueText.content(
          type: WoodPlaqueTextType.primaryTitle,
          text: label,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: factoryPlaqueText),
        ),
      ),
    ),
  );

  Widget _gameBottomNavigationBar() => FactoryGrass(
    backgroundAsset: _chromeBackgroundAsset,
    child: SafeArea(
      top: false,
      child: Container(
        height: 62,
        decoration: BoxDecoration(
          color: Colors.transparent,
          border: Border(
            top: BorderSide(
              color: FactoryPalette.woodShadow.withValues(alpha: .55),
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _drawerSquare(
              _text('Building', 'Edificio'),
              const Icon(
                Icons.storefront_rounded,
                color: factoryPlaqueText,
                size: 25,
              ),
              _selectedTab == _GameTab.building,
              () => _tabs.animateTo(_GameTab.building.index),
            ),
            _drawerSquare(
              _text('Pets', 'Mascotas'),
              const Icon(
                Icons.pets_rounded,
                color: factoryPlaqueText,
                size: 25,
              ),
              _selectedTab == _GameTab.pets,
              () => _tabs.animateTo(_GameTab.pets.index),
            ),
            _drawerSquare(
              'Home',
              const Icon(
                Icons.home_rounded,
                color: factoryPlaqueText,
                size: 25,
              ),
              _selectedTab == _GameTab.home,
              () => _tabs.animateTo(_GameTab.home.index),
            ),
            _drawerSquare(
              _text('Community', 'Comunidad'),
              const Icon(
                Icons.groups_rounded,
                color: factoryPlaqueText,
                size: 25,
              ),
              _selectedTab == _GameTab.community,
              () => _tabs.animateTo(_GameTab.community.index),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _drawerSquare(
    String label,
    Widget icon,
    bool? selected,
    VoidCallback? onTap,
  ) => Padding(
    padding: const EdgeInsets.all(3),
    child: Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        enabled: onTap != null,
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null || selected == false ? .55 : 1,
            child: SizedBox(
              width: 48,
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: selected == true
                      ? [
                          BoxShadow(
                            color: FactoryPalette.purchaseGlow.withValues(
                              alpha: .3,
                            ),
                            blurRadius: 5,
                          ),
                        ]
                      : [],
                ),
                child: WoodPlaque(
                  size: WoodPlaqueSize.medium,
                  variant: WoodPlaqueConfig.buildingMenuButton,
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _signOut() async {
    if (_hasCommunityWork) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(
          _text('Sign out?', '¿Cerrar sesión?'),
          textAlign: TextAlign.center,
        ),
        content: Text(
          _text(
            'Guest accounts cannot be recovered after signing out. Local progress is kept.',
            'Las cuentas invitadas no se pueden recuperar después de cerrar sesión. Se conserva la partida local.',
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, false),
            label: _text('Cancel', 'Cancelar'),
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, true),
            label: _text('Sign out', 'Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _hasCommunityWork) return;
    setState(() {
      _signingOut = true;
      _communitySignedOut = true;
    });
    try {
      await AuthService.ensureSession();
      await SupabaseService.client.auth.signOut();
    } catch (e, stack) {
      debugPrint('[AUTH][SIGNOUT] $e');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        setState(() => _communitySignedOut = false);
        WoodPlaqueSnackBar.show(
          context,
          _text('Sign out failed', 'No se pudo cerrar sesión'),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Widget _drawerOption(String label, IconData icon, VoidCallback? onTap) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Center(
          child: SizedBox(
            width: 210,
            child: Semantics(
              button: true,
              enabled: onTap != null,
              child: GestureDetector(
                onTap: onTap,
                child: Opacity(
                  opacity: onTap == null ? .5 : 1,
                  child: WoodPlaque(
                    size: WoodPlaqueSize.large,
                    variant: WoodPlaqueConfig.buildingHeader,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: factoryPlaqueText, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: factoryPlaqueText),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  bool get _isGoogleLinkedAccount {
    if (!SupabaseService.isReady) return false;
    final user = SupabaseService.client.auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  void _scheduleLinkPrompt({Duration delay = _linkPromptDelay}) {
    if (_linkPromptShown || _linkPromptTimer != null) return;
    if (DevelopmentProfile.isLaboratory) return;
    _linkPromptTimer = Timer(delay, _showLinkPrompt);
  }

  void _showLinkPrompt() {
    _linkPromptTimer = null;
    if (!mounted || _linkPromptShown || _resetting) return;
    if (_isGoogleLinkedAccount) {
      _linkPromptShown = true;
      return;
    }
    // Espera a que termine cualquier celebración u otro diálogo abierto.
    if (!_canShowCompletion) {
      _linkPromptTimer = Timer(const Duration(seconds: 30), _showLinkPrompt);
      return;
    }
    _linkPromptShown = true;
    _completionOpen = true;
    unawaited(_openLinkPrompt());
  }

  Future<void> _openLinkPrompt() async {
    try {
      await LinkProgressDialog.show(context, spanish: _spanish);
    } finally {
      if (mounted) {
        _completionOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
        _scheduleHomeObjectCelebration();
      }
    }
  }

  void _showProfile() {
    showDialog<void>(
      context: context,
      builder: (_) => PlayerProfileDialog(
        signedOut: _communitySignedOut,
        cloudSaveStatus: _cloudSaveStatus,
        onSyncCloudSave: () => unawaited(_syncCloudSave(force: true)),
        cloudSaveEnabled: !DevelopmentProfile.isLaboratory,
        onAuthenticated: () {
          if (mounted) setState(() => _communitySignedOut = false);
        },
      ),
    );
  }

  Widget _standBeds(FactoryGame game) => LayoutBuilder(
    builder: (context, viewport) {
      final visible = game.displayedArenas;
      final layout = BancalLayout(
        viewport.biggest,
        game.displayedFloor,
        visibleCount: visible.length,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: GameWidget(
              key: ObjectKey(game),
              game: game,
              autofocus: false,
            ),
          ),
          if (layout.hasRoom)
            for (final (index, arena) in visible.indexed) ...[
              Positioned.fromRect(
                rect: layout.plotHeader(layout.plotAt(index)),
                child: _standHeader(game, arena.stand),
              ),
              _standTarget(
                game,
                arena.stand,
                layout.plotBounds(layout.plotAt(index)),
              ),
              _standBallBadge(
                arena.stand,
                layout.plotBounds(layout.plotAt(index)),
                FruitEmblem.badgeSizeFor(
                  layout.plotHeader(layout.plotAt(index)).size,
                ),
              ),
            ],
        ],
      );
    },
  );

  Widget _standHeader(FactoryGame game, FruitStand stand) {
    final art = stand.art;
    final progress = game.progress;
    return FruitStandHeader(
      key: ValueKey('fruit-header-${art.id}'),
      art: art,
      price: formatCoins(progress.price(Upgrade.ball, stand: stand)),
      canBuy: !_resetting && progress.canBuy(Upgrade.ball, stand: stand),
      stock: stand.stock,
      paintedCells: progress.paintedCells(art),
      onOpen: () => ArtworkDialog.showStand(context, progress, stand),
    );
  }

  void _buyStandBall(FactoryGame game, FruitStand stand) {
    game.selectStand(stand);
    _buy(Upgrade.ball);
  }

  Widget _standTarget(FactoryGame game, FruitStand stand, Rect bounds) {
    bool canBuy() =>
        mounted &&
        identical(_game, game) &&
        !_resetting &&
        _active &&
        !_drawerOpen &&
        _routeVisible &&
        _selectedTab == _GameTab.building &&
        game.progress.canBuy(Upgrade.ball, stand: stand);
    return Positioned.fromRect(
      rect: bounds,
      child: _HoldToBuy(
        key: ValueKey('buy-ball-${stand.art.id}'),
        enabled: canBuy(),
        canBuy: canBuy,
        buy: () => _buyStandBall(game, stand),
        label: _text(
          '${stand.art.name(false)}, buy ball',
          '${stand.art.name(true)}, comprar bola',
        ),
      ),
    );
  }

  Widget _standBallBadge(FruitStand stand, Rect bounds, Size badgeSize) {
    final count = stand.ballCount;
    return Positioned.fromRect(
      rect: Rect.fromLTWH(
        bounds.right - bounds.width * .06 - badgeSize.width,
        bounds.top - badgeSize.height - 2,
        badgeSize.width,
        badgeSize.height,
      ),
      child: PlotCountBadge(
        value: count,
        label: _text('$count equivalent balls', '$count bolas equivalentes'),
        textKey: ValueKey('stand-ball-count-${stand.art.id}'),
      ),
    );
  }
}

// A normal tap buys once. A continuous hold starts repeating after two seconds.
class _HoldToBuy extends StatefulWidget {
  const _HoldToBuy({
    required this.enabled,
    required this.canBuy,
    required this.buy,
    required this.label,
    super.key,
  });
  final bool enabled;
  final bool Function() canBuy;
  final VoidCallback buy;
  final String label;
  @override
  State<_HoldToBuy> createState() => _HoldToBuyState();
}

class _HoldToBuyState extends State<_HoldToBuy> {
  Timer? _timer;
  bool _repeated = false;
  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _start() {
    _stop();
    _repeated = false;
    if (!widget.canBuy()) return;
    _timer = Timer(const Duration(seconds: 2), () {
      _repeated = true;
      if (!widget.canBuy()) return;
      widget.buy();
      _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
        if (!widget.canBuy()) {
          _stop();
          return;
        }
        widget.buy();
      });
    });
  }

  @override
  void didUpdateWidget(covariant _HoldToBuy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.enabled,
    label: widget.label,
    onTap: widget.enabled ? widget.buy : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: (_) => _start(),
      onTapUp: (_) => _stop(),
      onTapCancel: _stop,
      onTap: () {
        if (!_repeated && widget.canBuy()) widget.buy();
      },
      child: ColoredBox(
        color: widget.enabled ? Colors.transparent : const Color(0x20000000),
        child: const SizedBox.expand(),
      ),
    ),
  );
}
