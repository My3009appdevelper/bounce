import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart'
    show SystemNavigator, SystemUiOverlayStyle;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/widgets/game_icons.dart';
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
import '../../boosts/domain/boost_balance.dart';
import '../../boosts/presentation/boost_banner.dart';
import '../../market/domain/customer_market.dart'
    show CustomerMarket, CustomerOrder;
import '../../../core/config/development_profile.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/wood_plaque_snackbar.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../game/factory_game.dart';
import '../game/planting_bed.dart';
import '../../home/domain/home_simulation.dart';
import '../../floors/game_floor_catalog.dart';
import '../../home/domain/home_object_catalog.dart';
import '../../home/presentation/factory_home.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../catalog/floor_catalog.dart' show FloorDefinition;
import '../../settings/domain/game_balance.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../domain/progress.dart';
import '../../../core/storage/save_store.dart';
import '../../away/away_controller.dart';
import '../../gacha/domain/gacha.dart';
import '../../gacha/presentation/gacha_dialog.dart';
import '../../missions/domain/mission.dart';
import '../../missions/presentation/mission_board.dart';
import '../../missions/presentation/new_harvest.dart';
import '../../away/domain/away_clock.dart';
import '../../away/domain/away_progress.dart';
import '../../away/presentation/away_summary_dialog.dart';
import 'rain_overlay.dart';
import 'upgrade_page.dart';
import '../game/laboratory_automation.dart';
import 'laboratory_previews_screen.dart';
import '../../community/community_inventory.dart';
import '../../community/community_completion_dialog.dart';
import '../../community/community_screen.dart';
import '../../friends/friends_repository.dart';
import '../../friends/friends_screen.dart';
import '../../friends/home_visitors_cache.dart';
import '../../community/community_repository.dart';
import '../../scenarios/scenario_editor_screen.dart';
import '../../social/social_sync.dart';
import '../../scenarios/scenario_catalog.dart';
import '../../profile/presentation/link_progress_dialog.dart';
import '../../profile/presentation/player_profile_dialog.dart';
import '../../profile/presentation/cloud_save_choice_dialog.dart';
import '../../profile/data/active_device_service.dart';
import '../../profile/data/player_save_repository.dart';
import '../../profile/data/player_save_snapshot.dart';
import '../../profile/data/guest_exit_service.dart';
import '../../profile/data/player_save_sync_coordinator.dart';
import '../../scenarios/home_layout_repository.dart';

class _KeepAliveGame extends StatefulWidget {
  const _KeepAliveGame({required this.child, super.key});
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

// Defense (`features/rebote`) está en pausa: el código sigue, sin pestaña.
enum _GameTab { building, pets, home, community, friends }

class _FactoryScreenState extends State<FactoryScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final TabController _tabs;
  _GameTab _selectedTab = _GameTab.building;
  bool _homePreview = false;
  final _away = AwayController();
  SaveStore? _store;
  FactoryGame? _game;
  CommunityInventory? _communityInventory;
  Timer? _autosave;
  Timer? _laboratoryAutomationTimer;
  Timer? _cloudSaveTimer;
  Timer? _cloudSavePollTimer;
  // Invitación a vincular Google: una vez por sesión, 5 minutos después del
  // primer arte completado (o al abrir la app si ya estaba completado).
  static const _linkPromptDelay = Duration(minutes: 1);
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
  // Este celular todavía no se ha declarado como el que juega la cuenta
  // (se hace en la primera sincronización tras abrir o entrar a una cuenta).
  bool _deviceClaimPending = false;
  // El claim pendiente es el de abrir el juego (ya vinculado), no el de entrar
  // a una cuenta con el juego abierto.
  bool _claimIsAtOpen = false;
  // Al abrir, otro celular había sido el activo: si cambiaron los dos lados, se
  // queda la nube sin preguntar. Dura hasta completar una sincronización.
  bool _takeCloudOnConflict = false;
  final ActiveDeviceService _activeDevice = ActiveDeviceService();
  // Otro dispositivo abrió esta cuenta: se muestra la ventana "Cerrar juego".
  bool _sessionEndedDialogOpen = false;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _resetting = false;
  bool _completionOpen = false;
  bool _completionScheduled = false;
  bool _communityCompletionOpen = false;
  bool _communityCompletionScheduled = false;
  bool _petCelebrationOpen = false;
  bool _petCelebrationScheduled = false;
  bool _refreshScheduled = false;
  bool _routeVisible = true;
  bool _drawerOpen = false;
  bool _active = true;

  /// Novedades de Amigos, Home y Comunidad: un solo reloj para todo.
  final _social = SocialSync();
  String? _homeEnvironmentAsset;
  String _selectedFloorId = defaultGameFloorId;
  bool _laboratoryAutomationEnabled = DevelopmentProfile.isLaboratory;
  bool _laboratoryAutoBoostsEnabled = false;
  bool _laboratoryClaimingBoost = false;
  int _laboratoryAutomationPurchases = 0;
  final List<({PixelArt art, List<Pigment?> balls})> _pendingCompletions = [];

  /// Piso recién abierto que todavía no se ha avisado.
  FloorDefinition? _openedFloor;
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

  GameFloorDefinition get _selectedFloor => gameFloorById(_selectedFloorId);

  /// La placa del piso (arriba), para colgar sus flechas debajo.
  /// La pestaña de la misión: abierta o escondida.
  bool _missionsOpen = true;

  /// Edificio y Mascotas comparten el piso seleccionado. Un piso sin edificio
  /// todavía (VIP, Verdulería) se muestra vacío.
  FloorDefinition? _buildingFloorFor(
    FactoryGame game,
    GameFloorDefinition floor,
  ) {
    for (final candidate in game.progress.catalog.floors) {
      if (candidate.id == floor.id) return candidate;
    }
    return null;
  }

  String? get _chromeBackgroundAsset => switch (_selectedTab) {
    _GameTab.home => _homeEnvironmentAsset,
    // Cada piso del edificio tiene su suelo.
    // El piso elegido, no el que corre el juego: el VIP no produce y también
    // tiene el suyo.
    _GameTab.building => _selectedFloor.groundAsset,
    // El mismo suelo que hay bajo las mascotas, para que no se vea un corte.
    _GameTab.pets => gameFloorById(_selectedFloorId).groundAsset,
    _ => null,
  };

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
        !_sessionEndedDialogOpen &&
        !_cloudConflictDialogOpen) {
      game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }

  void _tabChanged() {
    final tab = _GameTab.values[_tabs.index];
    if (tab == _selectedTab) return;
    setState(() {
      _selectedTab = tab;
      _homePreview = false;
    });
    // Lo recogido en la pestaña anterior deja de marcarse.
    unawaited(_social.refresh());
    _socialChanged();
    _scheduleCompletion();
    _schedulePetCelebration();
    _communityCompletionAvailable();
  }

  /// Estando en Comunidad, lo que vuelve ya está visto.
  void _socialChanged() {
    if (_selectedTab == _GameTab.community) {
      unawaited(_social.markCommunitySeen());
    }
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
    _communityCompletionAvailable();
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _GameTab.values.length, vsync: this)
      ..addListener(_tabChanged);
    WidgetsBinding.instance.addObserver(this);
    _social.addListener(_socialChanged);
    if (SupabaseConfig.configured) _social.setActive(true);
    AuthService.beforeEnteringExistingAccount =
        _prepareGuestExitBeforeEnteringAccount;
    unawaited(_load());
  }

  Future<void> _load() async {
    _away.markPending();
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
      final initialFloor = gameFloorById(_selectedFloorId);
      final backgroundWarmups = <Future<void>>[
        precacheImage(AssetImage(initialFloor.groundAsset), context),
        precacheImage(AssetImage(initialFloor.fenceAsset), context),
        precacheImage(AssetImage(initialFloor.facadeAsset), context),
      ];
      await Future.wait(backgroundWarmups);
      if (!mounted) return;
      final game = FactoryGame(progress, onEconomyChanged: _refresh);
      if (!_active) game.pauseEngine();
      setState(() {
        _store = store;
        _install(game);
      });
      unawaited(_settleAway(_initializeCloudSaveSync(store)));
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
    unawaited(_refreshPlacedMaterialObjects(game));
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
    _openedFloor = null;
    _petCelebrationOpen = false;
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
    _followDisplayedFloor(game);
  }

  /// El piso elegido sigue al que el juego está mostrando.
  void _followDisplayedFloor(FactoryGame game) {
    final id = game.displayedFloor.id;
    if (gameFloorDefinitions.any((floor) => floor.id == id)) {
      _selectedFloorId = id;
    }
  }

  Future<void> _syncCommunityPets({bool refresh = false}) async {
    final inventory = _communityInventory;
    final game = _game;
    if (inventory == null ||
        game == null ||
        !SupabaseConfig.configured ||
        !_active ||
        _resetting) {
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
          !_resetting) {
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
        _communityCompletionOpen) {
      return;
    }
    final pending = List.of(inventory.completionEvents.value);
    if (pending.isEmpty) return;

    _communityCompletionOpen = true;
    try {
      if (!mounted || !identical(_communityInventory, inventory)) return;
      if (pending.length == 1) {
        await CommunityCompletionDialog.show(
          context,
          room: pending.single.room,
        );
      } else {
        await CompletionCelebration.showMany(
          context,
          title: _text('Unlocked', 'Desbloqueado'),
          items: [
            for (final event in pending)
              (
                name: event.room.artwork.name,
                image: CommunityCompletionDialog.image(event.room),
                badge: null,
              ),
          ],
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[COMMUNITY][COMPLETION] $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (identical(_communityInventory, inventory)) {
        for (final event in pending) {
          inventory.dismissCompletion(event.room.id);
        }
      }
      _communityCompletionOpen = false;
      if (mounted) {
        if (inventory.completionEvents.value.isNotEmpty) {
          _communityCompletionAvailable();
        } else {
          _scheduleCompletion();
          _schedulePetCelebration();
        }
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
    _schedulePetCelebration();
  }

  bool get _canShowPetCelebration =>
      _active &&
      _routeVisible &&
      _selectedTab == _GameTab.pets &&
      !_drawerOpen &&
      !_resetting &&
      !_completionOpen &&
      !_communityCompletionOpen &&
      !_petCelebrationOpen;

  /// Las mascotas y construcciones de Home desbloqueadas salen juntas.
  void _schedulePetCelebration() {
    if ((_pendingPetCelebrations.isEmpty &&
            _pendingHomeObjectCelebrations.isEmpty) ||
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
          _communityInventory?.completionEvents.value.isNotEmpty == true) {
        return;
      }
      final game = _game;
      if (game == null) return;
      final pets = List.of(_pendingPetCelebrations);
      final objects = List.of(_pendingHomeObjectCelebrations);
      if (pets.isEmpty && objects.isEmpty) return;
      _pendingPetCelebrations.clear();
      _pendingHomeObjectCelebrations.clear();
      _petCelebrationOpen = true;
      unawaited(_showPetCelebration(game, pets, objects));
    });
  }

  Future<void> _showPetCelebration(
    FactoryGame game,
    List<PetDefinition> pets,
    List<HomeUnlockableObjectDefinition> objects,
  ) async {
    game.holdCustomers = true;
    try {
      final items = <CelebrationItem>[
        for (final pet in pets)
          (
            name: _spanish ? pet.nameEs : pet.nameEn,
            image: Image.asset(
              pet.constructionAsset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
            badge: null,
          ),
      ];
      if (objects.isNotEmpty) await loadScenarioCatalog();
      if (!mounted || !identical(_game, game)) return;
      for (final object in objects) {
        final asset = scenarioAssetById(object.assetId);
        if (asset?.path == null) {
          debugPrint('[HOME][COMPLETION] Missing image for ${object.assetId}');
          continue;
        }
        items.add((
          name: asset!.name(_spanish),
          image: Image.asset(
            asset.path!,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          badge: null,
        ));
      }
      if (items.isEmpty) return;
      if (items.length == 1) {
        await CompletionCelebration.show(
          context,
          name: items.single.name,
          image: items.single.image,
        );
      } else {
        await CompletionCelebration.showMany(
          context,
          title: _text('Unlocked', 'Desbloqueado'),
          items: items,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[HOME][COMPLETION] $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        _petCelebrationOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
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
        // Solo se celebra la primera vez: no al rehacer un piso.
        if (progress.isReplay(progress.catalog.floorOf(art))) continue;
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
    // Un piso nuevo se avisa; el jugador decide cuándo pasar.
    if (progress.arenaLevel > _unlockedFloors &&
        !progress.isReplay(progress.activeFloor)) {
      _openedFloor = progress.activeFloor;
      _scheduleCompletion();
    }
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
      _communityInventory?.completionEvents.value.isEmpty != false &&
      !_resetting;

  void _scheduleCompletion() {
    if ((_pendingCompletions.isEmpty && _openedFloor == null) ||
        !_canShowCompletion ||
        _completionScheduled) {
      return;
    }
    _completionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _completionScheduled = false;
      if (!mounted || !_canShowCompletion) return;
      final game = _game;
      if (game == null) return;
      final finished = List.of(_pendingCompletions);
      final floor = _openedFloor;
      if (finished.isEmpty && floor == null) return;
      _pendingCompletions.clear();
      _openedFloor = null;
      _completionOpen = true;
      unawaited(_showCompletedArtworks(game, finished, floor));
    });
  }

  /// Una sola pantalla para lo completado y, si se abrió, el piso nuevo.
  Future<void> _showCompletedArtworks(
    FactoryGame game,
    List<({PixelArt art, List<Pigment?> balls})> finished,
    FloorDefinition? floor,
  ) async {
    game.holdCustomers = true;
    var goToFloor = false;
    try {
      if (finished.length == 1 && floor == null) {
        await ArtworkDialog.showCompletion(
          context,
          finished.single.art,
          finished.single.balls,
        );
      } else {
        await CompletionCelebration.showMany(
          context,
          title: floor == null
              ? _text('Unlocked', 'Desbloqueado')
              : _text('New floor!', '¡Piso nuevo!'),
          backgroundPigments: [for (final done in finished) ...done.balls],
          items: [
            for (final done in finished)
              (
                name: done.art.name(_spanish),
                image: PixelPicture(done.art, (p) => done.art.requirements[p]!),
                badge: null,
              ),
            if (floor != null)
              (
                name: floor.name(_spanish),
                image: Image.asset(
                  gameFloorById(floor.id).previewAsset,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                ),
                badge: null,
              ),
          ],
          footer: floor == null
              ? null
              : Builder(
                  builder: (context) => WoodPlaqueDialogButton(
                    key: const ValueKey('go-to-floor'),
                    label: _text('Go to the floor', 'Ir al piso'),
                    onPressed: () {
                      goToFloor = true;
                      Navigator.of(context).pop();
                    },
                  ),
                ),
        );
      }
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        if (goToFloor && floor != null) {
          setState(() {
            game.selectFloor(floor);
            _followDisplayedFloor(game);
          });
        }
        _completionOpen = false;
        _communityCompletionAvailable();
        _scheduleCompletion();
        _schedulePetCelebration();
      }
    }
  }

  Future<void> _save() async {
    final store = _store;
    final game = _game;
    if (_resetting || store == null || game == null) return;
    try {
      _away.stamp(game.progress);
      await store.save(game.progress);
      unawaited(_refreshPlacedMaterialObjects(game));
      _scheduleCloudSaveSync();
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } catch (error, stack) {
      debugPrint('Save failed: $error\n$stack');
      if (mounted && !_saveFailed) setState(() => _saveFailed = true);
    }
  }

  /// Los objetos de materiales colocados en las distribuciones guardadas de
  /// Home son los que sueltan material, aunque no se esté en esa pestaña.
  Future<void> _refreshPlacedMaterialObjects(FactoryGame game) async {
    final store = _store;
    if (store == null) return;
    try {
      final ids = await HomeLayoutRepository(store.directory).placedAssetIds();
      if (!mounted || !identical(_game, game)) return;
      game.home.setPlacedMaterialObjects(ids);
    } on Object catch (error) {
      debugPrint('[HOME][MATERIALS] Could not read placed objects: $error');
    }
  }

  /// Paga lo ganado mientras el jugador no estaba. Antes espera a la nube (por
  /// si hay una partida más nueva), a las mascotas de Comunidad y a que la
  /// pantalla mida el corral.
  Future<void> _settleAway([Future<void>? cloud]) async {
    // Puede haber varias llamadas a la vez (volver otra vez mientras espera o
    // con el letrero abierto): solo la primera que llega a pagar cobra.
    _away.markPending();
    if (cloud != null) await cloud;
    while (mounted &&
        (_cloudSaveSyncing || _restoringCloudSave || _resetting)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await _syncCommunityPets(
      refresh: true,
    ).timeout(const Duration(seconds: 8), onTimeout: () {});
    var game = _game;
    if (game != null) await _refreshPlacedMaterialObjects(game);
    await WidgetsBinding.instance.endOfFrame;
    while (mounted && _active && _game?.home.area.isEmpty == true) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    game = _game;
    if (!mounted || !_active || _resetting || game == null) return;
    // Las felicitaciones salen después del letrero.
    final wasOpen = _completionOpen;
    _completionOpen = true;
    final report = _away.settle(game);
    await _showAwayReport(game, report, wasOpen: wasOpen);
  }

  /// Laboratorio: paga como si el jugador hubiera estado fuera 30 minutos.
  Future<void> _simulateAway() async {
    final game = _game;
    if (!DevelopmentProfile.isLaboratory || _resetting || game == null) return;
    final wasOpen = _completionOpen;
    _completionOpen = true;
    final report = game.settleAway(const Duration(minutes: 30));
    await _showAwayReport(game, report, wasOpen: wasOpen);
  }

  /// Guarda lo pagado, muestra el letrero y libera las felicitaciones.
  Future<void> _showAwayReport(
    FactoryGame game,
    AwayReport? report, {
    required bool wasOpen,
  }) async {
    if (report != null) {
      await _save();
      if (mounted &&
          report.away >= AwayBalance.summaryFrom &&
          awayReportHasNews(report)) {
        await showAwaySummary(context, report, game.progress);
      }
    }
    if (mounted && identical(_game, game)) {
      // Si ya había otra ventana, ella misma libera la marca al cerrarse.
      if (!wasOpen) _completionOpen = false;
      _communityCompletionAvailable();
      _scheduleCompletion();
      _schedulePetCelebration();
    }
  }

  void _setCloudSaveStatus(PlayerSaveCloudStatus status) {
    if (mounted) _cloudSaveStatus.value = status;
    if (status == PlayerSaveCloudStatus.synced) _grantVipPet();
  }

  /// Memori: se regala cuando el jugador ya quedó conectado con Google. Se da
  /// después de sincronizar para no estorbar a "Elige tu progreso".
  void _grantVipPet() {
    final game = _game;
    if (!mounted || game == null || _resetting || !_isGoogleLinkedAccount) {
      return;
    }
    if (game.home.grantVipPet()) unawaited(_save());
  }

  Future<void> _initializeCloudSaveSync(SaveStore store) async {
    if (!SupabaseConfig.configured) return;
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
      // Abrir el juego ya vinculado a Google: este celular pasa a ser el que
      // juega la cuenta. Los demás se pausan y muestran "Cerrar juego".
      _deviceClaimPending = coordinator.linkedUserId != null;
      _claimIsAtOpen = _deviceClaimPending;
      _cloudSaveAuthSubscription = client.auth.onAuthStateChange.listen(
        (state) {
          final userId = coordinator.linkedUserId;
          final previousUserId = _lastCloudSaveAuthUserId;
          if (userId == previousUserId) return;
          _lastCloudSaveAuthUserId = userId;
          _lastPromptedCloudConflict = null;
          if (userId == null) {
            _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
            // La sesión terminó sin que el jugador la cerrara (por ejemplo, una
            // versión vieja del juego en otro celular cerró las demás sesiones).
            if (previousUserId != null && mounted) {
              if (state.signOutReason == SignOutReason.sessionExpired) {
                unawaited(_showSessionEndedDialog());
              } else {
                WoodPlaqueSnackBar.show(
                  context,
                  _text(
                    'This account was opened on another device. This device continues as a guest with its progress.',
                    'Esta cuenta se abrió en otro dispositivo. Este dispositivo sigue como invitado con su progreso.',
                  ),
                );
              }
            }
          } else {
            // Se vinculó o entró a una cuenta con el juego abierto: este
            // celular pasa a ser el que juega. Si la cuenta ya existe, la
            // sincronización muestra "Elige tu progreso" como siempre.
            _deviceClaimPending = true;
            _claimIsAtOpen = false;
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

  /// Pregunta al servidor si este celular dejó de ser el que juega la cuenta.
  /// Si no se puede saber (sin red), se asume que sigue siendo el activo.
  Future<bool> _lostActiveDevice() async {
    try {
      return !await _activeDevice.isActive();
    } on Object catch (error) {
      debugPrint('[SAVE SYNC][ACTIVE DEVICE] $error');
      return false;
    }
  }

  /// Ventana sin salida para el celular desplazado: otro dispositivo abrió esta
  /// cuenta, así que este juego se cierra. La sesión de Google no se cierra: al
  /// abrir otra vez sincroniza y baja lo más nuevo de la nube.
  Future<void> _showSessionEndedDialog() async {
    if (!mounted || _sessionEndedDialogOpen) return;
    _sessionEndedDialogOpen = true;
    _cloudSaveTimer?.cancel();
    _syncEngine();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: BounceAlertDialog(
          title: Text(
            _text(
              'This account was opened on another device',
              'Esta cuenta se abrió en otro dispositivo',
            ),
          ),
          maxWidth: 430,
          showCloseButton: false,
          content: Text(
            _text(
              'To avoid playing on two phones at once, this game will close. '
                  'Open it again whenever you want to play here.',
              'Para no jugar en dos celulares a la vez, este juego se cierra. '
                  'Ábrelo de nuevo cuando quieras jugar aquí.',
            ),
            textAlign: TextAlign.center,
          ),
          actions: [
            WoodPlaqueDialogButton(
              label: _text('Close game', 'Cerrar juego'),
              onPressed: () => unawaited(SystemNavigator.pop()),
            ),
          ],
        ),
      ),
    );
  }

  /// Guarda una copia del progreso de este celular antes de reemplazarlo por el
  /// de la nube. Solo se conservan las últimas tres copias.
  Future<void> _keepLocalBackup(PlayerSaveSnapshot snapshot) async {
    final store = _store;
    if (store == null) return;
    try {
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        ':',
        '-',
      );
      final directory = store.directory;
      await File(
        '${directory.path}${Platform.pathSeparator}'
        'player-save-backup-$stamp.json',
      ).writeAsString(jsonEncode(snapshot.toJson()), flush: true);
      final backups =
          directory
              .listSync()
              .whereType<File>()
              .where(
                (file) => file.uri.pathSegments.last.startsWith(
                  'player-save-backup-',
                ),
              )
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (backups.length > 3) {
        for (final old in backups.take(backups.length - 3)) {
          try {
            await old.delete();
          } on FileSystemException {
            // Una copia vieja que no se borra no afecta al juego.
          }
        }
      }
    } on Object catch (error, stackTrace) {
      debugPrint('[SAVE SYNC][BACKUP] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _syncCloudSave({bool force = false}) async {
    final coordinator = _cloudSaveCoordinator;
    if (coordinator == null) return;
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
      if (_deviceClaimPending) {
        // Al abrir el juego (o entrar a una cuenta) este celular pasa a ser el
        // que juega. Sin red falla aquí y se reintenta al volver la red.
        final tookOver = await _activeDevice.claim();
        _takeCloudOnConflict = tookOver && _claimIsAtOpen;
        _deviceClaimPending = false;
        _claimIsAtOpen = false;
      } else if (!await _activeDevice.isActive()) {
        // Otro celular abrió la cuenta después: este se pausa y se cierra.
        _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
        unawaited(_showSessionEndedDialog());
        return;
      }
      await _guestExitService()?.retryPending(userId);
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
          // Al abrir el juego, si otro celular fue el activo mientras tanto, la
          // nube manda: lo de este celular se guarda en una copia y se baja lo
          // de la nube. Entrar a una cuenta (invitado frente a cuenta
          // existente) sigue mostrando "Elige tu progreso".
          if (_takeCloudOnConflict && result.knownAccount) {
            await _keepLocalBackup(localSnapshot);
            await _restoreCloudSave(remote);
            _lastPromptedCloudConflict = null;
            _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
            break;
          }
          _setCloudSaveStatus(PlayerSaveCloudStatus.conflict);
          await _showCloudSaveConflict(remote, localSnapshot);
          break;
      }
      _takeCloudOnConflict = false;
    } catch (error, stackTrace) {
      debugPrint('[SAVE SYNC] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (error is PostgrestException &&
          error.code == '42501' &&
          await _lostActiveDevice()) {
        // El servidor rechazó el guardado porque otro celular es el activo.
        _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
        unawaited(_showSessionEndedDialog());
      } else {
        _setCloudSaveStatus(
          _isNetworkError(error)
              ? PlayerSaveCloudStatus.offline
              : PlayerSaveCloudStatus.error,
        );
      }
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
        builder: (context) => CloudSaveChoiceDialog(
          spanish: _spanish,
          deviceCoins: localSnapshot.coinsLabel,
          deviceArtworks: localSnapshot.completedArtworkCount,
          cloudCoins: remote.snapshot.coinsLabel,
          cloudArtworks: remote.snapshot.completedArtworkCount,
        ),
      );
    } finally {
      _cloudConflictDialogOpen = false;
    }

    if (!mounted || coordinator.linkedUserId != conflictUserId) return;
    if (choice == null) return;
    if (choice == CloudSaveChoiceDialog.keepCloud) {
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
        await _guestExitService()?.discard();
        _lastPromptedCloudConflict = null;
        _setCloudSaveStatus(PlayerSaveCloudStatus.synced);
        unawaited(_recallUnownedCommunityPets());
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

  /// Tras elegir el progreso de este dispositivo, las mascotas que la cuenta
  /// tenía trabajando en Comunidad y que esta partida no tiene se regresan.
  Future<void> _recallUnownedCommunityPets() async {
    final inventory = _communityInventory;
    if (inventory == null) return;
    try {
      await inventory.recallUnownedPets();
      if (mounted) setState(() {});
    } on Object catch (error, stackTrace) {
      debugPrint('[COMMUNITY] Recalling unowned pets: $error');
      debugPrintStack(stackTrace: stackTrace);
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
        unlockedLocalObjectAssetIds: newGame.home.placeableAssetIds,
      );
      homeWasReplaced = true;
      if (coordinator.linkedUserId != restoringUserId) {
        throw StateError('The active Google account changed during restore');
      }
      final selectedLayoutId = await repository.loadSelectedLayoutId();
      final layouts = await repository.loadLayouts(
        unlockedArtworkIds: restoredProgress.communityUnlockedArtworkIds,
        unlockedLocalObjectAssetIds: newGame.home.placeableAssetIds,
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
      // La partida de la nube trae su propia hora: se paga lo que falte.
      unawaited(_settleAway());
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
      unawaited(_markGuestExitAfterCloudRestore(restoringUserId));
      unawaited(_syncCommunityPets(refresh: true));
    } catch (error, stackTrace) {
      final rollbackHomeState = previousHomeState;
      if (!installed && homeWasReplaced && rollbackHomeState != null) {
        try {
          await repository.restoreCloudState(
            rollbackHomeState,
            unlockedArtworkIds: previousProgress.communityUnlockedArtworkIds,
            unlockedLocalObjectAssetIds: currentGame.home.placeableAssetIds,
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

  void _claimMission(FloorDefinition floor) {
    final game = _game;
    if (_resetting || game == null) return;
    final mission = game.progress.currentMission(floor);
    if (mission == null || !game.progress.claimMission(floor)) return;
    if (mission.diamonds > 0 || mission.building != null) {
      game.home.materialsChanged.value++;
    }
    setState(() {});
    unawaited(_save());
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

  /// Reclama boosts (Edificio y Mascotas) y compradores especiales. Funciona
  /// aunque haya un diálogo, un logro o el menú encima: solo se detiene con la
  /// app en segundo plano o mientras se reinicia la partida.
  void _claimLaboratoryBoostIfAvailable() {
    final game = _game;
    if (!DevelopmentProfile.isLaboratory ||
        !_laboratoryAutoBoostsEnabled ||
        _laboratoryClaimingBoost ||
        !_active ||
        _resetting ||
        game == null) {
      return;
    }

    _laboratoryClaimingBoost = true;
    try {
      if (LaboratoryAutomation(
            game,
            applyMarketUpgrade: game.applyMarketUpgrade,
          ).claimBoosts() >
          0) {
        unawaited(_save());
      }
    } finally {
      _laboratoryClaimingBoost = false;
    }
  }

  void _runLaboratoryAutomation() {
    final game = _game;
    if (!DevelopmentProfile.isLaboratory ||
        !_active ||
        _resetting ||
        game == null) {
      return;
    }

    _claimLaboratoryBoostIfAvailable();
    if (!_laboratoryAutomationEnabled) return;

    // Sin reclamar las misiones no se abren los vehículos.
    for (final floor in game.progress.catalog.floors.take(
      game.progress.arenaLevel,
    )) {
      if (game.progress.claimMission(floor)) unawaited(_save());
    }

    // Las compras ya no esperan a que se cierre un diálogo o un logro.
    final bought = LaboratoryAutomation(
      game,
      applyMarketUpgrade: (floor, buy) =>
          _applyMarketUpgrade(floor, buy, persist: false),
    ).spend();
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
    // Con cuenta de Google, reiniciar equivale a cerrar sesión: las mascotas
    // siguen trabajando en el servidor, así que no bloquean.
    final signOutInstead =
        !freshLaboratory && !unlockedLaboratory && _isGoogleLinkedAccount;
    if (!DevelopmentProfile.isLaboratory &&
        !signOutInstead &&
        _hasCommunityWork) {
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
                  'Unlocks all 10 floors, fruit, pets and orbs, gives 100 million gold, and assigns descending pet levels by catalog order. Each fruit starts with one ball and automatic purchases are enabled. Only the laboratory save changes.',
                  'Desbloquea los 10 pisos, todas las frutas, mascotas y orbes, agrega 100 millones de oro y asigna niveles descendentes a las mascotas según el orden del catálogo. Cada fruta comienza con una bola y las compras automáticas quedan activadas. Solo cambia el guardado del laboratorio.',
                )
              : signOutInstead
              ? _text(
                  'Your progress stays saved in the cloud. Your Google session will close and you will start as a new player.',
                  'Tu partida queda guardada en la nube. Se cerrará tu sesión de Google y empezarás como jugador nuevo.',
                )
              : _text(
                  'Your gold, upgrades, balls, pigments, album and Home layouts will be erased. Community pet assignments remain linked to your account.',
                  'Se borrarán el oro, las mejoras, las bolas, los pigmentos, el álbum y las distribuciones de Home. Las mascotas asignadas a construcciones seguirán vinculadas a tu cuenta.',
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
    if (signOutInstead) {
      final error = await _signOutAndStartNewGame();
      if (error != null && mounted) WoodPlaqueSnackBar.show(context, error);
      return;
    }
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
      if (!freshLaboratory && !unlockedLaboratory) {
        // La partida nueva tampoco hereda las distribuciones de Home.
        await HomeLayoutRepository(_store!.directory).clearLocalLayouts();
      }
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
    if (SupabaseConfig.configured) _social.setActive(active);
    _syncEngine();
    if (active) {
      _scheduleCompletion();
      _schedulePetCelebration();
      _communityCompletionAvailable();
      unawaited(_settleAway(_syncCloudSave(force: true)));
    } else {
      unawaited(_save().then((_) => _syncCloudSave(force: true)));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _social
      ..removeListener(_socialChanged)
      ..dispose();
    AuthService.beforeEnteringExistingAccount = null;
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
    // Vista de Home sin barras ni menú: solo el terreno.
    final preview = _homePreview && _selectedTab == _GameTab.home;
    // En Edificio y Mascotas la barra muestra el piso y sus flechas.
    final usesFloors =
        _selectedTab == _GameTab.building || _selectedTab == _GameTab.pets;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: FactoryGrass(
        backgroundAsset: _chromeBackgroundAsset,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              drawerEnableOpenDragGesture: !preview,
              onDrawerChanged: (open) {
                setState(() => _drawerOpen = open);
                _scheduleCompletion();
                _schedulePetCelebration();
                _communityCompletionAvailable();
              },
              backgroundColor: Colors.transparent,
              bottomNavigationBar: game == null || preview
                  ? null
                  : ListenableBuilder(
                      listenable: _social,
                      builder: (context, _) => _gameBottomNavigationBar(),
                    ),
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
                                GameIcon.profile,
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
                                        Appearance.light => _text(
                                          'Light',
                                          'Claro',
                                        ),
                                        Appearance.dark => _text(
                                          'Dark',
                                          'Oscuro',
                                        ),
                                      },
                                      GameIcon(switch (appearance) {
                                        Appearance.system =>
                                          GameIcon.themeSystem,
                                        Appearance.light => GameIcon.themeLight,
                                        Appearance.dark => GameIcon.themeDark,
                                      }, size: 34),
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
                                      GameIcon(
                                        language == 'es'
                                            ? GameIcon.spanish
                                            : GameIcon.english,
                                        size: 36,
                                      ),
                                      Localizations.localeOf(
                                            context,
                                          ).languageCode ==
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
                                      _laboratoryAutomationEnabled
                                          ? _text(
                                              'Pause automatic purchases',
                                              'Pausar compras automáticas',
                                            )
                                          : _text(
                                              'Resume automatic purchases',
                                              'Reanudar compras automáticas',
                                            ),
                                      Icon(
                                        _laboratoryAutomationEnabled
                                            ? Icons.pause_circle_filled
                                            : Icons.play_circle_fill,
                                        color: factoryPlaqueText,
                                      ),
                                      _laboratoryAutomationEnabled,
                                      game == null || _resetting
                                          ? null
                                          : _toggleLaboratoryAutomation,
                                    ),
                                    _drawerSquare(
                                      _laboratoryAutoBoostsEnabled
                                          ? _text(
                                              'Disable automatic boosts and special buyers',
                                              'Desactivar boosts y compradores especiales automáticos',
                                            )
                                          : _text(
                                              'Claim boosts and special buyers automatically',
                                              'Reclamar boosts y compradores especiales automáticamente',
                                            ),
                                      Icon(
                                        _laboratoryAutoBoostsEnabled
                                            ? Icons.flash_on_rounded
                                            : Icons.flash_off_rounded,
                                        color: factoryPlaqueText,
                                      ),
                                      _laboratoryAutoBoostsEnabled,
                                      game == null || _resetting
                                          ? null
                                          : _toggleLaboratoryAutoBoosts,
                                    ),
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
                                                _reset(
                                                  unlockedLaboratory: true,
                                                ),
                                              );
                                            },
                                    ),
                                    _drawerSquare(
                                      _text(
                                        'Simulate 30 minutes away',
                                        'Simular 30 minutos fuera',
                                      ),
                                      const Icon(
                                        Icons.more_time_rounded,
                                        color: factoryPlaqueText,
                                      ),
                                      null,
                                      game == null || _resetting
                                          ? null
                                          : () {
                                              Navigator.pop(context);
                                              unawaited(_simulateAway());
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
                                                      ScenarioEditorScreen(
                                                        ownedPetIds: {
                                                          for (final pet
                                                              in homePets)
                                                            if (game.home
                                                                .isUnlocked(
                                                                  pet,
                                                                ))
                                                              pet.id,
                                                        },
                                                      ),
                                                ),
                                              );
                                            },
                                    ),
                                    _drawerSquare(
                                      _text('Game settings', 'Ajustes'),
                                      const GameIcon(
                                        GameIcon.options,
                                        size: 30,
                                      ),
                                      null,
                                      game == null || _resetting
                                          ? null
                                          : () {
                                              Navigator.pop(context);
                                              unawaited(_editBalance(game));
                                            },
                                    ),
                                    _drawerSquare(
                                      _text('Sign out', 'Cerrar sesión'),
                                      const Icon(
                                        Icons.logout,
                                        color: factoryPlaqueText,
                                      ),
                                      null,
                                      game == null || _resetting
                                          ? null
                                          : () {
                                              Navigator.pop(context);
                                              unawaited(_confirmSignOut());
                                            },
                                    ),
                                  ],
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
                    // De abajo hacia arriba para que la barra se pinte al final: el
                    // suelo de Home cubre todo lo que se pintó antes.
                    : Column(
                        verticalDirection: VerticalDirection.up,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, bounds) {
                                if (usesFloors) {
                                  game.home.area = HomeSimulation.corralArea(
                                    bounds.biggest,
                                  );
                                }
                                final tabs = TabBarView(
                                  controller: _tabs,
                                  physics: const NeverScrollableScrollPhysics(),
                                  children: [
                                    _KeepAliveGame(
                                      child: _building(context, game),
                                    ),
                                    Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        FactoryHome(
                                          game.progress,
                                          floor: gameFloorById(
                                            _selectedFloorId,
                                          ),
                                          simulation: game.home,
                                          workingCommunityPetIds:
                                              _communityInventory!
                                                  .workingPetIds,
                                          key: ObjectKey(game),
                                          pageAnimation: _tabs.animation,
                                          active:
                                              _active &&
                                              _routeVisible &&
                                              !_drawerOpen,
                                          onGacha: _openTickets,
                                        ),
                                        // Boosts: una línea arriba y centrada, con el
                                        // letrero de Construcciones en el centro.
                                        Positioned(
                                          top: 0,
                                          left: 0,
                                          right: 0,
                                          height: HomeSimulation.corralHeight(
                                            bounds.biggest,
                                          ),
                                          child: BoostBanner(
                                            key: const ValueKey(
                                              'pets-boost-banner',
                                            ),
                                            manager: game.boosts,
                                            spanish: _spanish,
                                            scope: BoostScope.pets,
                                            maxSignDiameter: 150,
                                            offerAlignment: const Alignment(
                                              0,
                                              -.96,
                                            ),
                                            onClaim: (kind) {
                                              game.claimBoost(kind);
                                              unawaited(_save());
                                            },
                                            onDismiss: game.dismissPetBoost,
                                          ),
                                        ),
                                      ],
                                    ),
                                    // Home se queda cargado al cambiar de pestaña para no
                                    // volver a mostrar la carga cada vez que se entra.
                                    _KeepAliveGame(
                                      key: ObjectKey(game),
                                      child: KeyedSubtree(
                                        key: const ValueKey('home-view'),
                                        child: ScenarioEditorScreen.home(
                                          key: ObjectKey(game),
                                          profileDirectory: _store!.directory,
                                          homeSimulation: game.home,
                                          workingCommunityPetIds:
                                              _communityInventory!
                                                  .workingPetIds,
                                          active:
                                              _active &&
                                              _routeVisible &&
                                              !_drawerOpen &&
                                              _selectedTab == _GameTab.home,
                                          unlockedArtworkIds: Set<String>.of(
                                            game
                                                .progress
                                                .communityUnlockedArtworkIds,
                                          ),
                                          onHomeEnvironmentChanged:
                                              _homeEnvironmentChanged,
                                          onHomeProgressChanged: () =>
                                              unawaited(_save()),
                                          sync: _social,
                                          loadVisitors: () =>
                                              FriendsRepository().claimVisitors(
                                                cache: HomeVisitorsCache(
                                                  _store!.directory,
                                                ),
                                              ),
                                          previewing: preview,
                                          onPreviewChanged: (value) => setState(
                                            () => _homePreview = value,
                                          ),
                                        ),
                                      ),
                                    ),
                                    CommunityScreen(
                                      key: ObjectKey(game),
                                      tabs: _tabs,
                                      tabIndex: _GameTab.community.index,
                                      inventory: _communityInventory!,
                                      sync: _social,
                                    ),
                                    FriendsScreen(
                                      key: ObjectKey(game),
                                      tabs: _tabs,
                                      tabIndex: _GameTab.friends.index,
                                      simulation: game.home,
                                      onProgressChanged: () =>
                                          unawaited(_save()),
                                      sync: _social,
                                    ),
                                  ],
                                );
                                return Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    tabs,
                                    // La misión del piso, debajo de la barra de arriba.
                                    if (usesFloors &&
                                        missionsFor(
                                          game.displayedFloor.id,
                                        ).isNotEmpty)
                                      Positioned(
                                        top: 4,
                                        right: 6,
                                        child: _missionPanel(game),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                          if (!preview) _header(game),
                        ],
                      ),
              ),
            ),
            if (game != null &&
                usesFloors &&
                _buildingFloorFor(game, _selectedFloor) != null)
              RainOverlay(game.rain),
          ],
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

  Future<void> _showFloorSelector() async {
    final floor = await showDialog<GameFloorDefinition>(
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
            for (final option in gameFloorDefinitions)
              _floorSelectorOption(dialogContext, option),
          ],
        ),
      ),
    );
    if (floor != null) await _goToFloor(floor);
  }

  /// Cambia el piso que comparten Edificio y Mascotas.
  Future<void> _goToFloor(GameFloorDefinition floor) async {
    if (!mounted || floor.id == _selectedFloorId) return;
    final floorBackgrounds = <Future<void>>[
      precacheImage(AssetImage(floor.groundAsset), context),
      precacheImage(AssetImage(floor.fenceAsset), context),
      precacheImage(AssetImage(floor.facadeAsset), context),
    ];
    await Future.wait(floorBackgrounds);
    if (!mounted) return;
    setState(() => _selectedFloorId = floor.id);
    final game = _game;
    final building = game == null ? null : _buildingFloorFor(game, floor);
    if (game != null && building != null) game.selectFloor(building);
  }

  Widget _floorSelectorOption(
    BuildContext dialogContext,
    GameFloorDefinition floor,
  ) {
    const side = 106.0;
    final selected = floor.id == _selectedFloorId;

    return Tooltip(
      message: floor.title(_spanish),
      child: SizedBox.square(
        dimension: side,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('floor-option-${floor.id}'),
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
                    child: const GameIcon(GameIcon.check, size: 22),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openMissions(FloorDefinition floor) => unawaited(
    showMissionsDialog(
      context,
      progress: () => _game!.progress,
      floor: floor,
      onClaim: () => _claimMission(floor),
      onNewHarvest: () => unawaited(_startNewHarvest(floor)),
    ),
  );

  Future<void> _startNewHarvest(FloorDefinition floor) async {
    final previous = _game;
    if (_resetting || previous == null) return;
    final progress = previous.progress;
    if (!progress.canStartNewHarvest(floor)) return;
    final confirmed = await confirmNewHarvest(context, progress);
    if (!confirmed || !mounted || !identical(_game, previous)) return;
    previous.pauseEngine();
    progress.startNewHarvest(floor);
    // La fábrica se arma de nuevo sobre la misma partida.
    final game = FactoryGame(progress, onEconomyChanged: _refresh)
      ..pauseEngine();
    setState(() => _install(game));
    _syncEngine();
    unawaited(_save().then((_) => _syncCloudSave(force: true)));
    await showNewHarvest(context, progress);
  }

  void _openTickets() => unawaited(
    showGachaDialog(
      context,
      progress: () => _game!.progress,
      onOpen: _openTicket,
    ),
  );

  GachaPull? _openTicket() {
    final game = _game;
    if (_resetting || game == null) return null;
    final pull = game.home.openTicket();
    if (pull == null) return null;
    // El diálogo del boleto ya la presenta: sin aviso de mascota nueva.
    _pendingPetCelebrations.remove(pull.pet);
    setState(() {});
    unawaited(_save());
    return pull;
  }

  /// Flecha para bajar ([up] falso) o subir de piso. Van entre el VIP, que
  /// queda debajo del primero, y los pisos abiertos del edificio.
  Widget _floorArrow(FactoryGame game, {required bool up}) {
    final floors = [
      gameFloorDefinitions.first.id,
      for (final floor in game.progress.catalog.floors) floor.id,
    ];
    final index = floors.indexOf(_selectedFloorId);
    final target = up ? index + 1 : index - 1;
    // El VIP va en la posición 0 y siempre está abierto.
    final open = target >= 0 && target <= game.progress.arenaLevel;
    return WoodPlaqueButton(
      key: ValueKey(up ? 'floor-next' : 'floor-previous'),
      // Del mismo tamaño que el botón del menú.
      dimensions: const Size.square(48),
      variant: WoodPlaqueConfig.editorAction,
      // La placa no se transparenta: si no se puede, solo la flecha va en gris.
      disabledOpacity: 1,
      tooltip: up
          ? _text('Floor up', 'Subir de piso')
          : _text('Floor down', 'Bajar de piso'),
      onPressed: open
          ? () => unawaited(_goToFloor(gameFloorById(floors[target])))
          : null,
      child: ColorFiltered(
        colorFilter: open
            ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
            : _grayscale,
        child: GameIcon(up ? GameIcon.up : GameIcon.down, size: 36),
      ),
    );
  }

  static const _grayscale = ColorFilter.matrix([
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  Widget _missionPanel(FactoryGame game) {
    final floor = game.displayedFloor;
    return MissionSidePanel(
      progress: game.progress,
      floor: floor,
      open: _missionsOpen,
      onToggle: () => setState(() => _missionsOpen = !_missionsOpen),
      onTap: () => _openMissions(floor),
    );
  }

  Widget _menuButton() => Builder(
    builder: (context) => SizedBox.square(
      dimension: 48,
      child: WoodPlaqueButton(
        key: const ValueKey('menu-button'),
        size: WoodPlaqueSize.medium,
        variant: WoodPlaqueConfig.buildingMenuButton,
        tooltip: _text('Open menu', 'Abrir menú'),
        onPressed: () => Scaffold.of(context).openDrawer(),
        child: const GameIcon(GameIcon.drawer, size: 34),
      ),
    ),
  );

  /// La barra de arriba, igual en todas las pestañas; en Edificio y Mascotas
  /// el título es el piso, con sus flechas.
  Widget _header(FactoryGame game) {
    final floors =
        _selectedTab == _GameTab.building || _selectedTab == _GameTab.pets;
    return GameHeader(
      menu: _menuButton(),
      title: switch (_selectedTab) {
        _GameTab.building || _GameTab.pets => _selectedFloor.name(_spanish),
        _GameTab.home => 'Home',
        _GameTab.community => _text('Community', 'Comunidad'),
        _GameTab.friends => _text('Friends', 'Amigos'),
      },
      onTitlePressed: floors ? _showFloorSelector : null,
      titleTooltip: floors ? _text('Change floor', 'Cambiar piso') : null,
      previous: floors ? _floorArrow(game, up: false) : null,
      next: floors ? _floorArrow(game, up: true) : null,
      gold: formatCoins(game.progress.coins),
      incomeRate: formatCompactMoney(game.wholeCoinsPerSecond),
    );
  }

  /// Pestaña Edificio. El juego sigue montado aunque el piso esté vacío: si
  /// se quitara el `GameWidget`, la producción dejaría de avanzar.
  Widget _building(BuildContext context, FactoryGame game) {
    final floor = _selectedFloor;
    final building = _buildingFloorFor(game, floor);
    final empty =
        building == null ||
        !game.progress.fruitStands.any(
          (stand) => game.progress.catalog.floorOf(stand.art) == building,
        );
    return LayoutBuilder(
      builder: (context, viewport) => Column(
        children: [
          _entrance(game, floor, math.min(viewport.maxWidth, 520.0)),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _play(context, game),
                if (empty)
                  Positioned.fill(
                    child: _emptyFloorNotice(floor, building, game),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyFloorNotice(
    GameFloorDefinition floor,
    FloorDefinition? building,
    FactoryGame game,
  ) => FactoryGrass(
    backgroundAsset: floor.groundAsset,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 120,
              child: Image.asset(
                floor.previewAsset,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              floor.title(_spanish),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: factoryPlaqueText,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              building == null
                  ? _text(
                      'This floor is still empty.',
                      'Este piso todavía está vacío.',
                    )
                  : game.progress.harvests < building.requiredHarvests
                  ? _text('Opens when you bloom.', 'Se abre al florecer.')
                  : _text(
                      'Complete the floors below to open it.',
                      'Completa los pisos de abajo para abrirlo.',
                    ),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: factoryPlaqueText),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _play(BuildContext context, FactoryGame game) {
    final floor = game.displayedFloor;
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
                Expanded(
                  child: SingleChildScrollView(
                    key: const PageStorageKey('play-scroll'),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: _marketTiles(game, floor),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: LayoutBuilder(
                            builder: (context, bounds) =>
                                _customerQueue(game, orders, bounds.maxWidth),
                          ),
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

  /// La fachada del piso, con los boosts encima.
  Widget _entrance(FactoryGame game, GameFloorDefinition floor, double width) {
    return SizedBox(
      key: const ValueKey('fixed-entrance'),
      width: width,
      height: width / facadeAspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            floor.facadeAsset,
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
            // La fachada es baja: los letreros usan casi todo su alto.
            signFraction: .9,
          ),
        ],
      ),
    );
  }

  /// La fila del piso: todos los compradores mezclados, por orden de llegada.
  Widget _customerQueue(
    FactoryGame game,
    List<CustomerOrder> orders,
    double width,
  ) {
    const columns = 5;
    const slots = CustomerMarket.lineCapacity;
    const rows = slots ~/ columns;
    final slotWidth = math.min(74.0, (width / columns).floorToDouble());
    final slotHeight = slotWidth;
    const rowGap = 4.0;
    final markerSize = math.max(0.0, slotWidth - 4);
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
            for (var slot = 0; slot < slots; slot++)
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
            for (final (slot, order) in orders.take(slots).indexed)
              place(
                slot,
                ValueListenableBuilder<int>(
                  valueListenable: game.arrivalClock,
                  builder: (context, value, child) {
                    return CustomerArrival(
                      order: order,
                      spanish: _spanish,
                      onExpress: () {
                        game.claimExpress(order);
                        unawaited(_save());
                      },
                    );
                  },
                ),
                key: ObjectKey(order),
              ),
          ],
        ),
      ),
    );
  }

  Widget _marketTiles(FactoryGame game, FloorDefinition floor) =>
      MarketUpgrades(
        game.progress,
        floor: floor,
        arrivalClock: game.arrivalClock,
        arrivalProgress: game.arrivalProgress,
        onSpeedUpCustomers: _marketUpgrade(floor, game.progress.upgradeArrival),
        onSpeedUpTrucks: _marketUpgrade(
          floor,
          game.progress.upgradeTruckArrival,
        ),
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
    if (!game.applyMarketUpgrade(floor, buy)) return false;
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
        child: LayoutBuilder(
          builder: (context, bar) => FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              // 6 botones de 48 más su margen.
              width: math.max(bar.maxWidth, 6 * 54),
              child: _navigationButtons(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _navigationButtons() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      _drawerSquare(
        _text('Building', 'Edificio'),
        const GameIcon(GameIcon.building, size: 34),
        _selectedTab == _GameTab.building,
        () => _tabs.animateTo(_GameTab.building.index),
      ),
      _drawerSquare(
        _text('Pets', 'Mascotas'),
        const GameIcon(GameIcon.pets, size: 34),
        _selectedTab == _GameTab.pets,
        () => _tabs.animateTo(_GameTab.pets.index),
      ),
      _drawerSquare(
        'Home',
        const GameIcon(GameIcon.home, size: 34),
        _selectedTab == _GameTab.home,
        () => _tabs.animateTo(_GameTab.home.index),
        badge: _badge(_GameTab.home),
      ),
      _drawerSquare(
        _text('Community', 'Comunidad'),
        const GameIcon(GameIcon.community, size: 34),
        _selectedTab == _GameTab.community,
        () => _tabs.animateTo(_GameTab.community.index),
        badge: _badge(_GameTab.community),
      ),
      _drawerSquare(
        _text('Friends', 'Amigos'),
        const GameIcon(GameIcon.friends, size: 34),
        _selectedTab == _GameTab.friends,
        () => _tabs.animateTo(_GameTab.friends.index),
        badge: _badge(_GameTab.friends),
      ),
    ],
  );

  /// Numerito de novedades de una pestaña; la que se está viendo no lo lleva.
  int _badge(_GameTab tab) {
    if (tab == _selectedTab) return 0;
    final summary = _social.summary;
    return switch (tab) {
      _GameTab.home => summary.visitors,
      _GameTab.community => summary.returnedPets,
      _GameTab.friends => summary.friendRequests + summary.gifts,
      _ => 0,
    };
  }

  Widget _drawerSquare(
    String label,
    Widget icon,
    bool? selected,
    VoidCallback? onTap, {
    int badge = 0,
  }) => Padding(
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
            child: Badge.count(
              count: badge,
              isLabelVisible: badge > 0,
              backgroundColor: const Color(0xFFD9483B),
              textColor: factoryPlaqueText,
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
    ),
  );

  Widget _drawerOption(String label, String icon, VoidCallback? onTap) =>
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
                        GameIcon(icon, size: 26),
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
    _linkPromptTimer = Timer(delay, _showLinkPrompt);
  }

  Future<void> _showLinkPrompt() async {
    _linkPromptTimer = null;
    if (!mounted || _linkPromptShown || _resetting) return;
    // Una sola vez por dispositivo: si ya salió antes, no vuelve a aparecer.
    if (_isGoogleLinkedAccount || await _linkPromptAlreadyShown()) {
      _linkPromptShown = true;
      return;
    }
    if (!mounted || _resetting) return;
    // Espera a que termine cualquier celebración u otro diálogo abierto.
    if (!_canShowCompletion) {
      _linkPromptTimer = Timer(const Duration(seconds: 30), _showLinkPrompt);
      return;
    }
    _linkPromptShown = true;
    _completionOpen = true;
    unawaited(_rememberLinkPromptShown());
    unawaited(_openLinkPrompt());
  }

  File? get _linkPromptFile {
    final store = _store;
    if (store == null) return null;
    return File(
      '${store.directory.path}${Platform.pathSeparator}link-prompt.json',
    );
  }

  Future<bool> _linkPromptAlreadyShown() async {
    final file = _linkPromptFile;
    if (file == null) return false;
    try {
      if (!await file.exists()) return false;
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map && decoded['shown'] == true;
    } on Object catch (error) {
      debugPrint('[LINK PROMPT] Could not read prompt memory: $error');
      return false;
    }
  }

  Future<void> _rememberLinkPromptShown() async {
    final file = _linkPromptFile;
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode({'shown': true}), flush: true);
    } on Object catch (error) {
      debugPrint('[LINK PROMPT] Could not save prompt memory: $error');
    }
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
      }
    }
  }

  /// Antes de entrar a una cuenta de Google que ya tiene jugador, el celular
  /// guarda una clave secreta mientras todavía es el invitado. No cambia las
  /// mascotas. Si no se puede guardar, el cambio sigue y ese invitado no se
  /// marca: sus mascotas paran solas al terminar su plazo.
  Future<void> _prepareGuestExitBeforeEnteringAccount() async {
    final service = _guestExitService();
    final user = SupabaseService.isReady
        ? SupabaseService.client.auth.currentUser
        : null;
    if (service == null || user == null || !user.isAnonymous) return;
    try {
      await service.prepareBeforeSwitch(user.id);
    } catch (error, stackTrace) {
      debugPrint('[GUEST_EXIT][PREPARE] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  GuestExitService? _guestExitService() {
    final store = _store;
    if (store == null) return null;
    return GuestExitService(
      remote: const SupabaseGuestExitRemote(),
      store: FileGuestExitStore(store.directory),
    );
  }

  /// La partida de la nube ya está en el celular: se marca al invitado que
  /// cambió a esta cuenta y se regresan sus mascotas.
  Future<void> _markGuestExitAfterCloudRestore(String userId) async {
    try {
      await _guestExitService()?.markCloudChosen(userId);
    } catch (error, stackTrace) {
      debugPrint('[GUEST_EXIT][CLOUD] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Solo laboratorio. Pide confirmación y cierra sesión: borra el progreso de
  /// este dispositivo y empieza un invitado nuevo.
  Future<void> _confirmSignOut() async {
    final guest = !_isGoogleLinkedAccount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(
          _text('Sign out?', '¿Cerrar sesión?'),
          textAlign: TextAlign.center,
        ),
        content: Text(
          guest
              ? _text(
                  'The progress on this device will be lost. This guest account cannot be recovered.',
                  'Se perderá el progreso de este dispositivo. Esta cuenta de invitado no se puede recuperar.',
                )
              : _text(
                  'Your game stays saved in the cloud. You can sign in with this Google account again later.',
                  'Tu partida queda guardada en la nube. Puedes volver a entrar con esta cuenta de Google cuando quieras.',
                ),
          textAlign: TextAlign.center,
        ),
        actions: [
          WoodPlaqueDialogButton(
            label: _text('Cancel', 'Cancelar'),
            onPressed: () => Navigator.pop(context, false),
          ),
          WoodPlaqueDialogButton(
            label: _text('Sign out', 'Cerrar sesión'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await _signOutAndStartNewGame();
    if (error != null && mounted) WoodPlaqueSnackBar.show(context, error);
  }

  /// Cerrar sesión: termina la sesión de este dispositivo y empieza una partida
  /// nueva como invitado. La cuenta de Google y su partida en la nube no se tocan.
  Future<String?> _signOutAndStartNewGame() async {
    final previous = _game;
    final store = _store;
    final inventory = _communityInventory;
    if (previous == null || store == null || inventory == null || _resetting) {
      return _text(
        'The game is not ready yet.',
        'El juego todavía no está listo.',
      );
    }
    final user = SupabaseService.client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      // Invitado: sus mascotas regresan para dejar de generar. El avance ya
      // ganado queda en Comunidad. Si no hay red, no se cierra la sesión.
      if (SupabaseConfig.configured) {
        try {
          await inventory.recallAllPets();
        } catch (error, stackTrace) {
          debugPrint('[COMMUNITY][SIGN_OUT] $error');
          debugPrintStack(stackTrace: stackTrace);
          return _text(
            'Could not bring your community pets back. Try again before signing out.',
            'No se pudieron regresar tus mascotas de Comunidad. Inténtalo otra vez antes de cerrar sesión.',
          );
        }
      }
    } else {
      // Cuenta de Google: guarda lo último antes de cerrar sesión. Sus mascotas
      // siguen trabajando en el servidor hasta su hora de regreso.
      await _syncCloudSave(force: true);
      final status = _cloudSaveStatus.value;
      // idle: no hay nada que guardar (partida vacía y sin copia en la nube).
      if (status != PlayerSaveCloudStatus.synced &&
          status != PlayerSaveCloudStatus.idle) {
        return _text(
          'Could not save to the cloud. Try again before signing out.',
          'No se pudo guardar en la nube. Inténtalo otra vez antes de cerrar sesión.',
        );
      }
    }
    try {
      // Cierre propio: no es que otro dispositivo haya cerrado la sesión.
      _lastCloudSaveAuthUserId = null;
      await SupabaseService.client.auth.signOut(scope: SignOutScope.local);
      await FilePlayerSaveSyncMetadataRepository(store.directory).clear();
      // Primero la sesión de invitado nueva: si algo falla después, no queda sin sesión.
      await AuthService.ensureSession();
      await _startFreshRun(previous);
      _setCloudSaveStatus(PlayerSaveCloudStatus.idle);
      return null;
    } catch (error, stackTrace) {
      debugPrint('[AUTH][SIGN_OUT] $error');
      debugPrintStack(stackTrace: stackTrace);
      return _text(
        'Could not sign out. Try again.',
        'No se pudo cerrar sesión. Inténtalo otra vez.',
      );
    }
  }

  /// Igual que reiniciar la partida: progreso nuevo guardado en ambos slots.
  Future<void> _startFreshRun(FactoryGame previous) async {
    final fresh = Progress(balance: previous.progress.balance)
      ..language = previous.progress.language
      ..appearance = previous.progress.appearance;
    setState(() => _resetting = true);
    previous.pauseEngine();
    try {
      // Un jugador nuevo no hereda las distribuciones de Home del anterior.
      await HomeLayoutRepository(_store!.directory).clearLocalLayouts();
      await _store!.save(fresh);
      if (!mounted) return;
      final game = FactoryGame(fresh, onEconomyChanged: _refresh)
        ..pauseEngine();
      setState(() {
        _install(game);
        _saveFailed = false;
      });
      await _store!.save(fresh);
    } finally {
      if (mounted) {
        setState(() => _resetting = false);
        _syncEngine();
        _scheduleCompletion();
        _schedulePetCelebration();
        _communityCompletionAvailable();
        unawaited(_syncCommunityPets(refresh: true));
      }
    }
  }

  void _showProfile() {
    showDialog<void>(
      context: context,
      builder: (_) => PlayerProfileDialog(
        cloudSaveStatus: _cloudSaveStatus,
        onSyncCloudSave: () => unawaited(_syncCloudSave(force: true)),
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
      child: CustomPaint(
        painter: widget.enabled ? null : const _BedShade(),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

/// Oscurece la madera del bancal cuando no alcanza para otra bola; el pasto de
/// alrededor queda igual que el resto del fondo.
class _BedShade extends CustomPainter {
  const _BedShade();

  @override
  void paint(Canvas canvas, Size size) {
    final shade = Paint()..color = const Color(0x20000000);
    for (final part in PlantingBed.woodIn(size)) {
      canvas.drawRect(part, shade);
    }
  }

  @override
  bool shouldRepaint(_BedShade old) => false;
}
