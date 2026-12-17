import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../shared/widgets/game_icons.dart';
import '../gacha/presentation/gacha_machine_editor.dart';
import 'scenario_editor_widgets.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../home/domain/home_simulation.dart';
import '../home/domain/home_territory.dart';
import '../factory/domain/progress.dart'
    show formatCoins, formatCoinsForPrice, formatCompactMoney;
import '../materials/domain/home_material.dart';
import '../materials/presentation/home_materials_panel.dart';
import '../shop/domain/building_shop_catalog.dart';
import '../friends/home_visitors.dart';
import '../social/social_sync.dart';
import '../pets/catalog/pet_catalog.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_dropdown.dart';
import '../../shared/widgets/wood_plaque_scrollbar.dart';
import '../../shared/widgets/wood_plaque_segmented_button.dart';
import '../../shared/widgets/wood_plaque_switch.dart';
import '../../shared/widgets/wood_plaque_snackbar.dart';
import '../../shared/widgets/wood_plaque_text_form_field.dart';
import '../../shared/widgets/wood_plaque_text.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import 'package:flutter/services.dart';

import 'scenario_catalog.dart';
import 'scenario_camera_viewport.dart';
import 'community_artwork_scenario_map.dart';
import 'scenario_asset_configuration_repository.dart';
import 'scenario_definition.dart';
import 'scenario_generation.dart';
import 'scenario_ground_backdrop.dart';
import 'home_layout_repository.dart';
import 'scenario_repository.dart';
import 'scenario_scene_view.dart';

class ScenarioEditorScreen extends StatefulWidget {
  const ScenarioEditorScreen({super.key, this.ownedPetIds = const {}})
    : profileDirectory = null,
      unlockedArtworkIds = const {},
      onHomeEnvironmentChanged = null,
      onHomeProgressChanged = null,
      homeSimulation = null,
      workingCommunityPetIds = null,
      loadVisitors = null,
      sync = null,
      active = true,
      previewing = false,
      onPreviewChanged = null;

  const ScenarioEditorScreen.home({
    super.key,
    required this.profileDirectory,
    required this.unlockedArtworkIds,
    required this.homeSimulation,
    required this.workingCommunityPetIds,
    required this.active,
    this.loadVisitors,
    this.sync,
    this.onHomeEnvironmentChanged,
    this.onHomeProgressChanged,
    this.previewing = false,
    this.onPreviewChanged,
  }) : ownedPetIds = const {},
       assert(profileDirectory != null);

  /// Mascotas del jugador, para probar cómo se ve un objeto junto a una.
  final Set<String> ownedPetIds;

  final Directory? profileDirectory;
  final Set<String> unlockedArtworkIds;
  final ValueChanged<String>? onHomeEnvironmentChanged;
  final VoidCallback? onHomeProgressChanged;
  final HomeSimulation? homeSimulation;
  final ValueListenable<Set<String>>? workingCommunityPetIds;

  /// Amigos que están ahora en la casa.
  final Future<List<FriendVisitor>> Function()? loadVisitors;

  /// Avisa cuando llega alguien mientras se está en Home.
  final SocialSync? sync;
  final bool active;

  /// Vista de Home sin estorbos: solo el terreno y el ojito para salir. No se
  /// puede construir ni recoger nada.
  final bool previewing;
  final ValueChanged<bool>? onPreviewChanged;

  bool get isHomeLayoutEditor => profileDirectory != null;

  @override
  State<ScenarioEditorScreen> createState() => _ScenarioEditorScreenState();
}

class _ScenarioEditorScreenState extends State<ScenarioEditorScreen> {
  static const _undoHistoryLimit = 50;
  static const _undoCoalescingWindow = Duration(milliseconds: 500);

  final _uuid = Uuid();
  final _seedRandom = math.Random.secure();
  final _repository = ScenarioRepository();
  final _assetConfigurationRepository =
      ScenarioAssetConfigurationRepository.instance;
  HomeLayoutRepository? _homeRepository;
  final List<ScenarioDefinition> _undoHistory = [];
  List<ScenarioDefinition> _scenarios = [];
  Future<void> _autoSaveQueue = Future<void>.value();
  bool _movedSinceSave = false;

  /// Lado de las casillas de la cuadrícula (Home y Escenarios), en píxeles del
  /// mundo.
  static const _gridCell = 24.0;

  /// Distancia del dedo al punto base del objeto al empezar a arrastrarlo, para
  /// que no brinque hasta el dedo.
  Offset _grabOffset = Offset.zero;
  ScenarioDefinition? _scene;
  ScenarioDefinition? _savedScene;
  String? _selectedObjectId;

  /// Mascota de prueba y tamaño del objeto en la vista previa de la
  /// configuración; se conservan al pasar de un objeto a otro.
  PetDefinition? _previewPet;
  double _previewFill = .5;
  static const _minPreviewFill = .15;
  static const _maxPreviewFill = 1.0;
  DateTime? _lastUndoChangeAt;
  bool _showGuides = true;
  bool _loading = true;
  bool _hasUnsavedChanges = false;
  Object? _loadError;
  StateSetter? _dialogSetState;
  final _cameraController = ScenarioCameraController();
  String? _cameraSceneId;
  Size? _cameraWorldSize;
  Size? _cameraViewportSize;
  Size? _cameraAppliedViewportSize;
  ScenarioCameraSettings? _cameraSettings;
  bool _cameraInitialized = false;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  bool get _isHomeLayoutEditor => widget.isHomeLayoutEditor;

  final _visitors = HomeVisitors();
  var _loadingVisitors = false;
  var _boostedVisitors = 0;
  ScenarioDefinition? get _current => _scene;

  void _bindDialogState(BuildContext context, StateSetter setDialogState) {
    _dialogSetState = (update) {
      if (context.mounted) setDialogState(update);
    };
  }

  ScenarioObject? get _selectedObject {
    final id = _selectedObjectId;
    if (id == null) return null;
    for (final object in _current?.objects ?? const <ScenarioObject>[]) {
      if (object.id == id) return object;
    }
    return null;
  }

  void _updateEditorState(VoidCallback update) {
    if (!mounted) return;
    setState(update);
    _dialogSetState?.call(() {});
  }

  void _recordUndoSnapshot(ScenarioDefinition scene) {
    final now = DateTime.now();
    final lastChange = _lastUndoChangeAt;
    if (lastChange == null ||
        now.difference(lastChange) > _undoCoalescingWindow) {
      _undoHistory.add(scene);
      if (_undoHistory.length > _undoHistoryLimit) {
        _undoHistory.removeAt(0);
      }
    }
    _lastUndoChangeAt = now;
  }

  void _undoLastChange() {
    final current = _current;
    if (current == null || _undoHistory.isEmpty) return;
    final snapshot = _undoHistory.removeLast();
    for (final assetId in _changedConfigurationAssetIds(current, snapshot)) {
      final previousObject = _firstObjectForAsset(snapshot, assetId);
      if (previousObject != null) {
        _assetConfigurationRepository.setConfiguration(
          assetId,
          ScenarioAssetConfiguration.fromObject(previousObject),
        );
      }
    }
    final previous = _assetConfigurationRepository.applyTo(snapshot);
    final savedScene = _savedScene == null
        ? null
        : _assetConfigurationRepository.applyTo(_savedScene!);
    final scenes = [
      for (final scene in _scenarios)
        _assetConfigurationRepository.applyTo(scene),
    ];
    _lastUndoChangeAt = null;
    _updateEditorState(() {
      _scene = previous;
      _savedScene = savedScene;
      _scenarios = [
        for (final scene in scenes)
          if (scene.id != current.id && scene.id != previous.id) scene,
        previous,
      ];
      final selectedObjectId = _selectedObjectId;
      if (selectedObjectId != null &&
          !previous.objects.any((object) => object.id == selectedObjectId)) {
        _selectedObjectId = null;
      }
      _hasUnsavedChanges = !_sameSceneData(previous, savedScene);
    });
    if (_isHomeLayoutEditor && current.groundAsset != previous.groundAsset) {
      widget.onHomeEnvironmentChanged?.call(previous.groundAsset);
    }
    unawaited(_assetConfigurationRepository.flush());
    _autoSaveHome();
  }

  @override
  void initState() {
    super.initState();
    final profileDirectory = widget.profileDirectory;
    if (profileDirectory != null) {
      _homeRepository = HomeLayoutRepository(profileDirectory);
    }
    _loadScenarios();
    widget.sync?.addListener(_synced);
    if (widget.active) unawaited(_welcomeVisitors());
  }

  @override
  void didUpdateWidget(covariant ScenarioEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_welcomeVisitors());
    final profileChanged =
        oldWidget.profileDirectory?.path != widget.profileDirectory?.path;
    final unlocksChanged =
        oldWidget.unlockedArtworkIds.length !=
            widget.unlockedArtworkIds.length ||
        !oldWidget.unlockedArtworkIds.containsAll(widget.unlockedArtworkIds);
    if (profileChanged) {
      final profileDirectory = widget.profileDirectory;
      _homeRepository = profileDirectory == null
          ? null
          : HomeLayoutRepository(profileDirectory);
    }
    if (_isHomeLayoutEditor &&
        (profileChanged || (unlocksChanged && !_hasUnsavedChanges))) {
      _loading = true;
      _loadError = null;
      _loadScenarios();
    }
  }

  @override
  void dispose() {
    _dialogSetState = null;
    unawaited(_assetConfigurationRepository.flush());
    _cameraController.dispose();
    widget.sync?.removeListener(_synced);
    _visitors.dispose();
    super.dispose();
  }

  Future<void> _loadScenarios() async {
    try {
      final homeRepository = _homeRepository;
      final scenes = homeRepository == null
          ? await _repository.loadAvailable()
          : await homeRepository.loadLayouts(
              unlockedArtworkIds: widget.unlockedArtworkIds,
              unlockedLocalObjectAssetIds:
                  widget.homeSimulation?.placeableAssetIds ?? const {},
            );
      final selectedLayoutId = homeRepository == null
          ? null
          : await homeRepository.loadSelectedLayoutId();
      if (!mounted) return;
      final homeSimulation = widget.homeSimulation;
      if (homeRepository != null && homeSimulation != null) {
        final progress = homeSimulation.progress;
        final requiredLevel = HomeTerritory.levelRequiredBy(scenes);
        if (progress.needsHomeLandProgressMigration) {
          final migratedLevel = math.max(
            HomeTerritory.levelPreservingPreviousArea(
              homeLayoutWorldSize,
              progress.homeLandExpansionLevel,
            ),
            requiredLevel,
          );
          homeSimulation.migrateHomeLandProgress(
            level: migratedLevel,
            purchasedExpansionCount: progress.homeLandExpansionPurchaseCount,
          );
          widget.onHomeProgressChanged?.call();
        } else if (!progress.hasHomeLandProgress) {
          homeSimulation.initializeHomeLandProgress(requiredLevel);
          widget.onHomeProgressChanged?.call();
        }
      }
      var selectedScene = scenes.isEmpty ? null : scenes.first;
      for (final candidate in scenes) {
        if (candidate.id == selectedLayoutId) selectedScene = candidate;
      }
      if (selectedScene != null) {
        await Future.wait([
          ScenarioGroundBackdrop.prepareAsset(
            context,
            selectedScene.groundAsset,
          ),
          ScenarioSceneView.prepareGroundAsset(selectedScene.groundAsset),
        ]);
        if (!mounted) return;
      }
      _undoHistory.clear();
      _lastUndoChangeAt = null;
      _savedScene = selectedScene;
      _updateEditorState(() {
        _scenarios = scenes;
        _scene = selectedScene;
        _selectedObjectId = null;
        _hasUnsavedChanges = false;
        _loading = false;
      });
      if (selectedScene != null) {
        widget.onHomeEnvironmentChanged?.call(selectedScene.groundAsset);
      }
    } catch (error) {
      if (!mounted) return;
      _updateEditorState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  void _scheduleCameraReset(ScenarioDefinition scene, Size viewportSize) {
    final sameCamera =
        _cameraSceneId == scene.id &&
        _cameraWorldSize == scene.worldSize &&
        _cameraSettings?.minZoom == scene.camera.minZoom &&
        _cameraSettings?.initialZoom == scene.camera.initialZoom &&
        _cameraSettings?.maxZoom == scene.camera.maxZoom;
    if (sameCamera && _cameraViewportSize == viewportSize) {
      return;
    }
    final preserveView = _cameraInitialized && sameCamera;
    _cameraSceneId = scene.id;
    _cameraWorldSize = scene.worldSize;
    _cameraViewportSize = viewportSize;
    _cameraSettings = scene.camera;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _cameraSceneId != scene.id ||
          _cameraWorldSize != scene.worldSize ||
          _cameraViewportSize != viewportSize ||
          _cameraSettings?.minZoom != scene.camera.minZoom ||
          _cameraSettings?.initialZoom != scene.camera.initialZoom ||
          _cameraSettings?.maxZoom != scene.camera.maxZoom) {
        return;
      }
      _cameraController.configureBounds(
        worldSize: scene.worldSize,
        viewportSize: viewportSize,
      );
      final previousViewportSize = _cameraAppliedViewportSize;
      _cameraController.value = preserveView && previousViewportSize != null
          ? ScenarioCameraViewport.preserveViewportCenter(
              _cameraController,
              previousViewportSize,
              viewportSize,
              scene.worldSize,
            )
          : ScenarioCameraViewport.transformForZoom(
              scene.worldSize,
              viewportSize,
              scene.camera.initialZoom,
            );
      _cameraAppliedViewportSize = viewportSize;
      _cameraInitialized = true;
    });
  }

  void _replaceScene(ScenarioDefinition next) {
    final previous = _scene;
    if (previous != null && !identical(previous, next)) {
      _recordUndoSnapshot(previous);
    }
    _updateEditorState(() {
      _scene = next;
      _hasUnsavedChanges = !_sameSceneData(next, _savedScene);
      _scenarios = [
        for (final scene in _scenarios)
          if (scene.id != next.id) scene,
        next,
      ];
    });
    if (_isHomeLayoutEditor && previous?.groundAsset != next.groundAsset) {
      widget.onHomeEnvironmentChanged?.call(next.groundAsset);
    }
  }

  bool _sameSceneData(ScenarioDefinition? first, ScenarioDefinition? second) {
    if (first == null || second == null) return first == second;
    return jsonEncode(first.toJson()) == jsonEncode(second.toJson());
  }

  Set<String> _changedConfigurationAssetIds(
    ScenarioDefinition current,
    ScenarioDefinition previous,
  ) {
    final assetIds = {
      for (final object in current.objects) object.assetId,
      for (final object in previous.objects) object.assetId,
    };
    return {
      for (final assetId in assetIds)
        if (_firstObjectForAsset(current, assetId) != null &&
            _firstObjectForAsset(previous, assetId) != null &&
            _configurationJson(_firstObjectForAsset(current, assetId)) !=
                _configurationJson(_firstObjectForAsset(previous, assetId)))
          assetId,
    };
  }

  String? _configurationJson(ScenarioObject? object) => object == null
      ? null
      : jsonEncode(ScenarioAssetConfiguration.fromObject(object).toJson());

  void _updateObject(
    String id,
    ScenarioObject Function(ScenarioObject) update,
  ) {
    final scene = _current;
    if (scene == null) return;
    _replaceScene(
      scene.copyWith(
        objects: [
          for (final object in scene.objects)
            if (object.id == id) update(object) else object,
        ],
      ),
    );
  }

  void _updateAssetConfiguration(
    ScenarioObject source,
    ScenarioObject Function(ScenarioObject) update,
  ) {
    final scene = _current;
    if (scene == null) return;
    final configured = update(source);
    _assetConfigurationRepository.setConfiguration(
      source.assetId,
      ScenarioAssetConfiguration.fromObject(configured),
    );
    _recordUndoSnapshot(scene);
    final updatedScenes = [
      for (final item in _scenarios)
        _assetConfigurationRepository.applyTo(item),
    ];
    final updatedScene = _assetConfigurationRepository.applyTo(scene);
    final savedScene = _savedScene == null
        ? null
        : _assetConfigurationRepository.applyTo(_savedScene!);
    _updateEditorState(() {
      _scene = updatedScene;
      _savedScene = savedScene;
      _scenarios = [
        for (final item in updatedScenes)
          if (item.id != updatedScene.id) item,
        updatedScene,
      ];
      _hasUnsavedChanges = !_sameSceneData(updatedScene, savedScene);
    });
  }

  void _updateAssetVariantConfiguration(
    String assetId,
    ScenarioVariantConfiguration configuration,
  ) {
    final scene = _current;
    if (scene == null) return;
    final variants = {...scene.assetVariants};
    if (configuration.assetIds.isEmpty && configuration.positionJitter <= 0) {
      variants.remove(assetId);
    } else {
      variants[assetId] = configuration;
    }
    _replaceScene(
      scene.copyWith(
        assetVariants: variants,
        objects: [
          for (final object in scene.objects)
            if (object.assetId != assetId)
              object
            else
              object.copyWith(
                variantAssetIds: configuration.assetIds,
                positionJitter: configuration.positionJitter,
              ),
        ],
      ),
    );
  }

  ScenarioObject? _firstObjectForAsset(
    ScenarioDefinition scene,
    String assetId,
  ) {
    for (final object in scene.objects) {
      if (object.assetId == assetId) return object;
    }
    return null;
  }

  Offset _currentCameraCenterInWorld(ScenarioDefinition scene) {
    final worldSize = scene.worldSize;
    final viewportSize = _cameraAppliedViewportSize;
    if (!_cameraInitialized || viewportSize == null || viewportSize.isEmpty) {
      return Offset(worldSize.width / 2, worldSize.height / 2);
    }

    final center = _cameraController.toScene(
      Offset(viewportSize.width / 2, viewportSize.height / 2),
    );
    return Offset(
      center.dx.clamp(0, worldSize.width).toDouble(),
      center.dy.clamp(0, worldSize.height).toDouble(),
    );
  }

  bool _addObject(ScenarioAssetDefinition asset) {
    final scene = _current;
    if (scene == null) return false;
    if (_isHomeLayoutEditor &&
        _availableHomeConstructionCopies(asset.id) <= 0) {
      return false;
    }
    var index = 1;
    var id = '${asset.id}_$index';
    while (scene.objects.any((object) => object.id == id)) {
      id = '${asset.id}_${++index}';
    }
    final template = _firstObjectForAsset(scene, asset.id);
    final configuration =
        scene.assetConfigurations[asset.id] ??
        _assetConfigurationRepository.configurationFor(asset.id);
    final variantConfiguration = scene.assetVariants[asset.id];
    var anchor = _currentCameraCenterInWorld(scene);
    anchor = _isHomeLayoutEditor
        ? _freeSpotNear(
            anchor,
            scene,
            height: asset.logicalHeight * configuration.scale,
            anchorX: configuration.anchorX,
            anchorY: configuration.anchorY,
          )
        : _snapToGrid(anchor);
    final x = anchor.dx / scene.worldSize.width;
    final y = anchor.dy / scene.worldSize.height;
    final blocks = configuration.blocksMovement;
    final collision = configuration.collisionAt(x, y);
    final object = ScenarioObject(
      id: id,
      assetId: asset.id,
      x: x,
      y: y,
      scale: configuration.scale,
      anchorX: configuration.anchorX,
      anchorY: configuration.anchorY,
      kind: configuration.kind,
      depthMode: configuration.depthMode,
      depthOffset: configuration.depthOffset,
      collision: collision,
      blocksMovement: blocks,
      variantAssetIds:
          variantConfiguration?.assetIds ??
          template?.variantAssetIds ??
          const [],
      positionJitter:
          variantConfiguration?.positionJitter ?? template?.positionJitter ?? 0,
    );
    if (_isHomeLayoutEditor &&
        !HomeTerritory.containsObject(
          object,
          scene.worldSize,
          widget.homeSimulation?.homeLandExpansionLevel.value ?? 0,
        )) {
      _showMessage(
        _spanish
            ? 'Desplaza la cámara al terreno desbloqueado para colocar el objeto.'
            : 'Move the camera to unlocked land to place this object.',
      );
      return false;
    }
    _replaceScene(scene.copyWith(objects: [...scene.objects, object]));
    _updateEditorState(() => _selectedObjectId = id);
    // En Home, construir guarda la distribución al momento para que el objeto
    // empiece a producir enseguida.
    _autoSaveHome();
    return true;
  }

  void _duplicateSelectedObject() {
    final scene = _current;
    final object = _selectedObject;
    if (scene == null || object == null) return;
    var suffix = 2;
    var id = '${object.id}_copy';
    while (scene.objects.any((item) => item.id == id)) {
      id = '${object.id}_copy${suffix++}';
    }
    final cameraCenter = _snapToGrid(_currentCameraCenterInWorld(scene));
    final x = cameraCenter.dx / scene.worldSize.width;
    final y = cameraCenter.dy / scene.worldSize.height;
    final dx = x - object.x;
    final dy = y - object.y;
    final copy = object.copyWith(
      id: id,
      x: x,
      y: y,
      collision: object.collision == null
          ? null
          : ScenarioRect(
              object.collision!.x + dx,
              object.collision!.y + dy,
              object.collision!.width,
              object.collision!.height,
            ),
    );
    if (_isHomeLayoutEditor &&
        !HomeTerritory.containsObject(
          copy,
          scene.worldSize,
          widget.homeSimulation?.homeLandExpansionLevel.value ?? 0,
        )) {
      _showMessage(
        _spanish
            ? 'Desplaza la cámara al terreno desbloqueado para duplicar el objeto.'
            : 'Move the camera to unlocked land to duplicate this object.',
      );
      return;
    }
    _replaceScene(scene.copyWith(objects: [...scene.objects, copy]));
    _updateEditorState(() => _selectedObjectId = id);
  }

  void _deleteSelectedObject() {
    final scene = _current;
    final selectedId = _selectedObjectId;
    if (scene == null || selectedId == null) return;
    _replaceScene(
      scene.copyWith(
        objects: scene.objects
            .where((object) => object.id != selectedId)
            .toList(growable: false),
      ),
    );
    _updateEditorState(() => _selectedObjectId = null);
    _autoSaveHome();
  }

  Widget _dialogScrollbar(ScrollController controller, Widget child) =>
      WoodPlaqueScrollbar(controller: controller, child: child);

  Future<void> _openConstructorDialog() async {
    if (_current == null) return;
    final screenSize = MediaQuery.sizeOf(context);
    final dialogHeight = math.min(760.0, screenSize.height - 48).toDouble();
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            _bindDialogState(dialogContext, setDialogState);
            final scene = _current;
            if (scene == null) return const SizedBox.shrink();
            return BounceDialog(
              maxWidth: 720,
              maxHeight: dialogHeight,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: dialogHeight,
                child: Stack(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: BounceDialogTitle(
                                  child: Text(
                                    _spanish ? 'Constructor' : 'Builder',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(
                                width: BounceDialogCloseButton.buttonDimension,
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: _dialogScrollbar(
                            scrollController,
                            ListView(
                              controller: scrollController,
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                20,
                              ),
                              children: [
                                _environmentSelector(scene),
                                const SizedBox(height: 8),
                                const Divider(height: 28),
                                _constructorContentSections(dialogContext),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    BounceDialogCloseButton(
                      tooltip: _spanish ? 'Cerrar' : 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = null;
      scrollController.dispose();
    }
  }

  List<ScenarioObjectCategory> get _constructorCategories {
    if (!_isHomeLayoutEditor) return scenarioObjectCategories;
    final availability = _homeConstructionAvailability;
    final assetIds = <String>{
      for (final entry in availability.entries)
        if (entry.value > 0 && scenarioAssetById(entry.key) != null) entry.key,
    }.toList(growable: false);
    if (assetIds.isEmpty) return const [];
    return [
      ScenarioObjectCategory(
        id: 'home_constructions',
        nameEs: 'Construcciones',
        nameEn: 'Constructions',
        assetIds: assetIds,
      ),
    ];
  }

  Widget _constructorContentSections(BuildContext dialogContext) {
    Widget buildSections() {
      final categories = _constructorCategories;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isHomeLayoutEditor && categories.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _homeConstructionAvailability.isEmpty
                    ? (_spanish
                          ? 'Completa una construcción comunitaria para obtener un objeto y colocarlo en tu Home.'
                          : 'Complete a community construction to get an object for your Home.')
                    : (_spanish
                          ? 'Ya colocaste las construcciones disponibles en tus distribuciones.'
                          : 'You have placed all available constructions in your layouts.'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final category in categories)
            _objectCategorySection(category, dialogContext),
          if (_isHomeLayoutEditor) _shopSection(),
        ],
      );
    }

    final simulation = widget.homeSimulation;
    if (!_isHomeLayoutEditor || simulation == null) return buildSections();
    return ListenableBuilder(
      listenable: Listenable.merge([
        simulation.unlockedHomeObjects,
        simulation.materialsChanged,
      ]),
      builder: (context, _) => buildSections(),
    );
  }

  /// Bloque "Tienda" del constructor de Home: cada toque compra una copia con
  /// diamantes, que queda disponible en "Construcciones" para colocarla.
  Widget _shopSection() {
    final simulation = widget.homeSimulation;
    if (simulation == null) return const SizedBox.shrink();
    final items = [
      for (final building in buildingShopCatalog)
        if (scenarioAssetById(building.assetId) case final asset?)
          (building: building, asset: asset),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    const tileSize = WoodPlaqueConfig.homeConstructorObjectSize;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_spanish ? 'Tienda' : 'Shop', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WoodPlaqueButton(
                          key: ValueKey('shop-${item.building.assetId}'),
                          tooltip: item.asset.name(_spanish),
                          onPressed:
                              simulation.progress.canAfford(item.building)
                              ? () => _buyBuilding(item.building, item.asset)
                              : null,
                          size: tileSize,
                          variant: WoodPlaqueConfig.editorAction,
                          child: _assetThumbnail(
                            item.asset,
                            size: tileSize.squareSide,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              HomeMaterial.diamante.asset,
                              width: 18,
                              height: 18,
                              filterQuality: FilterQuality.medium,
                              semanticLabel: HomeMaterial.diamante.name(
                                _spanish,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              formatCompactMoney(item.building.cost),
                              style: textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _buyBuilding(
    ShopBuilding building,
    ScenarioAssetDefinition asset,
  ) async {
    final cost =
        '${formatCompactMoney(building.cost)} '
        '${HomeMaterial.diamante.name(_spanish).toLowerCase()}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        title: Text(
          _spanish ? '¿Comprar?' : 'Buy?',
          textAlign: TextAlign.center,
        ),
        content: Text(
          _spanish
              ? '${asset.name(true)} por $cost.'
              : '${asset.name(false)} for $cost.',
          textAlign: TextAlign.center,
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            image: GameIcon.check,
            label: _spanish ? 'Comprar' : 'Buy',
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!(widget.homeSimulation?.buyBuilding(building) ?? false)) return;
    widget.onHomeProgressChanged?.call();
    _updateEditorState(() {});
    _showMessage(
      _spanish
          ? 'Compraste: ${asset.name(true)}. Está en Construcciones.'
          : 'Bought: ${asset.name(false)}. Find it under Constructions.',
    );
  }

  Map<String, int> get _homeConstructionAvailability {
    final grantedByAsset = <String, int>{};
    for (final entry
        in CommunityArtworkScenarioMap
            .constructionAssetIdsByArtworkId
            .entries) {
      if (widget.unlockedArtworkIds.contains(entry.key) &&
          scenarioAssetById(entry.value) != null) {
        grantedByAsset.update(
          entry.value,
          (quantity) => quantity + 1,
          ifAbsent: () => 1,
        );
      }
    }

    for (final assetId
        in widget.homeSimulation?.unlockedHomeObjectAssetIds ??
            const <String>{}) {
      if (scenarioAssetById(assetId) != null) {
        grantedByAsset.update(
          assetId,
          (quantity) => quantity + 1,
          ifAbsent: () => 1,
        );
      }
    }

    // Lo comprado en la Tienda: tantas copias como compras.
    for (final entry
        in widget.homeSimulation?.progress.boughtBuildings.entries ??
            const <MapEntry<String, int>>[]) {
      if (scenarioAssetById(entry.key) != null) {
        grantedByAsset.update(
          entry.key,
          (quantity) => quantity + entry.value,
          ifAbsent: () => entry.value,
        );
      }
    }

    final placedByAsset = <String, int>{};
    for (final layout in _scenarios) {
      for (final object in layout.objects) {
        if (grantedByAsset.containsKey(object.assetId)) {
          placedByAsset.update(
            object.assetId,
            (quantity) => quantity + 1,
            ifAbsent: () => 1,
          );
        }
      }
    }

    return {
      for (final entry in grantedByAsset.entries)
        entry.key: math
            .max(0, entry.value - (placedByAsset[entry.key] ?? 0))
            .toInt(),
    };
  }

  int _availableHomeConstructionCopies(String assetId) =>
      _homeConstructionAvailability[assetId] ?? 0;

  Widget _objectCategorySection(
    ScenarioObjectCategory category,
    BuildContext dialogContext,
  ) {
    final assets = category.assetIds
        .map(scenarioAssetById)
        .whereType<ScenarioAssetDefinition>()
        .toList(growable: false);
    if (assets.isEmpty) return const SizedBox.shrink();
    final objectTileSize = _isHomeLayoutEditor
        ? WoodPlaqueConfig.homeConstructorObjectSize
        : WoodPlaqueSize.medium;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.name(_spanish),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final group in _constructorAssetGroups(category, assets)) ...[
            if (group.nameEs != category.nameEs ||
                group.nameEn != category.nameEn)
              Text(
                _spanish ? group.nameEs : group.nameEn,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            const SizedBox(height: 4),
            SizedBox(
              height: objectTileSize.squareSide,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: group.assets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final asset = group.assets[index];
                  final availableCount = _isHomeLayoutEditor
                      ? _availableHomeConstructionCopies(asset.id)
                      : null;
                  final button = WoodPlaqueButton(
                    tooltip: asset.name(_spanish),
                    onPressed: () {
                      if (availableCount == 0) return;
                      if (_addObject(asset)) Navigator.pop(dialogContext);
                    },
                    // En el editor de escenarios, mantener pulsado abre la
                    // configuración sin colocarlo.
                    onLongPress: _isHomeLayoutEditor
                        ? null
                        : () async {
                            final placed = await _openAssetSettingsDialog(
                              asset.id,
                              canPlace: true,
                            );
                            if (placed && dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          },
                    size: objectTileSize,
                    variant: WoodPlaqueConfig.editorAction,
                    child: _assetThumbnail(
                      asset,
                      size: objectTileSize.squareSide,
                    ),
                  );
                  if (!_isHomeLayoutEditor || availableCount == null) {
                    return button;
                  }
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      button,
                      Positioned(
                        top: 2,
                        right: -4,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 24),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: FactoryPalette.woodShadow.withValues(
                              alpha: .9,
                            ),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: FactoryPalette.plaqueMuted,
                              width: 1,
                            ),
                          ),
                          child: Text(
                            '$availableCount',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: FactoryPalette.plaqueText,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  List<({String nameEs, String nameEn, List<ScenarioAssetDefinition> assets})>
  _constructorAssetGroups(
    ScenarioObjectCategory category,
    List<ScenarioAssetDefinition> assets,
  ) {
    List<ScenarioAssetDefinition> withPrefix(String prefix) => assets
        .where(
          (asset) => asset.id == prefix || asset.id.startsWith('${prefix}_'),
        )
        .toList(growable: false);

    List<({String nameEs, String nameEn, String prefix})> groups;
    switch (category.id) {
      case 'trees':
        groups = [
          (nameEs: 'Sakura', nameEn: 'Sakura', prefix: 'sakura'),
          (nameEs: 'Pinos', nameEn: 'Pines', prefix: 'pine_tree'),
          (nameEs: 'Sauces', nameEn: 'Willows', prefix: 'weeping_willow'),
          (nameEs: 'Manzanos', nameEn: 'Apple trees', prefix: 'apple_tree'),
          (nameEs: 'Abedules', nameEn: 'Birch trees', prefix: 'birch_tree'),
          (nameEs: 'Robles', nameEn: 'Oak trees', prefix: 'oak_tree'),
        ];
      case 'lanterns':
        groups = [
          (nameEs: 'Pequeños', nameEn: 'Small', prefix: 'lantern_small'),
          (nameEs: 'Medianos', nameEn: 'Medium', prefix: 'lantern_medium'),
        ];
      case 'rocks':
        groups = [
          (nameEs: 'Pequeñas', nameEn: 'Small', prefix: 'rock_small'),
          (nameEs: 'Medianas', nameEn: 'Medium', prefix: 'rock_medium'),
        ];
      case 'beds':
        groups = [
          (nameEs: 'Hámsters', nameEn: 'Hamsters', prefix: 'hamster'),
          (nameEs: 'Conejos', nameEn: 'Rabbits', prefix: 'rabbit'),
          (nameEs: 'Hurones', nameEn: 'Ferrets', prefix: 'ferret'),
          (nameEs: 'Gatos', nameEn: 'Cats', prefix: 'cat'),
        ];
      default:
        return [
          (
            nameEs: category.name(true),
            nameEn: category.name(false),
            assets: assets,
          ),
        ];
    }

    return [
      for (final group in groups)
        if (withPrefix(group.prefix).isNotEmpty)
          (
            nameEs: group.nameEs,
            nameEn: group.nameEn,
            assets: withPrefix(group.prefix),
          ),
    ];
  }

  void _onCanvasTap(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final object = _hitObject(position, scene);
    _updateEditorState(() => _selectedObjectId = object?.id);
  }

  /// Mantener pulsado un objeto abre su configuración.
  void _onCanvasLongPress(Offset position) {
    if (_isHomeLayoutEditor) return;
    final scene = _current;
    if (scene == null) return;
    final object = _hitObject(position, scene);
    if (object == null) return;
    _updateEditorState(() => _selectedObjectId = object.id);
    unawaited(_openAssetSettingsDialog(object.assetId));
  }

  void _onCanvasDrag(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final selectedObjectId = _selectedObjectId;
    if (selectedObjectId == null) return;
    final selected = _selectedObject;
    if (selected == null) return;
    final current = Offset(
      selected.x * scene.worldSize.width,
      selected.y * scene.worldSize.height,
    );
    var target = position + _grabOffset;
    // Un temblor del dedo no mueve el objeto.
    if ((target - current).distance < _gridCell / 2) return;
    target = _snapToGrid(target);
    final x = (target.dx / scene.worldSize.width).clamp(0.01, .99).toDouble();
    final y = (target.dy / scene.worldSize.height).clamp(0.01, .99).toDouble();
    _updateObject(selectedObjectId, (object) {
      final dx = x - object.x;
      final dy = y - object.y;
      final collision = object.collision;
      final moved = object.copyWith(
        x: x,
        y: y,
        collision: collision == null
            ? null
            : ScenarioRect(
                collision.x + dx,
                collision.y + dy,
                collision.width,
                collision.height,
              ),
      );
      if (_isHomeLayoutEditor &&
          !HomeTerritory.containsObject(
            moved,
            scene.worldSize,
            widget.homeSimulation?.homeLandExpansionLevel.value ?? 0,
          )) {
        return object;
      }
      // Los sprites se pueden encimar, pero no las bases (hitboxes).
      if (_isHomeLayoutEditor &&
          _hitboxClashes(moved, scene) &&
          !_hitboxClashes(object, scene)) {
        return object;
      }
      _movedSinceSave = true;
      return moved;
    });
  }

  void _onCanvasDragStart(Offset position) {
    _grabOffset = Offset.zero;
    final scene = _current;
    final selected = _selectedObject;
    if (scene == null || selected == null) return;
    _grabOffset =
        Offset(
          selected.x * scene.worldSize.width,
          selected.y * scene.worldSize.height,
        ) -
        position;
  }

  Offset _snapToGrid(Offset point) => Offset(
    (point.dx / _gridCell).round() * _gridCell,
    (point.dy / _gridCell).round() * _gridCell,
  );

  /// Si la base (hitbox) de [object] queda sobre la base de otro objeto. Los
  /// que dejan pasar (como los arcos) no cuentan.
  bool _hitboxClashes(ScenarioObject object, ScenarioDefinition scene) {
    if (!object.blocksMovement) return false;
    final rect = object.collisionRectIn(scene.worldSize);
    if (rect == null) return false;
    return scene.objects.any(
      (other) =>
          other.id != object.id &&
          other.blocksMovement &&
          (other.collisionRectIn(scene.worldSize)?.overlaps(rect) ?? false),
    );
  }

  /// Al soltar un objeto que se movió en Home, se guarda la distribución.
  void _onCanvasDragEnd() {
    if (!_movedSinceSave) return;
    _movedSinceSave = false;
    _autoSaveHome();
  }

  /// Guardado automático de Home (construir, mover, borrar, deshacer). Se hacen
  /// en fila para que dos guardados seguidos no escriban a la vez.
  void _autoSaveHome() {
    if (!_isHomeLayoutEditor) return;
    _autoSaveQueue = _autoSaveQueue.then((_) => _save(silent: true)).catchError(
      (Object error) {
        debugPrint('[HOME][LAYOUT] Autosave failed: $error');
      },
    );
  }

  /// Rectángulo del sprite de un objeto colocado, en coordenadas del mundo.
  Rect _spriteRect(
    Offset anchor,
    double height,
    double anchorX,
    double anchorY,
  ) => Rect.fromLTWH(
    anchor.dx - height * anchorX,
    anchor.dy - height * anchorY,
    height,
    height,
  );

  /// El sitio libre más cercano a [center] para un objeto nuevo: se busca en
  /// círculos cada vez más grandes, dentro del terreno desbloqueado y sin
  /// encimarse con lo ya colocado. Si no hay hueco, devuelve [center].
  Offset _freeSpotNear(
    Offset center,
    ScenarioDefinition scene, {
    required double height,
    required double anchorX,
    required double anchorY,
  }) {
    final world = scene.worldSize;
    final land = HomeTerritory.boundsForLevel(
      world,
      widget.homeSimulation?.homeLandExpansionLevel.value ?? 0,
    );
    final taken = <Rect>[
      for (final object in scene.objects)
        if (scenarioAssetById(object.assetId) case final other?)
          _spriteRect(
            Offset(object.x * world.width, object.y * world.height),
            other.logicalHeight * object.scale,
            object.anchorX,
            object.anchorY,
          ).deflate(other.logicalHeight * object.scale * .08),
    ];
    bool isFree(Offset anchor) {
      final rect = _spriteRect(anchor, height, anchorX, anchorY);
      return land.contains(rect.topLeft) &&
          land.contains(rect.bottomRight) &&
          !taken.any(rect.deflate(height * .08).overlaps);
    }

    final start = _snapToGrid(center);
    if (isFree(start)) return start;
    final step = math.max(_gridCell, height * .5);
    for (var ring = 1; ring <= 16; ring++) {
      final points = ring * 8;
      for (var index = 0; index < points; index++) {
        final angle = 2 * math.pi * index / points + math.pi / 2;
        final candidate = _snapToGrid(
          start +
              Offset(math.cos(angle), math.sin(angle)) *
                  (step * ring.toDouble()),
        );
        if (isFree(candidate)) return candidate;
      }
    }
    return start;
  }

  ScenarioObject? _hitObject(Offset point, ScenarioDefinition scene) {
    for (final object in scene.objects.reversed) {
      final asset = scenarioAssetById(object.assetId);
      if (asset == null) continue;
      final height = asset.logicalHeight * object.scale;
      final width = height;
      final rect = Rect.fromLTWH(
        object.x * scene.worldSize.width - width * object.anchorX,
        object.y * scene.worldSize.height - height * object.anchorY,
        width,
        height,
      );
      if (rect.inflate(6).contains(point)) return object;
    }
    return null;
  }

  /// Guarda la distribución en el dispositivo. [silent] omite el aviso de éxito
  /// (los errores se muestran siempre).
  Future<void> _save({bool silent = false}) async {
    final scene = _current;
    if (scene == null) return;
    await _assetConfigurationRepository.flush();
    final issues = [
      ...ScenarioValidator.validate(scene),
      ...await _repository.validateResources(scene),
    ];
    if (!mounted) return;
    if (issues.isNotEmpty) {
      _showMessage(issues.first.message(_spanish));
      return;
    }
    try {
      final homeRepository = _homeRepository;
      if (homeRepository == null) {
        await _repository.save(scene);
      } else {
        await homeRepository.save(
          scene,
          unlockedArtworkIds: widget.unlockedArtworkIds,
          unlockedLocalObjectAssetIds:
              widget.homeSimulation?.placeableAssetIds ?? const {},
          homeLandExpansionLevel:
              widget.homeSimulation?.homeLandExpansionLevel.value ?? 0,
        );
      }
      if (!mounted) return;
      if (_current?.id == scene.id) {
        _lastUndoChangeAt = null;
        _updateEditorState(() {
          _savedScene = scene;
          _hasUnsavedChanges = !_sameSceneData(_current, scene);
        });
      }
      if (!silent) {
        _showMessage(
          _isHomeLayoutEditor
              ? (_spanish
                    ? 'Distribución del Home guardada.'
                    : 'Home layout saved.')
              : (_spanish
                    ? 'Escenario guardado localmente.'
                    : 'Scenario saved locally.'),
        );
      }
    } catch (error) {
      if (!mounted) return;
      if (error is HomeTerritoryViolation) {
        _showMessage(
          _spanish
              ? 'No puedes guardar objetos en terreno bloqueado.'
              : 'Objects cannot be saved on locked land.',
        );
        return;
      }
      _showMessage(
        '${_spanish ? 'No se pudo guardar' : 'Could not save'}: $error',
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    WoodPlaqueSnackBar.show(context, message, replaceCurrent: true);
  }

  String _generateScenarioId() {
    var id = _uuid.v4();
    while (_scenarios.any((candidate) => candidate.id == id)) {
      id = _uuid.v4();
    }
    return id;
  }

  int _generateScenarioSeed() {
    var seed = _seedRandom.nextInt(0x7fffffff) + 1;
    while (_scenarios.any((candidate) => candidate.seed == seed)) {
      seed = _seedRandom.nextInt(0x7fffffff) + 1;
    }
    return seed;
  }

  Future<void> _duplicateScenario() async {
    if (_isHomeLayoutEditor) return;
    final scene = _current;
    if (scene == null) return;
    _replaceScene(
      scene.copyWith(
        id: _generateScenarioId(),
        name: '${scene.name} ${_spanish ? 'copia' : 'copy'}',
        seed: _generateScenarioSeed(),
      ),
    );
    await _save();
  }

  void _newScenario() {
    if (_isHomeLayoutEditor) return;
    final scene = _current;
    if (scene == null) return;
    _replaceScene(
      scene.copyWith(
        id: _generateScenarioId(),
        name: _spanish ? 'Nuevo escenario Sakura' : 'New Sakura scenario',
        seed: _generateScenarioSeed(),
        objects: const [],
        assetVariants: const {},
        variantsEnabled: false,
      ),
    );
    _updateEditorState(() => _selectedObjectId = null);
  }

  Future<void> _export() async {
    if (_isHomeLayoutEditor) return;
    final scene = _current;
    if (scene == null) return;
    const encoder = JsonEncoder.withIndent('  ');
    final contents = encoder.convert(scene.toJson());
    await showDialog<void>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(
          _spanish ? 'Exportar escenario JSON' : 'Export scenario JSON',
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              contents,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: contents));
              if (context.mounted) Navigator.pop(context);
              _showMessage(_spanish ? 'JSON copiado.' : 'JSON copied.');
            },
            icon: Icons.copy,
            label: _spanish ? 'Copiar' : 'Copy',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context),
            label: _spanish ? 'Cerrar' : 'Close',
          ),
        ],
      ),
    );
  }

  Future<void> _import() async {
    if (_isHomeLayoutEditor) return;
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(
          _spanish ? 'Importar escenario' : 'Import scenario',
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: controller,
            minLines: 8,
            maxLines: 16,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: _spanish
                  ? 'Pega aquí la definición JSON'
                  : 'Paste the JSON definition here',
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              final data = await Clipboard.getData('text/plain');
              controller.text = data?.text ?? '';
            },
            icon: Icons.content_paste,
            label: _spanish ? 'Pegar' : 'Paste',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context),
            label: _spanish ? 'Cancelar' : 'Cancel',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, controller.text),
            label: _spanish ? 'Importar' : 'Import',
          ),
        ],
      ),
    );
    controller.dispose();
    if (input == null) return;
    try {
      final scene = await _repository.importJson(input);
      _replaceScene(scene);
      _showMessage(
        _spanish
            ? 'Definición importada; guarda para conservarla.'
            : 'Definition imported; save to keep it.',
      );
    } catch (error) {
      _showMessage('${_spanish ? 'JSON no válido' : 'Invalid JSON'}: $error');
    }
  }

  Future<void> _openSceneSettingsDialog() async {
    if (_isHomeLayoutEditor) return;
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _bindDialogState(context, setDialogState);
            final scene = _current;
            if (scene == null) return const SizedBox.shrink();
            final screenSize = MediaQuery.sizeOf(context);
            return BounceDialog(
              maxWidth: 720,
              maxHeight: screenSize.height - 48,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: math.min(820.0, screenSize.height - 48).toDouble(),
                child: Stack(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: BounceDialogTitle(
                                  child: Text(
                                    _spanish
                                        ? 'Configuración del escenario'
                                        : 'Scenario settings',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(
                                width: BounceDialogCloseButton.buttonDimension,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _editorToolbar(),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: _dialogScrollbar(
                            scrollController,
                            _controlsPane(scene, scrollController),
                          ),
                        ),
                      ],
                    ),
                    BounceDialogCloseButton(
                      tooltip: _spanish ? 'Cerrar' : 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = null;
      scrollController.dispose();
    }
  }

  /// El objeto cuya configuración se edita: el primero colocado o, si aún no
  /// hay ninguno, uno imaginario en el centro con la configuración del recurso.
  ScenarioObject _configurationSubject(
    ScenarioDefinition scene,
    String assetId,
  ) {
    final placed = _firstObjectForAsset(scene, assetId);
    if (placed != null) return placed;
    final configuration = _assetConfigurationRepository.configurationFor(
      assetId,
    );
    final variants = scene.assetVariants[assetId];
    return ScenarioObject(
      id: '${assetId}_preview',
      assetId: assetId,
      x: .5,
      y: .5,
      scale: configuration.scale,
      anchorX: configuration.anchorX,
      anchorY: configuration.anchorY,
      kind: configuration.kind,
      depthMode: configuration.depthMode,
      depthOffset: configuration.depthOffset,
      collision: configuration.collisionAt(.5, .5),
      blocksMovement: configuration.blocksMovement,
      variantAssetIds: variants?.assetIds ?? const [],
      positionJitter: variants?.positionJitter ?? 0,
    );
  }

  /// Devuelve true si desde el diálogo se colocó el objeto en la escena.
  Future<bool> _openAssetSettingsDialog(
    String assetId, {
    bool canPlace = false,
  }) async {
    if (_isHomeLayoutEditor) return false;
    final parentSetDialogState = _dialogSetState;
    final scrollController = ScrollController();
    var placed = false;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _bindDialogState(context, setDialogState);
            final scene = _current;
            final asset = scenarioAssetById(assetId);
            if (scene == null || asset == null) return const SizedBox.shrink();
            final object = _configurationSubject(scene, assetId);
            final screenSize = MediaQuery.sizeOf(context);
            final dialogHeight = math
                .min(820.0, screenSize.height - 48)
                .toDouble();
            final previewHeight = math
                .min(400.0, math.max(280.0, dialogHeight * .48))
                .toDouble();
            return BounceDialog(
              maxWidth: 720,
              maxHeight: dialogHeight,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: dialogHeight,
                child: Stack(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: BounceDialogTitle(
                                  child: Text(
                                    asset.name(_spanish),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(
                                width: BounceDialogCloseButton.buttonDimension,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: SizedBox(
                            height: previewHeight,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _assetScenePreview(scene, object),
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: _previewControls(),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _woodSquareButton(
                                        tooltip: _spanish
                                            ? 'Importar configuración JSON'
                                            : 'Import object settings JSON',
                                        onPressed: () =>
                                            _importAssetConfiguration(assetId),
                                        icon: Icons.file_open_outlined,
                                      ),
                                      const SizedBox(width: 6),
                                      _woodSquareButton(
                                        tooltip: _spanish
                                            ? 'Exportar configuración JSON'
                                            : 'Export object settings JSON',
                                        onPressed: () =>
                                            _exportAssetConfiguration(assetId),
                                        icon: Icons.ios_share_rounded,
                                      ),
                                      const SizedBox(width: 6),
                                      _woodSquareButton(
                                        tooltip: _spanish
                                            ? 'Variantes gráficas'
                                            : 'Graphic variants',
                                        onPressed: () =>
                                            _openAssetVariantsDialog(
                                              assetId,
                                              dialogContext,
                                            ),
                                        icon: Icons.photo_library_outlined,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 20),
                        Expanded(
                          child: _dialogScrollbar(
                            scrollController,
                            ListView(
                              controller: scrollController,
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                              children: _assetConfigurationControls(
                                scene,
                                object,
                              ),
                            ),
                          ),
                        ),
                        if (canPlace)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                            child: WoodPlaqueDialogButton(
                              onPressed: () {
                                if (!_addObject(asset)) return;
                                placed = true;
                                unawaited(
                                  _assetConfigurationRepository.flush(),
                                );
                                Navigator.pop(dialogContext);
                              },
                              icon: Icons.add_location_alt_rounded,
                              label: _spanish
                                  ? 'Colocar en la escena'
                                  : 'Place in scene',
                            ),
                          ),
                      ],
                    ),
                    BounceDialogCloseButton(
                      tooltip: _spanish ? 'Cerrar' : 'Close',
                      onPressed: () {
                        unawaited(_assetConfigurationRepository.flush());
                        Navigator.pop(dialogContext);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = parentSetDialogState;
      parentSetDialogState?.call(() {});
      scrollController.dispose();
    }
    return placed;
  }

  Future<void> _openAssetVariantsDialog(
    String assetId,
    BuildContext parentDialogContext,
  ) async {
    final parentSetDialogState = _dialogSetState;
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (variantDialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _bindDialogState(context, setDialogState);
            final scene = _current;
            if (scene == null) return const SizedBox.shrink();
            final object = _configurationSubject(scene, assetId);
            final screenSize = MediaQuery.sizeOf(context);
            final dialogHeight = math
                .min(680.0, screenSize.height - 48)
                .toDouble();
            return BounceDialog(
              maxWidth: 720,
              maxHeight: dialogHeight,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: dialogHeight,
                child: Stack(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: BounceDialogTitle(
                                  child: Text(
                                    _spanish
                                        ? 'Variantes gráficas'
                                        : 'Graphic variants',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(
                                width: BounceDialogCloseButton.buttonDimension,
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: _dialogScrollbar(
                            scrollController,
                            ListView(
                              controller: scrollController,
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                20,
                              ),
                              children: _assetVariantControls(scene, object),
                            ),
                          ),
                        ),
                      ],
                    ),
                    BounceDialogCloseButton(
                      tooltip: _spanish ? 'Cerrar' : 'Close',
                      onPressed: () => Navigator.pop(variantDialogContext),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = parentSetDialogState;
      if (parentDialogContext.mounted) {
        parentSetDialogState?.call(() {});
      }
      scrollController.dispose();
    }
  }

  List<Widget> _assetVariantControls(
    ScenarioDefinition scene,
    ScenarioObject selected,
  ) {
    final variants =
        scene.assetVariants[selected.assetId] ??
        ScenarioVariantConfiguration(
          assetIds: selected.variantAssetIds,
          positionJitter: selected.positionJitter,
        );
    return [
      for (final category in scenarioObjectCategories)
        ..._assetVariantCategoryControls(category, selected, variants),
      _slider(
        label: _spanish ? 'Variación de posición' : 'Position variation',
        value: variants.positionJitter.clamp(0, .08).toDouble(),
        min: 0,
        max: .08,
        onChanged: (value) => _updateAssetVariantConfiguration(
          selected.assetId,
          ScenarioVariantConfiguration(
            assetIds: variants.assetIds,
            positionJitter: value,
          ),
        ),
      ),
    ];
  }

  List<Widget> _assetVariantCategoryControls(
    ScenarioObjectCategory category,
    ScenarioObject selected,
    ScenarioVariantConfiguration variants,
  ) {
    final assets = category.assetIds
        .map(scenarioAssetById)
        .whereType<ScenarioAssetDefinition>()
        .toList(growable: false);
    final groups = _constructorAssetGroups(category, assets)
        .map(
          (group) => (
            nameEs: group.nameEs,
            nameEn: group.nameEn,
            assets: group.assets
                .where((asset) => asset.id != selected.assetId)
                .toList(growable: false),
          ),
        )
        .where((group) => group.assets.isNotEmpty)
        .toList(growable: false);
    if (groups.isEmpty) return const [];

    final tileSize = WoodPlaqueSize.medium.squareSide;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              category.name(_spanish),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final group in groups) ...[
              if (group.nameEs != category.nameEs ||
                  group.nameEn != category.nameEn)
                Text(
                  _spanish ? group.nameEs : group.nameEn,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              const SizedBox(height: 4),
              SizedBox(
                height: tileSize,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: group.assets.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final asset = group.assets[index];
                    final isSelected = variants.assetIds.contains(asset.id);
                    return Semantics(
                      selected: isSelected,
                      child: WoodPlaqueButton(
                        tooltip: asset.name(_spanish),
                        onPressed: () {
                          final nextAssetIds = [...variants.assetIds];
                          if (isSelected) {
                            nextAssetIds.remove(asset.id);
                          } else {
                            nextAssetIds.add(asset.id);
                          }
                          _updateAssetVariantConfiguration(
                            selected.assetId,
                            ScenarioVariantConfiguration(
                              assetIds: nextAssetIds,
                              positionJitter: variants.positionJitter,
                            ),
                          );
                        },
                        size: WoodPlaqueSize.medium,
                        variant: WoodPlaqueConfig.editorAction,
                        child: SizedBox(
                          width: tileSize,
                          height: tileSize,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              _assetThumbnail(asset),
                              if (isSelected)
                                const Positioned(
                                  right: 0,
                                  top: 0,
                                  child: const GameIcon(GameIcon.check, size: 18),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    ];
  }

  Future<void> _exportAssetConfiguration(String assetId) async {
    await _assetConfigurationRepository.load();
    if (!mounted) return;
    final contents = _assetConfigurationRepository.exportJson(assetId);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        title: Text(
          _spanish
              ? 'Exportar configuración JSON'
              : 'Export object settings JSON',
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              contents,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: contents));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              _showMessage(_spanish ? 'JSON copiado.' : 'JSON copied.');
            },
            icon: Icons.copy,
            label: _spanish ? 'Copiar' : 'Copy',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(dialogContext),
            label: _spanish ? 'Cerrar' : 'Close',
          ),
        ],
      ),
    );
  }

  Future<void> _importAssetConfiguration(String assetId) async {
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        title: Text(
          _spanish
              ? 'Importar configuración JSON'
              : 'Import object settings JSON',
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: controller,
            minLines: 8,
            maxLines: 16,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: _spanish
                  ? 'Pega aquí la configuración JSON'
                  : 'Paste the JSON settings here',
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              final data = await Clipboard.getData('text/plain');
              controller.text = data?.text ?? '';
            },
            icon: Icons.content_paste,
            label: _spanish ? 'Pegar' : 'Paste',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(dialogContext),
            label: _spanish ? 'Cancelar' : 'Cancel',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            label: _spanish ? 'Importar' : 'Import',
          ),
        ],
      ),
    );
    controller.dispose();
    if (input == null || !mounted) return;
    try {
      final configuration = await _assetConfigurationRepository.importJson(
        input,
        targetAssetId: assetId,
      );
      final scene = _current;
      if (scene == null) return;
      final source = _configurationSubject(scene, assetId);
      final collision = configuration.collisionAt(source.x, source.y);
      _updateAssetConfiguration(
        source,
        (object) => object.copyWith(
          kind: configuration.kind,
          scale: configuration.scale,
          anchorX: configuration.anchorX,
          anchorY: configuration.anchorY,
          depthMode: configuration.depthMode,
          depthOffset: configuration.depthOffset,
          collision: collision,
          clearCollision: collision == null,
          blocksMovement: configuration.blocksMovement,
        ),
      );
      await _assetConfigurationRepository.flush();
      _showMessage(
        _spanish
            ? 'Configuración del objeto importada.'
            : 'Object settings imported.',
      );
    } catch (error) {
      _showMessage('${_spanish ? 'JSON no válido' : 'Invalid JSON'}: $error');
    }
  }

  Widget _assetScenePreview(ScenarioDefinition scene, ScenarioObject object) {
    final offsetX = .5 - object.x;
    final offsetY = .5 - object.y;
    final collision = object.collision;
    final previewObject = object.copyWith(
      x: .5,
      y: .5,
      collision: collision == null
          ? null
          : ScenarioRect(
              collision.x + offsetX,
              collision.y + offsetY,
              collision.width,
              collision.height,
            ),
    );
    final previewScene = scene.copyWith(objects: [previewObject]);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ScenarioSceneView(
        key: ValueKey('asset-preview:${scene.id}:${object.id}'),
        definition: previewScene,
        pets: const [],
        totalPetCount: 0,
        maxRenderedPets: 0,
        active: false,
        showEditorGuides: true,
        selectedObjectId: previewObject.id,
        simulate: false,
        useVariants: false,
        fillViewport: true,
        previewObjectId: previewObject.id,
        previewFill: _previewFill,
        previewPet: _previewPet,
      ),
    );
  }

  /// Botones sobre la vista previa: mascota de prueba y acercar o alejar.
  Widget _previewControls() {
    void zoom(double factor) => _updateEditorState(
      () => _previewFill = (_previewFill * factor)
          .clamp(_minPreviewFill, _maxPreviewFill)
          .toDouble(),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _woodSquareButton(
          tooltip: _spanish ? 'Mascota de prueba' : 'Test pet',
          onPressed: _pickPreviewPet,
          icon: Icons.pets_rounded,
        ),
        const SizedBox(width: 6),
        _woodSquareButton(
          tooltip: _spanish ? 'Alejar' : 'Zoom out',
          onPressed: _previewFill <= _minPreviewFill ? null : () => zoom(.8),
          icon: Icons.zoom_out_rounded,
        ),
        const SizedBox(width: 6),
        _woodSquareButton(
          tooltip: _spanish ? 'Acercar' : 'Zoom in',
          onPressed: _previewFill >= _maxPreviewFill ? null : () => zoom(1.25),
          icon: Icons.zoom_in_rounded,
        ),
      ],
    );
  }

  /// Elige qué mascota del jugador se pone junto al objeto. Si aún no tiene
  /// ninguna, se ofrecen todas.
  Future<void> _pickPreviewPet() async {
    final owned = [
      for (final pet in homePets)
        if (widget.ownedPetIds.contains(pet.id)) pet,
    ];
    final pets = owned.isEmpty ? homePets : owned;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        void choose(PetDefinition? pet) {
          Navigator.pop(dialogContext);
          _updateEditorState(() => _previewPet = pet);
        }

        return BounceAlertDialog(
          maxWidth: 380,
          scrollable: true,
          title: Text(
            _spanish ? 'Mascota de prueba' : 'Test pet',
            textAlign: TextAlign.center,
          ),
          content: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_previewPet != null)
                _woodSquareButton(
                  tooltip: _spanish ? 'Quitar mascota' : 'Remove pet',
                  onPressed: () => choose(null),
                  image: GameIcon.close,
                ),
              for (final pet in pets)
                SizedBox.square(
                  dimension: WoodPlaqueSize.medium.squareSide,
                  child: WoodPlaqueButton(
                    key: ValueKey('preview-pet-${pet.id}'),
                    tooltip: _spanish ? pet.nameEs : pet.nameEn,
                    onPressed: () => choose(pet),
                    size: WoodPlaqueSize.medium,
                    variant: WoodPlaqueConfig.editorAction,
                    child: Image.asset(
                      pet.constructionAsset,
                      width: 30,
                      height: 30,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _editorToolbar() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      _woodSquareButton(
        tooltip: _spanish ? 'Duplicar escenario' : 'Duplicate scenario',
        onPressed: _duplicateScenario,
        icon: Icons.copy_all_outlined,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Importar JSON' : 'Import JSON',
        onPressed: _import,
        icon: Icons.file_open_outlined,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Exportar escenario JSON' : 'Export scenario JSON',
        onPressed: _export,
        icon: Icons.ios_share_rounded,
      ),
      _woodSquareButton(
        tooltip: _spanish
            ? (_showGuides ? 'Ocultar guías' : 'Mostrar guías')
            : (_showGuides ? 'Hide guides' : 'Show guides'),
        onPressed: () => _updateEditorState(() => _showGuides = !_showGuides),
        icon: Icons.grid_4x4_rounded,
        iconColor: _showGuides ? Theme.of(context).colorScheme.primary : null,
      ),
    ],
  );

  Widget _woodSquareButton({
    required String tooltip,
    IconData? icon,
    String? image,
    required VoidCallback? onPressed,
    Color? iconColor,
  }) => EditorSquareButton(
    tooltip: tooltip,
    icon: icon,
    image: image,
    onPressed: onPressed,
    iconColor: iconColor,
  );

  Widget _scenarioSelector(ScenarioDefinition? scene) {
    final currentId =
        scene != null && _scenarios.any((item) => item.id == scene.id)
        ? scene.id
        : null;
    return WoodPlaqueDropdown<String>(
      value: currentId,
      hint: _spanish ? 'Escenario' : 'Scenario',
      enabled: !_loading,
      options: [
        for (final item in _scenarios)
          WoodPlaqueDropdownOption<String>(value: item.id, label: item.name),
      ],
      onChanged: (id) {
        for (final candidate in _scenarios) {
          if (candidate.id == id) _selectScene(candidate);
        }
      },
    );
  }

  Widget _homeLayoutSelector(ScenarioDefinition? scene) {
    final currentId =
        scene != null && _scenarios.any((item) => item.id == scene.id)
        ? scene.id
        : null;
    return WoodPlaqueDropdown<String>(
      value: currentId,
      hint: 'Home',
      enabled: !_loading,
      options: [
        for (final item in _scenarios)
          WoodPlaqueDropdownOption<String>(
            value: item.id,
            label: HomeLayoutRepository.layoutName(item.id, spanish: _spanish),
          ),
      ],
      onChanged: (id) {
        for (final candidate in _scenarios) {
          if (candidate.id == id) _selectScene(candidate);
        }
      },
    );
  }

  void _selectScene(ScenarioDefinition scene) {
    _undoHistory.clear();
    _lastUndoChangeAt = null;
    _updateEditorState(() {
      _scene = scene;
      _selectedObjectId = null;
      _savedScene = scene;
      _hasUnsavedChanges = false;
    });
    if (_isHomeLayoutEditor) {
      widget.onHomeEnvironmentChanged?.call(scene.groundAsset);
    }
    final homeRepository = _homeRepository;
    if (_isHomeLayoutEditor && homeRepository != null) {
      unawaited(
        homeRepository.saveSelectedLayoutId(scene.id).catchError((error) {
          debugPrint('[HOME][LAYOUT] Could not save selected layout: $error');
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = _current;
    final toolbar = <Widget>[
      _woodSquareButton(
        tooltip: _spanish ? 'Constructor' : 'Builder',
        onPressed: scene == null ? null : _openConstructorDialog,
        image: GameIcon.builder,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Guardar en el dispositivo' : 'Save on device',
        onPressed: scene == null || !_hasUnsavedChanges ? null : _save,
        image: GameIcon.save,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Deshacer último cambio' : 'Undo last change',
        onPressed: scene == null || _undoHistory.isEmpty
            ? null
            : _undoLastChange,
        image: GameIcon.undo,
      ),
      if (_isHomeLayoutEditor)
        _woodSquareButton(
          tooltip: _spanish ? 'Ver mi Home' : 'View my Home',
          onPressed: scene == null ? null : () => _setPreview(true),
          image: GameIcon.hide,
        ),
      if (!_isHomeLayoutEditor)
        _woodSquareButton(
          tooltip: _spanish ? 'Máquina de gacha' : 'Gacha machine',
          onPressed: () =>
              showGachaMachineEditor(context, petIds: widget.ownedPetIds),
          icon: Icons.casino_rounded,
        ),
      if (!_isHomeLayoutEditor)
        _woodSquareButton(
          tooltip: _spanish
              ? 'Configuración del escenario'
              : 'Scenario settings',
          onPressed: scene == null ? null : _openSceneSettingsDialog,
          image: GameIcon.settings,
        ),
      if (!_isHomeLayoutEditor)
        _woodSquareButton(
          tooltip: _spanish ? 'Crear escenario' : 'Create scenario',
          onPressed: _loading || scene == null ? null : _newScenario,
          icon: Icons.add_rounded,
        ),
    ];
    final editor = FactoryGrass(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.previewing
            ? null
            : AppBar(
                backgroundColor: Colors.transparent,
                foregroundColor: factoryPlaqueText,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                leadingWidth: _isHomeLayoutEditor ? 0 : 56,
                leading: _isHomeLayoutEditor
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: WoodPlaqueButton(
                          tooltip: _spanish ? 'Regresar' : 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          size: WoodPlaqueSize.medium,
                          variant: WoodPlaqueConfig.editorAction,
                          child: const Icon(Icons.arrow_back_rounded),
                        ),
                      ),
                titleSpacing: 0,
                // En Home el selector está desde el principio: la barra no cambia de
                // forma cuando termina de cargar.
                title: _isHomeLayoutEditor
                    ? _homeLayoutSelector(scene)
                    : scene == null
                    ? Text(
                        _spanish ? 'Editor de escenarios' : 'Scenario editor',
                      )
                    : _scenarioSelector(scene),
                // En Escenarios los botones van en su propia línea, para que
                // el selector tenga todo el ancho.
                actions: [
                  if (_isHomeLayoutEditor) ...toolbar,
                  const SizedBox(width: 4),
                ],
                bottom: _isHomeLayoutEditor
                    ? null
                    : PreferredSize(
                        preferredSize: Size.fromHeight(
                          WoodPlaqueSize.medium.squareSide + 8,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: toolbar,
                          ),
                        ),
                      ),
              ),
        // Al recargar con un escenario ya en pantalla se conserva hasta tener el
        // nuevo.
        body: _loading && scene == null
            ? _loadingBody()
            : _loadError != null
            ? Center(child: Text('$_loadError'))
            : scene == null
            ? Center(
                child: Text(
                  _spanish
                      ? 'No hay escenarios disponibles.'
                      : 'No scenarios available.',
                ),
              )
            : _previewPane(scene),
      ),
    );
    // El botón atrás del teléfono sale de la vista en lugar de cerrar la app.
    return PopScope(
      canPop: !widget.previewing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setPreview(false);
      },
      child: editor,
    );
  }

  void _setPreview(bool value) {
    // Al entrar se suelta el objeto seleccionado: ni cuadro ni cuadrícula.
    if (value) _updateEditorState(() => _selectedObjectId = null);
    widget.onPreviewChanged?.call(value);
  }

  /// Estando en Home, trae a quien acaba de visitar o alarga su estancia.
  void _synced() {
    final sync = widget.sync;
    if (!mounted || !widget.active || sync == null) return;
    final summary = sync.summary;
    if (summary.visitors == 0 && summary.boostedVisitors == _boostedVisitors) {
      return;
    }
    _boostedVisitors = summary.boostedVisitors;
    unawaited(_welcomeVisitors());
  }

  Future<void> _welcomeVisitors() async {
    final load = widget.loadVisitors;
    if (load == null || _loadingVisitors) return;
    _loadingVisitors = true;
    try {
      final visitors = await load();
      if (mounted) _visitors.add(visitors);
    } catch (error) {
      debugPrint('[HOME][VISITORS] $error');
    } finally {
      _loadingVisitors = false;
    }
  }

  Widget _scenarioSceneView(ScenarioDefinition scene) {
    final simulation = widget.homeSimulation;
    final workingPets = widget.workingCommunityPetIds;
    if (!_isHomeLayoutEditor || simulation == null || workingPets == null) {
      return _buildScenarioSceneView(
        scene,
        pets: const [],
        totalPetCount: 0,
        active: true,
        simulate: false,
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: simulation.homeLandExpansionLevel,
      builder: (context, landLevel, _) => ValueListenableBuilder<int>(
        valueListenable: simulation.unlockedPets,
        builder: (context, _, _) => ValueListenableBuilder<Set<String>>(
          valueListenable: workingPets,
          builder: (context, workingIds, _) {
            final pets = [
              for (final pet in homePets)
                if (simulation.isUnlocked(pet) && !workingIds.contains(pet.id))
                  pet,
            ];
            return _buildScenarioSceneView(
              scene,
              pets: pets,
              totalPetCount: pets.length,
              active: widget.active,
              simulate: true,
              walkableBounds: HomeTerritory.boundsForLevel(
                scene.worldSize,
                landLevel,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildScenarioSceneView(
    ScenarioDefinition scene, {
    required List<PetDefinition> pets,
    required int totalPetCount,
    required bool active,
    required bool simulate,
    Rect? walkableBounds,
  }) => ScenarioSceneView(
    key: ValueKey('${scene.id}:${scene.seed}'),
    definition: scene,
    walkableBounds: walkableBounds,
    pets: pets,
    totalPetCount: totalPetCount,
    maxRenderedPets: pets.length,
    active: active,
    simulate: simulate,
    useVariants: !_isHomeLayoutEditor,
    showEditorGuides: !_isHomeLayoutEditor && _showGuides,
    selectedObjectId: _selectedObjectId,
    onDuplicateSelected: _isHomeLayoutEditor ? null : _duplicateSelectedObject,
    onDeleteSelected: _deleteSelectedObject,
    onCanvasTap: widget.previewing ? null : _onCanvasTap,
    onCanvasLongPress: _isHomeLayoutEditor ? null : _onCanvasLongPress,
    gridCell: _selectedObjectId != null ? _gridCell : null,
    visitors: _isHomeLayoutEditor ? _visitors : null,
    materialBubbles: _isHomeLayoutEditor && !widget.previewing
        ? widget.homeSimulation?.materialBubbles
        : null,
    onMaterialBubbleTap: _isHomeLayoutEditor && !widget.previewing
        ? _collectMaterial
        : null,
  );

  /// Tocar el globito (o la mascota) pasa su material al contador.
  PendingMaterial? _collectMaterial(String petId) {
    final simulation = widget.homeSimulation;
    var pending = simulation?.progress.pendingMaterial(petId);
    if (simulation != null && pending?.material == HomeMaterial.oro) {
      pending = PendingMaterial(
        HomeMaterial.oro,
        pending!.amount,
        label: formatCoins(simulation.progress.bubbleGold),
      );
    }
    if (simulation == null || !simulation.collectMaterial(petId)) return null;
    widget.onHomeProgressChanged?.call();
    return pending;
  }

  Widget _homeLandExpansionButton() {
    final simulation = widget.homeSimulation;
    if (!_isHomeLayoutEditor || simulation == null) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int>(
      valueListenable: simulation.homeLandExpansionLevel,
      builder: (context, level, _) {
        if (level >= HomeTerritory.maxExpansionLevel) {
          return const SizedBox.shrink();
        }
        final price = simulation.progress.nextHomeLandExpansionPrice;
        final canAfford = simulation.progress.coins >= price;
        final priceText = formatCoinsForPrice(price);
        return WoodPlaqueButton(
          tooltip: _spanish
              ? 'Desbloquear expansión de terreno · $priceText'
              : 'Unlock land expansion · $priceText',
          onPressed: canAfford ? _buyHomeLandExpansion : null,
          size: WoodPlaqueSize.medium,
          variant: WoodPlaqueConfig.dialogButton,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GameIcon(GameIcon.land, size: 22),
              const SizedBox(width: 3),
              WoodPlaqueText.content(
                type: WoodPlaqueTextType.smallChip,
                text: priceText,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: factoryPlaqueText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _buyHomeLandExpansion() {
    final simulation = widget.homeSimulation;
    if (simulation == null) return;
    if (!simulation.buyHomeLandExpansion(
      maxLevel: HomeTerritory.maxExpansionLevel,
    )) {
      _showMessage(
        _spanish
            ? 'No tienes suficientes monedas para esta expansión.'
            : 'You do not have enough coins for this expansion.',
      );
      return;
    }
    widget.onHomeProgressChanged?.call();
  }

  /// Mientras carga, Home ya muestra sus controles en su sitio sobre el césped;
  /// solo falta el terreno.
  Widget _loadingBody() {
    if (!_isHomeLayoutEditor) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: _homeOverlays(constraints.maxHeight),
      ),
    );
  }

  /// Botones flotantes de Home: la expansión del terreno y los materiales.
  List<Widget> _homeOverlays(double viewportHeight) => [
    if (widget.previewing)
      Positioned(
        top: 8,
        right: 8,
        child: _woodSquareButton(
          tooltip: _spanish ? 'Salir de la vista' : 'Exit view',
          onPressed: () => _setPreview(false),
          image: GameIcon.hide,
        ),
      ),
    if (_isHomeLayoutEditor && !widget.previewing)
      Positioned(right: 12, bottom: 12, child: _homeLandExpansionButton()),
    // Materiales que sueltan las mascotas, bajo los botones del Constructor. Se
    // pueden esconder con la pestañita.
    if (_isHomeLayoutEditor &&
        !widget.previewing &&
        widget.homeSimulation != null)
      Positioned(
        top: 8,
        right: 6,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(0.0, viewportHeight - 80),
          ),
          child: SingleChildScrollView(
            child: HomeMaterialsPanel(simulation: widget.homeSimulation!),
          ),
        ),
      ),
  ];

  Widget _previewPane(ScenarioDefinition scene) => LayoutBuilder(
    builder: (context, constraints) {
      final viewportSize = constraints.biggest;
      if (!viewportSize.width.isFinite ||
          !viewportSize.height.isFinite ||
          viewportSize.isEmpty) {
        return const SizedBox.expand();
      }
      _scheduleCameraReset(scene, viewportSize);
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ScenarioGroundBackdrop(
              assetPath: scene.groundAsset,
              backgroundColor: scenarioColor(scene.backgroundColor),
              camera: _cameraController,
            ),
          ),
          InteractiveViewer(
            key: ValueKey('scenario-editor-camera-${scene.id}'),
            transformationController: _cameraController,
            minScale: scene.camera.minZoom,
            maxScale: scene.camera.maxZoom,
            boundaryMargin: ScenarioCameraViewport.boundaryMarginForMinimumZoom(
              scene.worldSize,
              viewportSize,
              scene.camera.minZoom,
            ),
            panEnabled: _selectedObjectId == null,
            scaleEnabled: true,
            constrained: false,
            clipBehavior: Clip.hardEdge,
            onInteractionStart: (details) => _onCanvasDragStart(
              _cameraController.toScene(details.localFocalPoint),
            ),
            onInteractionEnd: (_) => _onCanvasDragEnd(),
            onInteractionUpdate: (details) {
              if (_selectedObjectId != null && details.pointerCount == 1) {
                _onCanvasDrag(
                  _cameraController.toScene(details.localFocalPoint),
                );
              }
            },
            child: SizedBox(
              width: scene.worldSize.width,
              height: scene.worldSize.height,
              child: _scenarioSceneView(scene),
            ),
          ),
          ..._homeOverlays(viewportSize.height),
        ],
      );
    },
  );

  Widget _environmentSelector(ScenarioDefinition scene) {
    if (scenarioEnvironments.isEmpty) {
      return Text(
        _spanish
            ? 'No hay entornos disponibles.'
            : 'No environments available.',
      );
    }

    final plaqueVariant = WoodPlaqueConfig.constructorEnvironmentPlaque;
    final plaqueSize = WoodPlaqueConfig.constructorEnvironmentPlaqueSize;
    final aspectRatio = plaqueVariant.pixelWidth / plaqueVariant.pixelHeight;
    final Size plaqueDimensions;
    if (plaqueVariant.isSquare) {
      plaqueDimensions = Size.square(plaqueSize.squareSide);
    } else if (plaqueVariant.isPortrait) {
      plaqueDimensions = Size(
        plaqueSize.rectangleWidth * aspectRatio,
        plaqueSize.rectangleWidth,
      );
    } else {
      plaqueDimensions = Size(
        plaqueSize.rectangleWidth,
        plaqueSize.rectangleWidth / aspectRatio,
      );
    }
    final plaqueWidth = plaqueDimensions.width;
    final plaqueHeight = plaqueDimensions.height;
    final contentWidthFactor =
        plaqueVariant.isSquare || plaqueVariant.isPortrait ? .68 : .8;
    final contentHeightFactor = plaqueVariant.isPortrait
        ? .84
        : plaqueVariant.isSquare
        ? .68
        : .36;
    final previewWidth = plaqueWidth * contentWidthFactor;
    final previewHeight = plaqueHeight * contentHeightFactor;
    // Keep portrait environment options in a fixed-width slot. Portrait
    // variants sharing a 512 px height can then change without reflowing the
    // selector; WoodPlaque keeps each asset's natural aspect ratio.
    final environmentOptionWidth = plaqueVariant.isPortrait
        ? plaqueSize.rectangleWidth
        : plaqueWidth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _spanish ? 'Entorno' : 'Environment',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: plaqueHeight + 28,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: scenarioEnvironments.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final environment = scenarioEnvironments[index];
              final selected = environment.groundAsset == scene.groundAsset;
              void selectEnvironment() => _replaceScene(
                scene.copyWith(groundAsset: environment.groundAsset),
              );
              final tooltip =
                  '${environment.name(_spanish)} · ${environment.groundAsset.split('/').last}';
              return SizedBox(
                width: environmentOptionWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (plaqueVariant.isPortrait)
                      _environmentPlaqueButton(
                        environment: environment,
                        selected: selected,
                        optionWidth: environmentOptionWidth,
                        plaqueWidth: plaqueWidth,
                        plaqueHeight: plaqueHeight,
                        previewWidth: previewWidth,
                        previewHeight: previewHeight,
                        tooltip: tooltip,
                        onPressed: selectEnvironment,
                      )
                    else
                      WoodPlaqueButton(
                        tooltip: tooltip,
                        onPressed: selectEnvironment,
                        size: plaqueSize,
                        variant: plaqueVariant,
                        child: SizedBox(
                          width: previewWidth,
                          height: previewHeight,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Image.asset(
                                  environment.groundAsset,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.none,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                              ),
                              if (selected)
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: GameIcon(
                                    GameIcon.check,
                                    size: math.min(24.0, previewHeight * .8),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      environment.name(_spanish),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _environmentPlaqueButton({
    required ScenarioEnvironmentDefinition environment,
    required bool selected,
    required double optionWidth,
    required double plaqueWidth,
    required double plaqueHeight,
    required double previewWidth,
    required double previewHeight,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    const horizontalInsetFactor = .16;
    const verticalInsetFactor = .08;
    final horizontalInset = plaqueWidth * horizontalInsetFactor;
    final verticalInset = plaqueHeight * verticalInsetFactor;
    final backgroundWidth =
        previewWidth *
        WoodPlaqueConfig.constructorEnvironmentBackgroundWidthFactor;
    final backgroundHeight =
        previewHeight *
        WoodPlaqueConfig.constructorEnvironmentBackgroundHeightFactor;

    return SizedBox(
      width: optionWidth,
      height: plaqueHeight,
      child: Center(
        child: SizedBox(
          width: plaqueWidth,
          height: plaqueHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                left: horizontalInset,
                top: verticalInset,
                width: previewWidth,
                height: previewHeight,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.center,
                    minWidth: 0,
                    minHeight: 0,
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    child: SizedBox(
                      width: backgroundWidth,
                      height: backgroundHeight,
                      child: Image.asset(
                        environment.groundAsset,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: WoodPlaqueButton(
                  tooltip: tooltip,
                  onPressed: onPressed,
                  size: WoodPlaqueConfig.constructorEnvironmentPlaqueSize,
                  variant: WoodPlaqueConfig.constructorEnvironmentPlaque,
                  contentInsets: EdgeInsets.zero,
                  fitChild: false,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (selected)
                        Positioned(
                          top: verticalInset + 2,
                          right: horizontalInset + 2,
                          child: GameIcon(
                                    GameIcon.check,
                                    size: math.min(24.0, previewHeight * .8),
                                  ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controlsPane(
    ScenarioDefinition scene,
    ScrollController scrollController,
  ) => ListView(
    controller: scrollController,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    children: [
      Text(
        _spanish ? 'Identidad' : 'Identity',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      WoodPlaqueTextFormField(
        fieldKey: ValueKey('scenario-name-${scene.id}'),
        initialValue: scene.name,
        plaqueType: WoodPlaqueTextFormFieldType.longRectangle,
        decoration: InputDecoration(
          labelText: _spanish ? 'Nombre del escenario' : 'Scenario name',
        ),
        onChanged: (name) => _replaceScene(scene.copyWith(name: name)),
      ),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.tag_rounded),
        title: Text(_spanish ? 'Identificador' : 'ID'),
        subtitle: SelectableText(
          scene.id,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).textTheme.titleMedium?.color,
          ),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.shuffle_rounded),
        title: Text(_spanish ? 'Semilla base' : 'Base seed'),
        trailing: Text(
          '${scene.seed}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const Divider(height: 24),
      Text(
        _spanish ? 'Mundo' : 'World',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-world-width'),
              label: _spanish ? 'Ancho' : 'Width',
              value: scene.worldSize.width,
              min: 1,
              max: 10000,
              plaqueType: WoodPlaqueTextFormFieldType.shortRectangle,
              integer: true,
              onChanged: (width) => _replaceScene(
                scene.copyWith(worldSize: Size(width, scene.worldSize.height)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-world-height'),
              label: _spanish ? 'Alto' : 'Height',
              value: scene.worldSize.height,
              min: 1,
              max: 10000,
              plaqueType: WoodPlaqueTextFormFieldType.shortRectangle,
              integer: true,
              onChanged: (height) => _replaceScene(
                scene.copyWith(worldSize: Size(scene.worldSize.width, height)),
              ),
            ),
          ),
        ],
      ),
      const Divider(height: 24),
      Text('Zoom', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-min-zoom'),
              label: _spanish ? 'Mín' : 'Min',
              value: scene.camera.minZoom,
              min: scenarioMinimumCameraZoom,
              max: scene.camera.initialZoom,
              plaqueType: WoodPlaqueTextFormFieldType.shortRectangle,
              onChanged: (minZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: minZoom,
                    initialZoom: scene.camera.initialZoom,
                    maxZoom: scene.camera.maxZoom,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-initial-zoom'),
              label: _spanish ? 'Inicial' : 'Initial',
              value: scene.camera.initialZoom,
              min: scene.camera.minZoom,
              max: scene.camera.maxZoom,
              plaqueType: WoodPlaqueTextFormFieldType.shortRectangle,
              onChanged: (initialZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: scene.camera.minZoom,
                    initialZoom: initialZoom,
                    maxZoom: scene.camera.maxZoom,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-max-zoom'),
              label: _spanish ? 'Máx' : 'Max',
              value: scene.camera.maxZoom,
              min: scene.camera.initialZoom,
              max: scenarioMaximumCameraZoom,
              plaqueType: WoodPlaqueTextFormFieldType.shortRectangle,
              onChanged: (maxZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: scene.camera.minZoom,
                    initialZoom: scene.camera.initialZoom,
                    maxZoom: maxZoom,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const Divider(height: 24),
      Text(
        _spanish ? 'Otros' : 'Other',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      WoodPlaqueSwitch(
        label: _spanish
            ? 'Variar sprites y posiciones'
            : 'Vary sprites and positions',
        value: scene.variantsEnabled,
        onChanged: (enabled) =>
            _replaceScene(scene.copyWith(variantsEnabled: enabled)),
      ),
    ],
  );

  List<Widget> _assetConfigurationControls(
    ScenarioDefinition scene,
    ScenarioObject selected,
  ) {
    void update(ScenarioObject Function(ScenarioObject) change) =>
        _updateAssetConfiguration(selected, change);

    final collision = selected.collision;
    final collisionXRange = collision == null
        ? (min: 0.0, max: 0.0)
        : _collisionOffsetRange(
            scene,
            selected.assetId,
            horizontal: true,
            extent: collision.width,
          );
    final collisionYRange = collision == null
        ? (min: 0.0, max: 0.0)
        : _collisionOffsetRange(
            scene,
            selected.assetId,
            horizontal: false,
            extent: collision.height,
          );
    const depthOffsetMin = -.2;
    const depthOffsetMax = .2;
    return [
      Text(
        _spanish ? 'Apariencia y posición' : 'Appearance and placement',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _slider(
              label: _spanish ? 'Tamaño del recurso' : 'Asset size',
              value: selected.scale.clamp(.3, 1.5).toDouble(),
              min: .3,
              max: 1.5,
              onChanged: (value) =>
                  update((object) => object.copyWith(scale: value)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _spanish ? 'Orden visual' : 'Layer order',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                WoodPlaqueSegmentedButton<ScenarioDepthMode>(
                  value: selected.depthMode,
                  onChanged: (value) =>
                      update((object) => object.copyWith(depthMode: value)),
                  options: [
                    WoodPlaqueSegmentedOption(
                      value: ScenarioDepthMode.ySorted,
                      label: _spanish
                          ? 'Automático por altura'
                          : 'Automatic by height',
                      child: const Icon(Icons.swap_vert_rounded, size: 19),
                    ),
                    WoodPlaqueSegmentedOption(
                      value: ScenarioDepthMode.behind,
                      label: _spanish ? 'Detrás' : 'Behind',
                      child: const Icon(Icons.flip_to_back_rounded, size: 19),
                    ),
                    WoodPlaqueSegmentedOption(
                      value: ScenarioDepthMode.inFront,
                      label: _spanish ? 'Delante' : 'In front',
                      child: const Icon(Icons.flip_to_front_rounded, size: 19),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      if (selected.depthMode == ScenarioDepthMode.ySorted) ...[
        _slider(
          label: _spanish
              ? 'Ajuste vertical del punto de orden'
              : 'Depth point vertical adjustment',
          value: selected.depthOffset
              .clamp(depthOffsetMin, depthOffsetMax)
              .toDouble(),
          min: depthOffsetMin,
          max: depthOffsetMax,
          onChanged: (value) =>
              update((object) => object.copyWith(depthOffset: value)),
        ),
      ],
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _slider(
              label: _spanish
                  ? 'Punto de apoyo horizontal'
                  : 'Horizontal anchor',
              value: selected.anchorX.clamp(0, 1).toDouble(),
              min: 0,
              max: 1,
              onChanged: (value) =>
                  update((object) => object.copyWith(anchorX: value)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _slider(
              label: _spanish ? 'Punto de apoyo vertical' : 'Vertical anchor',
              value: selected.anchorY.clamp(0, 1).toDouble(),
              min: 0,
              max: 1,
              onChanged: (value) =>
                  update((object) => object.copyWith(anchorY: value)),
            ),
          ),
        ],
      ),
      const Divider(height: 28),
      WoodPlaqueSwitch(
        label: _spanish ? 'Colisión' : 'Collision',
        spanish: _spanish,
        value: selected.blocksMovement && collision != null,
        onChanged: (enabled) => update(
          (object) => enabled
              ? object.copyWith(
                  blocksMovement: true,
                  collision:
                      object.collision ??
                      ScenarioRect(object.x - .025, object.y - .08, .05, .08),
                )
              : object.copyWith(blocksMovement: false),
        ),
      ),
      if (collision != null) ...[
        Row(
          children: [
            Expanded(
              child: _slider(
                label: _spanish ? 'Ancho del área' : 'Area width',
                value: collision.width.clamp(.01, .25).toDouble(),
                min: .01,
                max: .25,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.collision!.y,
                      value,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _slider(
                label: _spanish ? 'Alto del área' : 'Area height',
                value: collision.height.clamp(.01, .25).toDouble(),
                min: .01,
                max: .25,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.collision!.y,
                      object.collision!.width,
                      value,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _slider(
                label: _spanish ? 'Mover horizontal' : 'Move horizontally',
                value: (collision.x - selected.x)
                    .clamp(collisionXRange.min, collisionXRange.max)
                    .toDouble(),
                min: collisionXRange.min,
                max: collisionXRange.max,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.x + value,
                      object.collision!.y,
                      object.collision!.width,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _slider(
                label: _spanish ? 'Mover vertical' : 'Move vertically',
                value: (collision.y - selected.y)
                    .clamp(collisionYRange.min, collisionYRange.max)
                    .toDouble(),
                min: collisionYRange.min,
                max: collisionYRange.max,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.y + value,
                      object.collision!.width,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ];
  }

  ({double min, double max}) _collisionOffsetRange(
    ScenarioDefinition scene,
    String assetId, {
    required bool horizontal,
    required double extent,
  }) {
    final designExtent = horizontal
        ? scenarioDefaultWorldSize.width
        : scenarioDefaultWorldSize.height;
    var minimum = double.negativeInfinity;
    var maximum = double.infinity;
    final scenes = {
      for (final candidate in _scenarios) candidate.id: candidate,
      scene.id: scene,
    }.values;
    for (final candidate in scenes) {
      final candidateWorldExtent = horizontal
          ? candidate.worldSize.width
          : candidate.worldSize.height;
      for (final object in candidate.objects.where(
        (item) => item.assetId == assetId,
      )) {
        final position = horizontal ? object.x : object.y;
        final positionInWorld = position * candidateWorldExtent;
        minimum = math.max(minimum, -positionInWorld / designExtent).toDouble();
        maximum = math
            .min(
              maximum,
              (candidateWorldExtent - positionInWorld - extent * designExtent) /
                  designExtent,
            )
            .toDouble();
      }
    }
    // Sin objetos colocados se mide desde el centro del mundo.
    if (!minimum.isFinite || !maximum.isFinite) {
      final extentInWorld = horizontal
          ? scene.worldSize.width
          : scene.worldSize.height;
      minimum = -extentInWorld * .5 / designExtent;
      maximum = (extentInWorld * .5 - extent * designExtent) / designExtent;
    }
    if (minimum > maximum) return (min: 0, max: 0);
    return (min: minimum, max: maximum);
  }

  Widget _assetThumbnail(ScenarioAssetDefinition asset, {double size = 48}) {
    if (asset.path case final path?) {
      return Image.asset(
        path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (context, error, stackTrace) =>
            const Icon(Icons.broken_image_outlined),
      );
    }

    final fallbackIcon = switch (asset.kind) {
      ScenarioAssetKind.flowerMarker => Icons.local_florist_outlined,
      ScenarioAssetKind.stoneMarker => Icons.landscape_outlined,
      _ =>
        asset.objectKind == ScenarioObjectKind.building
            ? Icons.home_work_outlined
            : Icons.park_outlined,
    };
    return SizedBox(width: size, height: size, child: Icon(fallbackIcon));
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    Axis axis = Axis.horizontal,
  }) => EditorSlider(
    label: label,
    value: value,
    min: min,
    max: max,
    spanish: _spanish,
    onChanged: onChanged,
    axis: axis,
  );
}

class _EditableSceneNumber extends StatefulWidget {
  const _EditableSceneNumber({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.plaqueType = WoodPlaqueTextFormFieldType.shortRectangle,
    this.integer = false,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool integer;
  final WoodPlaqueTextFormFieldType plaqueType;
  final ValueChanged<double> onChanged;

  @override
  State<_EditableSceneNumber> createState() => _EditableSceneNumberState();
}

class _EditableSceneNumberState extends State<_EditableSceneNumber> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  double? _pendingValue;

  String _format(double value) =>
      widget.integer ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _EditableSceneNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (_pendingValue == widget.value) _pendingValue = null;
      if (!_focusNode.hasFocus) _controller.text = _format(widget.value);
    }
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    final isInteger =
        !widget.integer || parsed != null && parsed == parsed.roundToDouble();
    final isValid =
        parsed != null &&
        parsed.isFinite &&
        parsed >= widget.min &&
        parsed <= widget.max &&
        isInteger;
    if (!isValid) {
      _pendingValue = null;
      _controller.text = _format(widget.value);
      return;
    }

    final nextValue = widget.integer ? parsed.roundToDouble() : parsed;
    _controller.text = _format(nextValue);
    if (nextValue == widget.value || nextValue == _pendingValue) return;
    _pendingValue = nextValue;
    widget.onChanged(nextValue);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WoodPlaqueTextFormField(
    plaqueType: widget.plaqueType,
    controller: _controller,
    focusNode: _focusNode,
    textAlign: TextAlign.center,
    textInputAction: TextInputAction.done,
    keyboardType: TextInputType.numberWithOptions(decimal: !widget.integer),
    inputFormatters: [
      if (widget.integer)
        FilteringTextInputFormatter.digitsOnly
      else
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
    ],
    style: Theme.of(context).textTheme.bodyMedium,
    decoration: InputDecoration(labelText: widget.label),
    onEditingComplete: () {
      _commit();
      _focusNode.unfocus();
    },
  );
}
