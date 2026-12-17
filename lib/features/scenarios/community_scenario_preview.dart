import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pets/catalog/pet_catalog.dart';
import '../pets/scene/pet_roaming_actor.dart' show maxVisiblePetActors;
import 'community_artwork_scenario_map.dart';
import 'scenario_camera_viewport.dart';
import 'scenario_catalog.dart';
import 'scenario_definition.dart';
import 'scenario_ground_backdrop.dart';
import 'scenario_repository.dart';
import 'scenario_scene_view.dart';

class CommunityScenarioPreview extends StatefulWidget {
  const CommunityScenarioPreview({
    super.key,
    required this.artworkId,
    required this.petCounts,
    this.myPetIds = const [],
    this.active = true,
    this.initialScene,
  });

  final String artworkId;
  final Map<String, int> petCounts;
  final List<String> myPetIds;
  final bool active;
  final ScenarioDefinition? initialScene;

  @override
  State<CommunityScenarioPreview> createState() =>
      _CommunityScenarioPreviewState();
}

class _CommunityScenarioPreviewState extends State<CommunityScenarioPreview> {
  final _repository = ScenarioRepository();
  final _transformationController = ScenarioCameraController();
  final _random = math.Random();
  final _variantSeedRandom = math.Random();
  String? _cameraSceneId;
  Size? _cameraWorldSize;
  Size? _cameraViewportSize;
  Size? _cameraAppliedViewportSize;
  ScenarioCameraSettings? _cameraSettings;
  bool _cameraInitialized = false;
  late Future<ScenarioDefinition> _scenario;
  late List<PetDefinition> _visiblePets;
  late int _variantSeed;

  @override
  void initState() {
    super.initState();
    _variantSeed = _nextVariantSeed();
    _scenario = widget.initialScene == null
        ? _loadScenario(widget.artworkId)
        : Future.value(widget.initialScene!);
    _visiblePets = _selectVisiblePetRoster();
  }

  @override
  void didUpdateWidget(covariant CommunityScenarioPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkId != widget.artworkId ||
        oldWidget.initialScene?.id != widget.initialScene?.id) {
      _cameraSceneId = null;
      _cameraWorldSize = null;
      _cameraViewportSize = null;
      _cameraAppliedViewportSize = null;
      _cameraSettings = null;
      _cameraInitialized = false;
      _scenario = widget.initialScene == null
          ? _loadScenario(widget.artworkId)
          : Future.value(widget.initialScene!);
    }
    if (!oldWidget.active && widget.active) {
      _variantSeed = _nextVariantSeed(previous: _variantSeed);
    }
    if (!_samePetPopulation(oldWidget, widget)) {
      _visiblePets = _selectVisiblePetRoster();
    }
  }

  Future<ScenarioDefinition> _loadScenario(String artworkId) async {
    final scene = await _repository.load(
      CommunityArtworkScenarioMap.scenarioIdForArtwork(artworkId),
    );
    if (mounted) {
      await Future.wait([
        ScenarioGroundBackdrop.prepareAsset(context, scene.groundAsset),
        ScenarioSceneView.prepareGroundAsset(scene.groundAsset),
      ]);
    }
    return scene;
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
      _resetCamera(scene, viewportSize, preserveView: preserveView);
    });
  }

  void _resetCamera(
    ScenarioDefinition scene,
    Size viewportSize, {
    required bool preserveView,
  }) {
    final previousViewportSize = _cameraAppliedViewportSize;
    _transformationController.configureBounds(
      worldSize: scene.worldSize,
      viewportSize: viewportSize,
    );
    _transformationController.value =
        preserveView && previousViewportSize != null
        ? ScenarioCameraViewport.preserveViewportCenter(
            _transformationController,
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
  }

  int _nextVariantSeed({int? previous}) {
    var seed = _variantSeedRandom.nextInt(0x7fffffff);
    if (seed == previous) seed = (seed + 1) % 0x7fffffff;
    return seed;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ScenarioDefinition>(
    future: _scenario,
    initialData: widget.initialScene,
    builder: (context, snapshot) {
      final scene = snapshot.data;
      if (scene == null) {
        return ScenarioGroundBackdrop(
          assetPath: 'assets/images/edificio/suelos/cesped-fruteria.webp',
          backgroundColor: Color(0xFF87A85C),
          camera: _transformationController,
        );
      }
      final active = widget.active && TickerMode.valuesOf(context).enabled;
      return LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = constraints.biggest;
          if (!viewportSize.width.isFinite ||
              !viewportSize.height.isFinite ||
              viewportSize.isEmpty) {
            return const SizedBox.shrink();
          }
          _scheduleCameraReset(scene, viewportSize);
          return Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: ScenarioGroundBackdrop(
                  assetPath: scene.groundAsset,
                  backgroundColor: scenarioColor(scene.backgroundColor),
                  camera: _transformationController,
                ),
              ),
              InteractiveViewer(
                key: ValueKey('construction-scene-${scene.id}'),
                transformationController: _transformationController,
                minScale: scene.camera.minZoom,
                maxScale: scene.camera.maxZoom,
                boundaryMargin:
                    ScenarioCameraViewport.boundaryMarginForMinimumZoom(
                      scene.worldSize,
                      viewportSize,
                      scene.camera.minZoom,
                    ),
                panEnabled: true,
                scaleEnabled: true,
                constrained: false,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: scene.worldSize.width,
                  height: scene.worldSize.height,
                  child: ScenarioSceneView(
                    definition: scene,
                    variantSeed: _variantSeed,
                    pets: _visiblePets,
                    maxRenderedPets: maxVisiblePetActors,
                    fillViewport: false,
                    active: active,
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  bool _samePetPopulation(
    CommunityScenarioPreview first,
    CommunityScenarioPreview second,
  ) {
    if (first.petCounts.length != second.petCounts.length ||
        first.petCounts.entries.any(
          (entry) => second.petCounts[entry.key] != entry.value,
        )) {
      return false;
    }
    final firstMine = first.myPetIds.toSet();
    final secondMine = second.myPetIds.toSet();
    return firstMine.length == secondMine.length &&
        firstMine.containsAll(secondMine);
  }

  List<PetDefinition> _selectVisiblePetRoster() {
    final petsById = {for (final pet in homePets) pet.id: pet};
    final mineById = <String, PetDefinition>{};
    for (final id in widget.myPetIds) {
      final pet = petsById[id];
      if (pet != null) mineById.putIfAbsent(id, () => pet);
    }

    final visible = mineById.values.take(maxVisiblePetActors).toList();
    final remaining = <String, int>{};
    var remainingCount = 0;
    for (final pet in homePets) {
      final count = (widget.petCounts[pet.id] ?? 0)
          .clamp(0, 0x7fffffff)
          .toInt();
      remaining[pet.id] = count;
      remainingCount += count;
    }

    for (final pet in visible) {
      final count = remaining[pet.id] ?? 0;
      if (count == 0) continue;
      remaining[pet.id] = count - 1;
      remainingCount--;
    }

    while (visible.length < maxVisiblePetActors && remainingCount > 0) {
      var selectedIndex = (_random.nextDouble() * remainingCount).floor();
      for (final pet in homePets) {
        final count = remaining[pet.id] ?? 0;
        if (selectedIndex >= count) {
          selectedIndex -= count;
          continue;
        }
        visible.add(pet);
        remaining[pet.id] = count - 1;
        remainingCount--;
        break;
      }
    }
    return visible;
  }
}
