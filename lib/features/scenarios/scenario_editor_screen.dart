import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../shared/artwork/fruit_palette.dart';
import '../home/domain/home_simulation.dart';
import '../home/domain/home_object_catalog.dart';
import '../home/domain/home_territory.dart';
import '../factory/domain/progress.dart' show formatCoinsForPrice;
import '../pets/catalog/pet_catalog.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/progress/factory_progress_bar.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_dropdown.dart';
import '../../shared/widgets/wood_plaque_scrollbar.dart';
import '../../shared/widgets/wood_plaque_segmented_button.dart';
import '../../shared/widgets/wood_plaque_slider.dart';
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
  const ScenarioEditorScreen({super.key})
    : profileDirectory = null,
      unlockedArtworkIds = const {},
      onHomeEnvironmentChanged = null,
      onHomeProgressChanged = null,
      homeSimulation = null,
      workingCommunityPetIds = null,
      active = true;

  const ScenarioEditorScreen.home({
    super.key,
    required this.profileDirectory,
    required this.unlockedArtworkIds,
    required this.homeSimulation,
    required this.workingCommunityPetIds,
    required this.active,
    this.onHomeEnvironmentChanged,
    this.onHomeProgressChanged,
  }) : assert(profileDirectory != null);

  final Directory? profileDirectory;
  final Set<String> unlockedArtworkIds;
  final ValueChanged<String>? onHomeEnvironmentChanged;
  final VoidCallback? onHomeProgressChanged;
  final HomeSimulation? homeSimulation;
  final ValueListenable<Set<String>>? workingCommunityPetIds;
  final bool active;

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
  ScenarioDefinition? _scene;
  ScenarioDefinition? _savedScene;
  String? _selectedObjectId;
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
  }

  @override
  void initState() {
    super.initState();
    final profileDirectory = widget.profileDirectory;
    if (profileDirectory != null) {
      _homeRepository = HomeLayoutRepository(profileDirectory);
    }
    _loadScenarios();
  }

  @override
  void didUpdateWidget(covariant ScenarioEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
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
                  widget.homeSimulation?.unlockedHomeObjectAssetIds ?? const {},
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
    final cameraCenter = _currentCameraCenterInWorld(scene);
    final x = cameraCenter.dx / scene.worldSize.width;
    final y = cameraCenter.dy / scene.worldSize.height;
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
    final cameraCenter = _currentCameraCenterInWorld(scene);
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
                                if (_isHomeLayoutEditor) ...[
                                  const SizedBox(height: 12),
                                  _homeUnlockableObjectSection(),
                                ],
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
        ],
      );
    }

    final simulation = widget.homeSimulation;
    if (!_isHomeLayoutEditor || simulation == null) return buildSections();
    return ValueListenableBuilder<int>(
      valueListenable: simulation.unlockedHomeObjects,
      builder: (context, _, _) => buildSections(),
    );
  }

  Widget _homeUnlockableObjectSection() {
    final simulation = widget.homeSimulation;
    final workingCommunityPetIds = widget.workingCommunityPetIds;
    if (simulation == null || workingCommunityPetIds == null) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<int>(
      valueListenable: simulation.unlockedHomeObjects,
      builder: (context, _, _) {
        final unlockableObjects = homeUnlockableObjects
            .where((object) => !simulation.isHomeObjectUnlocked(object.assetId))
            .toList(growable: false);
        if (unlockableObjects.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _spanish ? 'Objetos desbloqueables' : 'Unlockable objects',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 66,
              child: ValueListenableBuilder<int>(
                valueListenable: simulation.unlockedPets,
                builder: (context, _, _) => ValueListenableBuilder<Set<String>>(
                  valueListenable: workingCommunityPetIds,
                  builder: (context, workingPetIds, _) => ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: unlockableObjects.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, index) => _homeUnlockableObjectTile(
                      unlockableObjects[index],
                      workingPetIds: workingPetIds,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _homeUnlockableObjectTile(
    HomeUnlockableObjectDefinition object, {
    required Set<String> workingPetIds,
  }) {
    final simulation = widget.homeSimulation;
    final pet = petForId(object.petId);
    final asset = scenarioAssetById(object.assetId);
    if (simulation == null || pet == null || asset == null) {
      return const SizedBox.shrink();
    }
    final petUnlocked = simulation.isUnlocked(pet);
    final progress = petUnlocked
        ? simulation.homeObjectConstructionFor(object.assetId)
        : simulation.constructionFor(pet);

    return SizedBox(
      width: 56,
      child: ValueListenableBuilder<int>(
        valueListenable: progress,
        builder: (context, pixels, _) {
          final fraction = (pixels / pet.basePixels).clamp(0.0, 1.0).toDouble();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: WoodPlaqueSize.medium.squareSide,
                child: WoodPlaqueButton(
                  tooltip: asset.name(_spanish),
                  onPressed: () {
                    if (!simulation.isHomeObjectUnlocked(object.assetId)) {
                      unawaited(_showHomeObjectProgressDialog(object));
                    }
                  },
                  size: WoodPlaqueSize.medium,
                  variant: WoodPlaqueConfig.editorAction,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(child: _assetThumbnail(asset, size: 40)),
                      if (!simulation.isUnlocked(pet))
                        Positioned.fill(
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: .48),
                          ),
                        ),
                      if (!simulation.isUnlocked(pet))
                        const Center(child: Icon(Icons.lock_rounded, size: 18)),
                      if (workingPetIds.contains(pet.id))
                        const Positioned(
                          right: 1,
                          bottom: 1,
                          child: Icon(Icons.work_outline_rounded, size: 14),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FactoryProgressBar(
                value: fraction,
                height: 7,
                showPercentage: false,
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showHomeObjectProgressDialog(
    HomeUnlockableObjectDefinition object,
  ) async {
    final simulation = widget.homeSimulation;
    final workingCommunityPetIds = widget.workingCommunityPetIds;
    final pet = petForId(object.petId);
    final asset = scenarioAssetById(object.assetId);
    if (simulation == null ||
        workingCommunityPetIds == null ||
        pet == null ||
        asset == null) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => ValueListenableBuilder<int>(
        valueListenable: simulation.unlockedPets,
        builder: (context, _, _) {
          final petUnlocked = simulation.isUnlocked(pet);
          final progress = petUnlocked
              ? simulation.homeObjectConstructionFor(object.assetId)
              : simulation.constructionFor(pet);
          return ValueListenableBuilder<int>(
            valueListenable: progress,
            builder: (context, pixels, _) => ValueListenableBuilder<Set<String>>(
              valueListenable: workingCommunityPetIds,
              builder: (context, workingPetIds, _) {
                final petAvailable = simulation.isAvailable(pet);
                final visiblePixels = pixels.clamp(0, pet.basePixels);
                final fraction = (visiblePixels / pet.basePixels)
                    .clamp(0.0, 1.0)
                    .toDouble();
                final requiredPet = pet.requiredPetId == null
                    ? null
                    : petForId(pet.requiredPetId!);
                final status = !petAvailable
                    ? (_spanish
                          ? 'Primero desbloquea a ${requiredPet?.nameEs ?? 'la mascota anterior'}.'
                          : 'Unlock ${requiredPet?.nameEn ?? 'the previous pet'} first.')
                    : !petUnlocked
                    ? (_spanish
                          ? 'Desbloquea a ${pet.nameEs} para comenzar a construir su cama.'
                          : 'Unlock ${pet.nameEn} to start building its bed.')
                    : workingPetIds.contains(pet.id)
                    ? (_spanish
                          ? 'Esta mascota está en una construcción comunitaria. Su cama no avanza mientras está fuera de Home.'
                          : 'This pet is at a community construction. Its bed pauses while it is away from Home.')
                    : (_spanish
                          ? '${pet.nameEs} está construyendo su cama en Home.'
                          : '${pet.nameEn} is building its bed in Home.');

                return BounceAlertDialog(
                  maxWidth: 380,
                  title: Text(
                    asset.name(_spanish),
                    textAlign: TextAlign.center,
                  ),
                  content: SizedBox(
                    width: 320,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 128,
                          height: 128,
                          child: Image.asset(
                            asset.path!,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(status, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FactoryProgressBar(value: fraction, height: 20),
                        const SizedBox(height: 8),
                        Text(
                          '$visiblePixels / ${pet.basePixels} px',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    WoodPlaqueDialogButton(
                      label: _spanish ? 'Cerrar' : 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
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

  void _onCanvasLongPress(Offset position) {
    if (_isHomeLayoutEditor) return;
    final scene = _current;
    if (scene == null) return;
    final object = _hitObject(position, scene);
    if (object == null) return;
    _updateEditorState(() => _selectedObjectId = object.id);
    _openAssetSettingsDialog(object.assetId);
  }

  void _onCanvasDrag(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final x = (position.dx / scene.worldSize.width).clamp(0.01, .99).toDouble();
    final y = (position.dy / scene.worldSize.height)
        .clamp(0.01, .99)
        .toDouble();
    final selectedObjectId = _selectedObjectId;
    if (selectedObjectId == null) return;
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
      return moved;
    });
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

  Future<void> _save() async {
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
              widget.homeSimulation?.unlockedHomeObjectAssetIds ?? const {},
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
      _showMessage(
        _isHomeLayoutEditor
            ? (_spanish
                  ? 'Distribución del Home guardada.'
                  : 'Home layout saved.')
            : (_spanish
                  ? 'Escenario guardado localmente.'
                  : 'Scenario saved locally.'),
      );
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

  Future<void> _openAssetSettingsDialog(String assetId) async {
    if (_isHomeLayoutEditor) return;
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _bindDialogState(context, setDialogState);
            final scene = _current;
            final object = scene == null
                ? null
                : _firstObjectForAsset(scene, assetId);
            if (scene == null || object == null) {
              return const SizedBox.shrink();
            }
            final asset = scenarioAssetById(assetId);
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
                                    asset?.name(_spanish) ?? assetId,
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
      _dialogSetState = null;
      scrollController.dispose();
    }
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
            final object = scene == null
                ? null
                : _firstObjectForAsset(scene, assetId);
            if (scene == null || object == null) {
              return const SizedBox.shrink();
            }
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
                                  child: Icon(
                                    Icons.check_circle,
                                    size: 15,
                                    color: Color(0xFF47D17B),
                                  ),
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
      final source = scene == null
          ? null
          : _firstObjectForAsset(scene, assetId);
      if (source == null) return;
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
        previewZoom: 3,
      ),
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
    required IconData icon,
    required VoidCallback? onPressed,
    Color? iconColor,
  }) => SizedBox.square(
    dimension: WoodPlaqueSize.medium.squareSide,
    child: WoodPlaqueButton(
      tooltip: tooltip,
      onPressed: onPressed,
      size: WoodPlaqueSize.medium,
      variant: WoodPlaqueConfig.editorAction,
      child: Icon(icon, color: iconColor ?? factoryPlaqueText, size: 22),
    ),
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
    return FactoryGrass(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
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
          title: scene == null
              ? Text(
                  _isHomeLayoutEditor
                      ? 'Home'
                      : (_spanish ? 'Editor de escenarios' : 'Scenario editor'),
                )
              : _isHomeLayoutEditor
              ? _homeLayoutSelector(scene)
              : _scenarioSelector(scene),
          actions: [
            _woodSquareButton(
              tooltip: _spanish ? 'Constructor' : 'Builder',
              onPressed: scene == null ? null : _openConstructorDialog,
              icon: Icons.construction_rounded,
            ),
            _woodSquareButton(
              tooltip: _spanish
                  ? 'Guardar en el dispositivo'
                  : 'Save on device',
              onPressed: scene == null || !_hasUnsavedChanges ? null : _save,
              icon: Icons.save_outlined,
            ),
            _woodSquareButton(
              tooltip: _spanish ? 'Deshacer último cambio' : 'Undo last change',
              onPressed: scene == null || _undoHistory.isEmpty
                  ? null
                  : _undoLastChange,
              icon: Icons.undo_rounded,
            ),
            if (!_isHomeLayoutEditor)
              _woodSquareButton(
                tooltip: _spanish
                    ? 'Configuración del escenario'
                    : 'Scenario settings',
                onPressed: scene == null ? null : _openSceneSettingsDialog,
                icon: Icons.settings_rounded,
              ),
            if (!_isHomeLayoutEditor)
              _woodSquareButton(
                tooltip: _spanish ? 'Crear escenario' : 'Create scenario',
                onPressed: _loading || scene == null ? null : _newScenario,
                icon: Icons.add_rounded,
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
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
    onCanvasTap: _onCanvasTap,
    onCanvasLongPress: _isHomeLayoutEditor ? null : _onCanvasLongPress,
  );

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
              const Icon(
                Icons.add_location_alt_rounded,
                color: factoryPlaqueText,
                size: 15,
              ),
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
          if (_isHomeLayoutEditor)
            Positioned(
              right: 12,
              bottom: 12,
              child: _homeLandExpansionButton(),
            ),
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
                                  child: Icon(
                                    Icons.check_circle_rounded,
                                    color: Colors.white,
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
                          child: Icon(
                            Icons.check_circle_rounded,
                            color: Colors.white,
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
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          _EditableSliderValue(
            key: ValueKey(label),
            label: label,
            value: value,
            min: min,
            max: max,
            spanish: _spanish,
            onChanged: onChanged,
          ),
        ],
      ),
      WoodPlaqueSlider(
        value: value.clamp(min, max).toDouble(),
        min: min,
        max: max,
        onChanged: onChanged,
        axis: axis,
      ),
    ],
  );
}

class _EditableSliderValue extends StatefulWidget {
  const _EditableSliderValue({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.spanish,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool spanish;
  final ValueChanged<double> onChanged;

  @override
  State<_EditableSliderValue> createState() => _EditableSliderValueState();
}

class _EditableSliderValueState extends State<_EditableSliderValue> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formattedValue);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _EditableSliderValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _controller.text = _formattedValue;
    }
  }

  String get _formattedValue => widget.value.toStringAsFixed(2);

  void _beginEditing() {
    final text = _formattedValue;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editing = true);
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) _finishEditing();
  }

  void _finishEditing() {
    if (!_editing) return;
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    final isValid =
        parsed != null &&
        parsed.isFinite &&
        parsed >= widget.min &&
        parsed <= widget.max;
    final nextValue = isValid ? parsed : widget.value;

    setState(() {
      _editing = false;
      _controller.text = nextValue.toStringAsFixed(2);
    });
    _focusNode.unfocus();
    if (isValid && nextValue != widget.value) widget.onChanged(nextValue);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return SizedBox(
        width: 56,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          textAlign: TextAlign.end,
          textInputAction: TextInputAction.done,
          keyboardType: TextInputType.numberWithOptions(
            decimal: true,
            signed: widget.min < 0,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
          ],
          style: Theme.of(context).textTheme.labelMedium,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
          onSubmitted: (_) => _finishEditing(),
          onEditingComplete: _finishEditing,
        ),
      );
    }

    return Tooltip(
      message: widget.spanish ? 'Presiona para editar' : 'Tap to edit',
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: _beginEditing,
        child: Text(
          _formattedValue,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
  }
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
