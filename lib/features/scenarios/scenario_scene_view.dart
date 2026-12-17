import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../materials/domain/home_material.dart';
import '../friends/home_visitors.dart';
import '../pets/catalog/pet_catalog.dart';
import '../pets/scene/pet_roaming_actor.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import 'scenario_catalog.dart';
import 'scenario_definition.dart';
import 'scenario_simulation.dart';

class ScenarioSceneView extends StatefulWidget {
  const ScenarioSceneView({
    super.key,
    required this.definition,
    required this.pets,
    this.worldSizeOverride,
    this.walkableBounds,
    this.totalPetCount,
    this.maxRenderedPets = 6,
    this.active = true,
    this.pageAnimation,
    this.showEditorGuides = false,
    this.selectedObjectId,
    this.simulate = true,
    this.useVariants = true,
    this.variantSeed,
    this.fillViewport = false,
    this.previewObjectId,
    this.previewFill = 1,
    this.previewPet,
    this.onCanvasTap,
    this.onCanvasLongPress,
    this.onCanvasDrag,
    this.onDuplicateSelected,
    this.onDeleteSelected,
    this.materialBubbles,
    this.onMaterialBubbleTap,
    this.gridCell,
    this.visitors,
  });

  final ScenarioDefinition definition;
  final List<PetDefinition> pets;
  final Size? worldSizeOverride;
  final Rect? walkableBounds;
  final int? totalPetCount;
  final int maxRenderedPets;
  final bool active;
  final Animation<double>? pageAnimation;
  final bool showEditorGuides;
  final String? selectedObjectId;
  final bool simulate;
  final bool useVariants;
  final int? variantSeed;
  final bool fillViewport;
  final String? previewObjectId;

  /// Parte de la vista que ocupa el objeto de la vista previa: 1 lo llena por
  /// completo, .5 ocupa la mitad.
  final double previewFill;

  /// Mascota de prueba de la vista previa. Se arrastra con el dedo para ver si
  /// queda delante o detrás del objeto y dónde no puede pasar.
  final PetDefinition? previewPet;
  final ValueChanged<Offset>? onCanvasTap;
  final ValueChanged<Offset>? onCanvasLongPress;
  final ValueChanged<Offset>? onCanvasDrag;
  final VoidCallback? onDuplicateSelected;
  final VoidCallback? onDeleteSelected;

  /// Material listo para recoger sobre cada mascota (id de mascota ->
  /// material). Se dibuja como un globito encima de ella.
  final ValueListenable<Map<String, HomeMaterial>>? materialBubbles;

  /// Se toca el globito (o la mascota) de la mascota con ese id. Devuelve lo
  /// que se recogió (o `null` si no había nada) para mostrar el "+N" flotante.
  final PendingMaterial? Function(String petId)? onMaterialBubbleTap;

  /// Lado de las casillas de la cuadrícula que se dibuja sobre el terreno
  /// ([walkableBounds]); `null` para no dibujarla.
  final double? gridCell;

  /// Amigos que visitaron la casa y pasean un rato por ella.
  final HomeVisitors? visitors;

  /// Decodes and retains a scene's ground texture before the scene is shown.
  static Future<void> prepareGroundAsset(String path) async {
    try {
      await _ScenarioImageCache.prepareGroundAsset(path);
    } catch (error) {
      debugPrint('[SCENARIO_GROUND][ERROR] $path: $error');
    }
  }

  @override
  State<ScenarioSceneView> createState() => _ScenarioSceneViewState();
}

class _ScenarioSceneViewState extends State<ScenarioSceneView>
    with SingleTickerProviderStateMixin {
  final Map<String, ui.Image> _images = {};
  final Set<String> _requestedPaths = {};
  final ValueNotifier<int> _paintRevision = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late ScenarioSimulation _simulation;
  final List<_MaterialGain> _gains = [];
  Duration? _lastTick;
  Object? _assetError;
  bool _reducedMotion = false;

  /// Pies de la mascota de prueba respecto al punto de apoyo del objeto.
  static const _previewPetStart = Offset(0, 8);
  Offset _previewPetFeet = _previewPetStart;
  PetRoamingActor? _previewActor;

  Size get _worldSize =>
      widget.worldSizeOverride ?? widget.definition.worldSize;

  @override
  void initState() {
    super.initState();
    _simulation = _createSimulation();
    _previewActor = _createPreviewActor();
    _ticker = createTicker(_tick);
    widget.pageAnimation?.addListener(_syncTicker);
    widget.materialBubbles?.addListener(_onBubblesChanged);
    widget.visitors?.addListener(_onVisitorsChanged);
    _placeVisitors();
    _loadAssets();
    _syncTicker();
  }

  void _placeVisitors() => widget.visitors?.place(
    _simulation.worldSize,
    obstacles: _simulation.obstacles,
    walkableBounds: widget.walkableBounds,
  );

  void _onVisitorsChanged() {
    if (!mounted) return;
    _placeVisitors();
    _loadAssets();
  }

  void _onBubblesChanged() {
    if (mounted) _paintRevision.value++;
  }

  PetRoamingActor? _createPreviewActor() => switch (widget.previewPet) {
    final pet? => PetRoamingActor(pet, random: math.Random(0)),
    null => null,
  };

  /// La mascota de prueba colocada junto al objeto de la vista previa.
  PetRoamingActor? _placedPreviewActor() {
    final actor = _previewActor;
    final object = _previewObjectIn(_simulation.scene, widget.previewObjectId);
    if (actor == null || object == null) return null;
    final world = _simulation.worldSize;
    final size = actor.renderSize(world);
    actor
      ..x = object.x * world.width + _previewPetFeet.dx - size / 2
      ..y = object.y * world.height + _previewPetFeet.dy - size;
    return actor;
  }

  void _dragPreviewPet(Offset delta, Size size) {
    final object = _previewObjectIn(_simulation.scene, widget.previewObjectId);
    if (object == null) return;
    final worldSize = _simulation.worldSize;
    final scale = widget.fillViewport
        ? math.max(size.width / worldSize.width, size.height / worldSize.height)
        : math.min(
            size.width / worldSize.width,
            size.height / worldSize.height,
          );
    final zoom = _fitPreviewZoom(
      _previewContentBounds(
        object,
        worldSize,
        _images,
        widget.selectedObjectId,
      ),
      size,
      scale,
      widget.previewFill,
    );
    _previewPetFeet += delta / (scale * zoom);
    _paintRevision.value++;
  }

  ScenarioSimulation _createSimulation() => ScenarioSimulation(
    definition: widget.definition,
    pets: widget.pets,
    totalPetCount: widget.totalPetCount,
    maxRenderedPets: widget.maxRenderedPets,
    useVariants: widget.useVariants,
    variantSeed: widget.variantSeed,
    worldSizeOverride: widget.worldSizeOverride,
    walkableBounds: widget.walkableBounds,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant ScenarioSceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageAnimation != widget.pageAnimation) {
      oldWidget.pageAnimation?.removeListener(_syncTicker);
      widget.pageAnimation?.addListener(_syncTicker);
    }
    if (oldWidget.materialBubbles != widget.materialBubbles) {
      oldWidget.materialBubbles?.removeListener(_onBubblesChanged);
      widget.materialBubbles?.addListener(_onBubblesChanged);
      _loadAssets();
    }
    if (oldWidget.visitors != widget.visitors) {
      oldWidget.visitors?.removeListener(_onVisitorsChanged);
      widget.visitors?.addListener(_onVisitorsChanged);
      _placeVisitors();
      _loadAssets();
    }
    final definitionChanged =
        oldWidget.definition != widget.definition ||
        oldWidget.useVariants != widget.useVariants ||
        oldWidget.worldSizeOverride != widget.worldSizeOverride ||
        oldWidget.walkableBounds != widget.walkableBounds;
    final variantSeedChanged = oldWidget.variantSeed != widget.variantSeed;
    final rosterChanged =
        oldWidget.maxRenderedPets != widget.maxRenderedPets ||
        !_samePetRoster(oldWidget.pets, widget.pets, widget.maxRenderedPets);
    if (definitionChanged || variantSeedChanged) {
      _simulation.updateDefinition(
        widget.definition,
        useVariants: widget.useVariants,
        variantSeed: widget.variantSeed,
        worldSizeOverride: widget.worldSizeOverride,
        walkableBounds: widget.walkableBounds,
      );
    }
    if (rosterChanged) {
      _simulation.updateRoster(
        widget.pets,
        maxRenderedPets: widget.maxRenderedPets,
      );
    }
    if (oldWidget.totalPetCount != widget.totalPetCount ||
        (rosterChanged && widget.totalPetCount == null)) {
      _simulation.totalPetCount = math
          .max(widget.totalPetCount ?? widget.pets.length, 0)
          .toInt();
    }
    if (definitionChanged || rosterChanged) {
      _loadAssets();
    }
    if (variantSeedChanged ||
        oldWidget.showEditorGuides != widget.showEditorGuides ||
        oldWidget.selectedObjectId != widget.selectedObjectId ||
        oldWidget.fillViewport != widget.fillViewport ||
        oldWidget.previewObjectId != widget.previewObjectId ||
        oldWidget.previewFill != widget.previewFill) {
      _paintRevision.value++;
    }
    if (oldWidget.previewPet?.id != widget.previewPet?.id) {
      _previewActor = _createPreviewActor();
      _previewPetFeet = _previewPetStart;
      _paintRevision.value++;
      _loadAssets();
    }
    _syncTicker();
  }

  bool _samePetRoster(
    List<PetDefinition> first,
    List<PetDefinition> second,
    int maxRenderedPets,
  ) {
    final visibleLimit = math.max(maxRenderedPets, 0).toInt();
    final firstVisible = first.take(visibleLimit).toList();
    final secondVisible = second.take(visibleLimit).toList();
    if (firstVisible.length != secondVisible.length) return false;
    for (var index = 0; index < firstVisible.length; index++) {
      if (firstVisible[index].id != secondVisible[index].id) return false;
    }
    return true;
  }

  bool get _canAnimate =>
      widget.active &&
      widget.simulate &&
      !_reducedMotion &&
      (widget.pageAnimation?.value == null ||
          (widget.pageAnimation!.value >= .5 &&
              widget.pageAnimation!.value < 1.5));

  void _syncTicker() {
    if (!mounted) return;
    if (_canAnimate && !_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    } else if (!_canAnimate && _ticker.isActive) {
      _ticker.stop();
      _lastTick = null;
    }
  }

  void _tick(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    if (previous == null) return;
    final dt = math.min(.05, (elapsed - previous).inMicroseconds / 1000000);
    _simulation.update(dt);
    widget.visitors?.update(
      dt,
      _simulation.worldSize,
      obstacles: _simulation.obstacles,
      walkableBounds: widget.walkableBounds,
    );
    if (_gains.isNotEmpty) {
      for (final gain in _gains) {
        gain.age += dt;
      }
      _gains.removeWhere((gain) => gain.age >= _MaterialGain.seconds);
    }
    _paintRevision.value++;
  }

  static final Set<String> _materialAssetPaths = {
    for (final material in HomeMaterial.values) material.asset,
  };

  Future<void> _loadAssets() async {
    final paths = <String>{widget.definition.groundAsset};
    for (final object in widget.definition.objects) {
      final path = scenarioAssetById(object.assetId)?.path;
      if (path != null) paths.add(path);
      for (final variant
          in widget.definition.assetVariants[object.assetId]?.assetIds ??
              object.variantAssetIds) {
        final variantPath = scenarioAssetById(variant)?.path;
        if (variantPath != null) paths.add(variantPath);
      }
    }
    for (final actor in _simulation.actors) {
      for (final clip in actor.pet.clips.keys) {
        paths.add(actor.pet.assetFor(clip));
      }
    }
    for (final visitor in widget.visitors?.all ?? const <HomeVisitor>[]) {
      paths.add(visitor.actor.pet.assetFor(PetAction.walk));
      for (final pet in visitor.pets) {
        for (final clip in pet.actor.pet.clips.keys) {
          paths.add(pet.actor.pet.assetFor(clip));
        }
      }
    }
    if (_previewActor case final actor?) {
      paths.add(actor.pet.assetFor(actor.action));
    }
    if (widget.materialBubbles != null) {
      for (final material in HomeMaterial.values) {
        paths.add(material.asset);
      }
    }

    final stalePaths = _requestedPaths.difference(paths);
    for (final path in stalePaths) {
      _requestedPaths.remove(path);
      _images.remove(path);
      _ScenarioImageCache.release(path);
    }
    _paintRevision.value++;

    for (final path in paths) {
      if (_requestedPaths.contains(path)) continue;
      _requestedPaths.add(path);
      final cachedImage = _ScenarioImageCache.cachedImage(path);
      if (cachedImage != null) _images[path] = cachedImage;
      try {
        final image = await _ScenarioImageCache.acquire(
          path,
          // Los iconos de materiales son pocos y chicos: se quedan en memoria
          // para que los globitos salgan completos al volver a Home.
          keepAlive:
              path == widget.definition.groundAsset ||
              _materialAssetPaths.contains(path),
        );
        // Si la vista se cerró o ya no usa la imagen, quien quitó la ruta ya
        // la liberó: liberarla otra vez se la quitaría a otra vista.
        if (!mounted) return;
        if (!_requestedPaths.contains(path)) continue;
        _images[path] = image;
        _paintRevision.value++;
      } catch (error) {
        if (!mounted) return;
        _assetError = error;
        _paintRevision.value++;
      }
    }
  }

  Offset _worldPosition(Offset local, Size size) {
    final worldSize = _worldSize;
    final scale = widget.fillViewport
        ? math.max(size.width / worldSize.width, size.height / worldSize.height)
        : math.min(
            size.width / worldSize.width,
            size.height / worldSize.height,
          );
    final left = (size.width - worldSize.width * scale) / 2;
    final top = (size.height - worldSize.height * scale) / 2;
    return Offset(
      ((local.dx - left) / scale).clamp(0, worldSize.width).toDouble(),
      ((local.dy - top) / scale).clamp(0, worldSize.height).toDouble(),
    );
  }

  Rect? _selectedObjectScreenRect(Size size) {
    final id = widget.selectedObjectId;
    if (id == null) return null;
    ScenarioObject? selected;
    for (final object in _simulation.scene.objects) {
      if (object.id == id) {
        selected = object;
        break;
      }
    }
    if (selected == null) return null;

    final asset = scenarioAssetById(selected.assetId);
    if (asset == null) return null;
    final image = asset.path == null ? null : _images[asset.path];
    if (asset.path != null && image == null) return null;

    final height = asset.logicalHeight * selected.scale;
    final width = image == null ? height : height * image.width / image.height;
    final worldSize = _worldSize;
    final worldRect = Rect.fromLTWH(
      selected.x * worldSize.width - width * selected.anchorX,
      selected.y * worldSize.height - height * selected.anchorY,
      width,
      height,
    );
    final scale = widget.fillViewport
        ? math.max(size.width / worldSize.width, size.height / worldSize.height)
        : math.min(
            size.width / worldSize.width,
            size.height / worldSize.height,
          );
    final offset = Offset(
      (size.width - worldSize.width * scale) / 2,
      (size.height - worldSize.height * scale) / 2,
    );
    return Rect.fromLTRB(
      offset.dx + worldRect.left * scale,
      offset.dy + worldRect.top * scale,
      offset.dx + worldRect.right * scale,
      offset.dy + worldRect.bottom * scale,
    );
  }

  Widget _selectedObjectToolbar(Size size) {
    final duplicate = widget.onDuplicateSelected;
    final delete = widget.onDeleteSelected;
    if (delete == null) return const SizedBox.shrink();
    final objectRect = _selectedObjectScreenRect(size);
    if (objectRect == null) return const SizedBox.shrink();

    final buttonSize = WoodPlaqueSize.medium.squareSide;
    const spacing = 8.0;
    final toolbarWidth = duplicate == null
        ? buttonSize
        : buttonSize * 2 + spacing;
    final maxLeft = math.max(0.0, size.width - toolbarWidth).toDouble();
    final maxTop = math.max(0.0, size.height - buttonSize).toDouble();
    final left = (objectRect.center.dx - toolbarWidth / 2)
        .clamp(0.0, maxLeft)
        .toDouble();
    final top = (objectRect.bottom - buttonSize / 2)
        .clamp(0.0, maxTop)
        .toDouble();
    final spanish = Localizations.localeOf(context).languageCode == 'es';

    return Positioned(
      left: left,
      top: top,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (duplicate != null) ...[
            WoodPlaqueButton(
              tooltip: spanish ? 'Duplicar objeto' : 'Duplicate object',
              onPressed: duplicate,
              size: WoodPlaqueSize.medium,
              variant: WoodPlaqueConfig.editorCanvasAction,
              child: const Icon(Icons.control_point_duplicate, size: 22),
            ),
            const SizedBox(width: spacing),
          ],
          WoodPlaqueButton(
            tooltip: spanish ? 'Eliminar objeto' : 'Delete object',
            onPressed: delete,
            size: WoodPlaqueSize.medium,
            variant: WoodPlaqueConfig.editorCanvasAction,
            child: const Icon(Icons.delete_outline, size: 22),
          ),
        ],
      ),
    );
  }

  /// Rectángulo (en el mundo) del globito de [sourceId], que es una mascota o
  /// un objeto colocado. `null` si no se ve todavía (le falta su icono) o no
  /// está en la escena.
  Rect? _bubbleRectFor(String sourceId, HomeMaterial material) {
    if (_images[material.asset] == null) return null;
    final worldSize = _simulation.worldSize;
    for (final actor in _simulation.actors) {
      if (actor.pet.id == sourceId) {
        return _materialBubbleRect(actor, worldSize);
      }
    }
    for (final object in _simulation.scene.objects) {
      if (object.assetId != sourceId) continue;
      final path = scenarioAssetById(object.assetId)?.path;
      return _objectBubbleRect(
        object,
        worldSize,
        path == null ? null : _images[path],
      );
    }
    return null;
  }

  /// Fuente (mascota u objeto) con material listo cuyo globito está en
  /// [position]. Las mascotas también se pueden tocar por el cuerpo; los
  /// objetos solo por el globito, para poder seguir seleccionándolos.
  String? _materialBubbleAt(Offset position) {
    final bubbles = widget.materialBubbles?.value;
    if (bubbles == null || bubbles.isEmpty) return null;
    final worldSize = _simulation.worldSize;
    for (final actor in _simulation.actors.reversed) {
      // Un globito sin su icono todavía no se dibuja, así que tampoco se toca.
      final material = bubbles[actor.pet.id];
      if (material == null || _images[material.asset] == null) continue;
      final body = actor.boundsIn(worldSize).inflate(4);
      final bubble = _materialBubbleRect(actor, worldSize).inflate(6);
      if (body.contains(position) || bubble.contains(position)) {
        return actor.pet.id;
      }
    }
    for (final object in _simulation.scene.objects.reversed) {
      final material = bubbles[object.assetId];
      if (material == null) continue;
      final rect = _bubbleRectFor(object.assetId, material);
      if (rect != null && rect.inflate(6).contains(position)) {
        return object.assetId;
      }
    }
    return null;
  }

  void _handleTap(TapUpDetails details, Size size) {
    final position = _worldPosition(details.localPosition, size);
    if (widget.onMaterialBubbleTap case final collect?) {
      if (_materialBubbleAt(position) case final petId?) {
        final rect = _bubbleRectFor(
          petId,
          widget.materialBubbles!.value[petId]!,
        );
        final collected = collect(petId);
        if (collected != null && rect != null && _canAnimate) {
          _gains.add(
            _MaterialGain(
              origin: rect.center,
              size: rect.width,
              label: collected.label ?? '${collected.amount}',
              material: collected.material,
            ),
          );
        }
        _paintRevision.value++;
        return;
      }
    }
    if (widget.onCanvasTap case final callback?) {
      callback(position);
    } else {
      _simulation.tap(position);
      widget.visitors?.tap(position, _simulation.worldSize);
      _paintRevision.value++;
    }
  }

  void _handleDrag(DragUpdateDetails details, Size size) {
    widget.onCanvasDrag?.call(_worldPosition(details.localPosition, size));
  }

  void _handleLongPress(LongPressStartDetails details, Size size) {
    widget.onCanvasLongPress?.call(_worldPosition(details.localPosition, size));
  }

  @override
  void dispose() {
    widget.pageAnimation?.removeListener(_syncTicker);
    widget.materialBubbles?.removeListener(_onBubblesChanged);
    widget.visitors?.removeListener(_onVisitorsChanged);
    _ticker.dispose();
    _paintRevision.dispose();
    for (final path in _requestedPaths) {
      _ScenarioImageCache.release(path);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = bounds.biggest;
      if (!size.width.isFinite || !size.height.isFinite || size.isEmpty) {
        return const SizedBox.shrink();
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _ScenarioPainter(
                scene: _simulation.scene,
                worldSize: _simulation.worldSize,
                walkableBounds: widget.walkableBounds,
                actors: _simulation.actors,
                images: _images,
                selectedObjectId: widget.selectedObjectId,
                showEditorGuides: widget.showEditorGuides,
                fillViewport: widget.fillViewport,
                previewObjectId: widget.previewObjectId,
                previewFill: widget.previewFill,
                previewActor: _placedPreviewActor,
                materialBubbles: widget.materialBubbles,
                gridCell: widget.gridCell,
                gains: _gains,
                visitors: widget.visitors,
                repaint: _paintRevision,
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleTap(details, size),
                onLongPressStart: widget.onCanvasLongPress == null
                    ? null
                    : (details) => _handleLongPress(details, size),
                onPanUpdate: widget.previewPet != null
                    ? (details) => _dragPreviewPet(details.delta, size)
                    : widget.onCanvasDrag == null
                    ? null
                    : (details) => _handleDrag(details, size),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          if (widget.onDeleteSelected != null)
            ValueListenableBuilder<int>(
              valueListenable: _paintRevision,
              builder: (context, _, _) => _selectedObjectToolbar(size),
            ),
          if (_simulation.totalPetCount > _simulation.actors.length)
            Positioned(
              right: 8,
              top: 8,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xCC302A35),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      '${_simulation.actors.length} / ${_simulation.totalPetCount} ${Localizations.localeOf(context).languageCode == 'es' ? 'mascotas' : 'pets'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_assetError != null)
            Positioned(
              left: 6,
              top: 6,
              child: Tooltip(
                message: '$_assetError',
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _ScenarioPainter extends CustomPainter {
  _ScenarioPainter({
    required this.scene,
    required this.worldSize,
    required this.walkableBounds,
    required this.actors,
    required this.images,
    required this.selectedObjectId,
    required this.showEditorGuides,
    required this.fillViewport,
    required this.previewObjectId,
    required this.previewFill,
    required this.previewActor,
    required this.materialBubbles,
    required this.gridCell,
    required this.gains,
    required this.visitors,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ScenarioDefinition scene;
  final Size worldSize;
  final Rect? walkableBounds;
  final List<PetRoamingActor> actors;
  final Map<String, ui.Image> images;
  final String? selectedObjectId;
  final bool showEditorGuides;
  final bool fillViewport;
  final String? previewObjectId;
  final double previewFill;
  final PetRoamingActor? Function() previewActor;
  final ValueListenable<Map<String, HomeMaterial>>? materialBubbles;
  final List<_MaterialGain> gains;
  final double? gridCell;
  final HomeVisitors? visitors;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = fillViewport
        ? math.max(size.width / worldSize.width, size.height / worldSize.height)
        : math.min(
            size.width / worldSize.width,
            size.height / worldSize.height,
          );
    final left = (size.width - worldSize.width * scale) / 2;
    final top = (size.height - worldSize.height * scale) / 2;
    canvas.save();
    canvas.translate(left, top);
    canvas.scale(scale);
    final previewObject = _previewObjectIn(scene, previewObjectId);
    // Las guías conservan su grosor en pantalla aunque se acerque mucho.
    var guide = 1.0;
    if (previewObject != null) {
      final bounds = _previewContentBounds(
        previewObject,
        worldSize,
        images,
        selectedObjectId,
      );
      final zoom = _fitPreviewZoom(bounds, size, scale, previewFill);
      guide = math.min(1.0, 3 / zoom);
      final focus = bounds.center;
      final viewportCenter = Offset(
        (size.width / 2 - left) / scale,
        (size.height / 2 - top) / scale,
      );
      canvas
        ..translate(viewportCenter.dx, viewportCenter.dy)
        ..scale(zoom)
        ..translate(-focus.dx, -focus.dy);
    }
    canvas.clipRect(Offset.zero & worldSize);
    _drawGround(canvas);
    _drawLockedLand(canvas);
    _drawGrid(canvas);

    final behind = scene.objects
        .where((object) => object.depthMode == ScenarioDepthMode.behind)
        .toList();
    final sorted =
        scene.objects
            .where((object) => object.depthMode == ScenarioDepthMode.ySorted)
            .toList()
          ..sort(
            (a, b) => a.sortYIn(worldSize).compareTo(b.sortYIn(worldSize)),
          );
    final front = scene.objects
        .where((object) => object.depthMode == ScenarioDepthMode.inFront)
        .toList();

    for (final object in behind) {
      _drawObject(canvas, object, guide);
    }
    final testPet = previewActor();

    final actorsAndObjects = <_DepthItem>[
      for (final actor in [...actors, ?testPet])
        _DepthItem(actor.feetY(worldSize), actor: actor),
      for (final object in sorted)
        _DepthItem(object.sortYIn(worldSize), object: object),
      for (final visitor in visitors?.all ?? const <HomeVisitor>[])
        for (final actor in [
          visitor.actor,
          for (final pet in visitor.pets) pet.actor,
        ])
          _DepthItem(
            actor.feetY(worldSize),
            actor: actor,
            opacity: visitor.opacity,
          ),
    ]..sort((a, b) => a.depth.compareTo(b.depth));
    for (final item in actorsAndObjects) {
      if (item.actor case final actor?) {
        _drawActor(canvas, actor, opacity: item.opacity);
      } else if (item.object case final object?) {
        _drawObject(canvas, object, guide);
      }
    }
    for (final object in front) {
      _drawObject(canvas, object, guide);
    }
    if (testPet != null) _drawFeet(canvas, testPet, guide);
    // Fuera del editor de escenarios (en Home) el objeto elegido se marca con
    // el cuadro de su sprite, por encima de todo para identificarlo.
    if (!showEditorGuides) _drawSelectionBox(canvas);
    // Los nombres van encima de todo para que siempre se lean.
    for (final visitor in visitors?.all ?? const <HomeVisitor>[]) {
      _drawVisitorName(canvas, visitor);
    }
    if (materialBubbles?.value case final bubbles? when bubbles.isNotEmpty) {
      for (final actor in actors) {
        final material = bubbles[actor.pet.id];
        if (material != null) {
          _drawMaterialBubble(
            canvas,
            _materialBubbleRect(actor, worldSize),
            actor.x,
            material,
          );
        }
      }
      for (final object in scene.objects) {
        final material = bubbles[object.assetId];
        if (material == null) continue;
        final path = scenarioAssetById(object.assetId)?.path;
        final rect = _objectBubbleRect(
          object,
          worldSize,
          path == null ? null : images[path],
        );
        if (rect != null) {
          _drawMaterialBubble(
            canvas,
            rect,
            object.x * worldSize.width,
            material,
          );
        }
      }
    }
    for (final gain in gains) {
      _drawMaterialGain(canvas, gain);
    }

    canvas.restore();
  }

  void _drawGround(Canvas canvas) {
    final bounds = Offset.zero & worldSize;
    canvas.drawRect(
      bounds,
      Paint()..color = scenarioColor(scene.backgroundColor),
    );
    final image = images[scene.groundAsset];
    if (image == null) return;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.ImageShader(
          image,
          ui.TileMode.repeated,
          ui.TileMode.repeated,
          Matrix4.identity().storage,
        )
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
  }

  void _drawLockedLand(Canvas canvas) {
    final allowed = walkableBounds;
    if (allowed == null) return;
    final world = Offset.zero & worldSize;
    final bounds = allowed.intersect(world);
    if (bounds.isEmpty || bounds == world) return;
    final paint = Paint()..color = const Color(0x66000000);
    if (bounds.top > world.top) {
      canvas.drawRect(
        Rect.fromLTRB(world.left, world.top, world.right, bounds.top),
        paint,
      );
    }
    if (bounds.bottom < world.bottom) {
      canvas.drawRect(
        Rect.fromLTRB(world.left, bounds.bottom, world.right, world.bottom),
        paint,
      );
    }
    if (bounds.left > world.left) {
      canvas.drawRect(
        Rect.fromLTRB(world.left, bounds.top, bounds.left, bounds.bottom),
        paint,
      );
    }
    if (bounds.right < world.right) {
      canvas.drawRect(
        Rect.fromLTRB(bounds.right, bounds.top, world.right, bounds.bottom),
        paint,
      );
    }
  }

  /// Punto donde pisa la mascota de prueba: rojo si por ahí no puede pasar.
  void _drawFeet(Canvas canvas, PetRoamingActor actor, double guide) {
    final size = actor.renderSize(worldSize);
    final radius = size * .18;
    final feet = Offset(actor.x + size / 2, actor.y + size - radius);
    final blocked = scene.objects.any(
      (object) =>
          object.blocksMovement &&
          (object.collisionRectIn(worldSize)?.inflate(radius).contains(feet) ??
              false),
    );
    canvas.drawCircle(
      feet,
      radius,
      Paint()
        ..color = blocked ? const Color(0xFFFF5A5A) : const Color(0xFF6BE38A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * guide,
    );
  }

  void _drawObject(Canvas canvas, ScenarioObject object, double guide) {
    final asset = scenarioAssetById(object.assetId);
    if (asset == null) return;
    final image = asset.path == null ? null : images[asset.path];
    if (asset.path != null && image == null) return;
    final height = asset.logicalHeight * object.scale;
    final width = image == null ? height : height * image.width / image.height;
    final x = object.x * worldSize.width;
    final y = object.y * worldSize.height;
    final destination = Rect.fromLTWH(
      x - width * object.anchorX,
      y - height * object.anchorY,
      width,
      height,
    );

    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        destination,
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false,
      );
    } else {
      _drawMarker(canvas, asset.kind, destination);
    }

    if (showEditorGuides) {
      final selected = object.id == selectedObjectId;
      final boundsPaint = Paint()
        ..color = selected ? const Color(0xFF00D5B3) : const Color(0x997F90A0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (selected ? 2 : 1) * guide;
      canvas.drawRect(destination, boundsPaint);
      final collision = object.collision;
      if (object.blocksMovement && collision != null) {
        final rect = object.collisionRectIn(worldSize)!;
        canvas.drawRect(
          rect,
          Paint()
            ..color = selected
                ? const Color(0x66FF3333)
                : const Color(0x447F1D1D)
            ..style = PaintingStyle.fill,
        );
        canvas.drawRect(
          rect,
          Paint()
            ..color = const Color(0xFFFF5A5A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * guide,
        );
      }
      if (selected && object.depthMode == ScenarioDepthMode.ySorted) {
        final sortPoint = Offset(x, object.sortYIn(worldSize));
        if (object.depthOffset.abs() > .001) {
          canvas.drawLine(
            Offset(x, y),
            sortPoint,
            Paint()
              ..color = const Color(0xCC7C8CFF)
              ..strokeWidth = 2 * guide,
          );
        }
        canvas.drawCircle(
          sortPoint,
          7 * guide,
          Paint()
            ..color = const Color(0xFF7C8CFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * guide,
        );
        canvas.drawCircle(
          sortPoint,
          2.5 * guide,
          Paint()..color = const Color(0xFF7C8CFF),
        );
      }
      canvas.drawCircle(
        Offset(x, y),
        (selected ? 5 : 3) * guide,
        Paint()..color = selected ? const Color(0xFFFFCE54) : Colors.white,
      );
    }
  }

  /// Cuadrícula para acomodar objetos, alineada con las casillas a las que se
  /// ajustan.
  void _drawGrid(Canvas canvas) {
    final cell = gridCell;
    if (cell == null || cell <= 0) return;
    final area = walkableBounds ?? (Offset.zero & worldSize);
    final paint = Paint()
      ..color = const Color(0x40FFF6E0)
      ..strokeWidth = 1;
    for (var x = (area.left / cell).ceil() * cell; x <= area.right; x += cell) {
      canvas.drawLine(Offset(x, area.top), Offset(x, area.bottom), paint);
    }
    for (var y = (area.top / cell).ceil() * cell; y <= area.bottom; y += cell) {
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), paint);
    }
  }

  void _drawSelectionBox(Canvas canvas) {
    final selectedId = selectedObjectId;
    if (selectedId == null) return;
    for (final object in scene.objects) {
      if (object.id != selectedId) continue;
      final box = RRect.fromRectAndRadius(
        _objectRect(object, worldSize, images),
        const Radius.circular(4),
      );
      canvas
        ..drawRRect(box, Paint()..color = const Color(0x2EFFF6E0))
        ..drawRRect(
          box,
          Paint()
            ..color = const Color(0xFF3B2A18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5,
        )
        ..drawRRect(
          box,
          Paint()
            ..color = const Color(0xFFFFF6E0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      return;
    }
  }

  void _drawMarker(Canvas canvas, ScenarioAssetKind kind, Rect rect) {
    final center = rect.center;
    if (kind == ScenarioAssetKind.flowerMarker) {
      final radius = rect.shortestSide * .24;
      for (var index = 0; index < 6; index++) {
        final angle = index * math.pi / 3;
        canvas.drawCircle(
          center + Offset(math.cos(angle), math.sin(angle)) * radius,
          radius * .68,
          Paint()..color = const Color(0xFFFFB8D0),
        );
      }
      canvas.drawCircle(
        center,
        radius * .48,
        Paint()..color = const Color(0xFFFFD54F),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, rect.bottom - 1),
          width: rect.width * .55,
          height: 5,
        ),
        Paint()..color = const Color(0x55334125),
      );
      return;
    }
    final stone = Path()
      ..moveTo(rect.left + rect.width * .1, rect.bottom)
      ..quadraticBezierTo(
        rect.left - 1,
        rect.top + rect.height * .35,
        center.dx,
        rect.top,
      )
      ..quadraticBezierTo(
        rect.right + 2,
        rect.top + rect.height * .3,
        rect.right - rect.width * .08,
        rect.bottom,
      )
      ..close();
    canvas.drawPath(stone, Paint()..color = const Color(0xFF8E8B94));
    canvas.drawPath(
      stone,
      Paint()
        ..color = const Color(0xFF595761)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, rect.bottom),
        width: rect.width * .9,
        height: 5,
      ),
      Paint()..color = const Color(0x55334125),
    );
  }

  /// "+N" con el icono del material, que sube y se desvanece al recogerlo.
  void _drawMaterialGain(Canvas canvas, _MaterialGain gain) {
    final t = (gain.age / _MaterialGain.seconds).clamp(0.0, 1.0).toDouble();
    final opacity = t < .6 ? 1.0 : 1 - (t - .6) / .4;
    final rise = Curves.easeOut.transform(t) * gain.size * 1.6;
    final fontSize = math.max(8.0, gain.size * .62);
    final painter = TextPainter(
      text: TextSpan(
        text: '+${gain.label}',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: const Color(0xFFFFF6E0).withValues(alpha: opacity),
          shadows: [
            Shadow(
              color: const Color(0xFF3B2A18).withValues(alpha: opacity),
              blurRadius: fontSize * .12,
              offset: Offset(0, fontSize * .06),
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final icon = images[gain.material.asset];
    final iconSize = fontSize * 1.1;
    final gap = icon == null ? 0.0 : fontSize * .12;
    final totalWidth = painter.width + (icon == null ? 0.0 : iconSize + gap);
    final left = gain.origin.dx - totalWidth / 2;
    final top = gain.origin.dy - rise - painter.height / 2;
    painter.paint(canvas, Offset(left, top));
    if (icon != null) {
      canvas.drawImageRect(
        icon,
        Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
        Rect.fromLTWH(
          left + painter.width + gap,
          top + (painter.height - iconSize) / 2,
          iconSize,
          iconSize,
        ),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
  }

  /// Globito con el material que la mascota tiene listo, flotando sobre ella.
  void _drawMaterialBubble(
    Canvas canvas,
    Rect baseRect,
    double phase,
    HomeMaterial material,
  ) {
    // El globito aparece cuando su icono ya cargó: nunca se ve vacío.
    final image = images[material.asset];
    if (image == null) return;
    final seconds = DateTime.now().millisecondsSinceEpoch / 1000;
    final rect = baseRect.shift(
      Offset(0, math.sin(seconds * 3 + phase) * baseRect.height * .06),
    );
    final center = rect.center;
    final radius = rect.width / 2;
    final fill = Paint()..color = const Color(0xF2FFF6E0);
    final border = Paint()
      ..color = const Color(0xFF7A5230)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * .1)
      ..strokeJoin = StrokeJoin.round;
    final tail = Path()
      ..moveTo(center.dx - radius * .3, center.dy + radius * .85)
      ..lineTo(center.dx, center.dy + radius * 1.3)
      ..lineTo(center.dx + radius * .3, center.dy + radius * .85)
      ..close();
    canvas
      ..drawPath(tail, fill)
      ..drawPath(tail, border)
      ..drawCircle(center, radius, fill)
      ..drawCircle(center, radius, border);

    final inner = rect.deflate(radius * .22);
    final aspect = image.width / image.height;
    final width = aspect >= 1 ? inner.width : inner.height * aspect;
    final height = aspect >= 1 ? inner.width / aspect : inner.height;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(center: inner.center, width: width, height: height),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _drawVisitorName(Canvas canvas, HomeVisitor visitor) {
    final opacity = visitor.opacity;
    if (opacity <= 0) return;
    final actor = visitor.actor;
    final size = actor.renderSize(worldSize);
    final painter = TextPainter(
      text: TextSpan(
        text: visitor.username,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: const Color(0xFFFFF6E0).withValues(alpha: opacity),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 90);
    // El letrero no se sale de la casa.
    final half = painter.width / 2 + 5;
    final center = (actor.x + size / 2)
        .clamp(half, math.max(half, worldSize.width - half))
        .toDouble();
    final top = math.max(0.0, actor.y - painter.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(center - half, top - 1, half * 2, painter.height + 2),
        const Radius.circular(7),
      ),
      Paint()..color = const Color(0xFF3B2A18).withValues(alpha: .8 * opacity),
    );
    painter.paint(canvas, Offset(center - painter.width / 2, top));
  }

  void _drawActor(Canvas canvas, PetRoamingActor actor, {double opacity = 1}) {
    final clip = actor.pet.clips[actor.action]!;
    final image = images[actor.pet.assetFor(actor.action)];
    if (image == null) return;
    final raw = (actor.elapsed / clip.seconds).floor();
    final once =
        actor.action == PetAction.sit ||
        actor.action == PetAction.lieDown ||
        actor.action == PetAction.surprise;
    final frame = once ? math.min(raw, clip.frames - 1) : raw % clip.frames;
    final size = actor.renderSize(worldSize);
    canvas.save();
    if (!actor.right) {
      canvas.translate(actor.x + size, actor.y);
      canvas.scale(-1, 1);
    } else {
      canvas.translate(actor.x, actor.y);
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(
        ((clip.firstFrame + frame) * actor.pet.frameSize).toDouble(),
        0,
        actor.pet.frameSize.toDouble(),
        actor.pet.frameSize.toDouble(),
      ),
      Rect.fromLTWH(0, 0, size, size),
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, opacity)
        // Los visitantes vienen en grande: reducirlos sin suavizar los rompe.
        ..filterQuality = actor.pet.frameSize > 256
            ? FilterQuality.medium
            : FilterQuality.none
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ScenarioPainter oldDelegate) =>
      oldDelegate.scene != scene ||
      oldDelegate.worldSize != worldSize ||
      oldDelegate.walkableBounds != walkableBounds ||
      oldDelegate.actors != actors ||
      oldDelegate.images != images ||
      oldDelegate.selectedObjectId != selectedObjectId ||
      oldDelegate.showEditorGuides != showEditorGuides ||
      oldDelegate.gridCell != gridCell ||
      oldDelegate.fillViewport != fillViewport;
}

ScenarioObject? _previewObjectIn(ScenarioDefinition scene, String? id) {
  if (id == null) return null;
  for (final object in scene.objects) {
    if (object.id == id) return object;
  }
  return null;
}

/// Rectángulo del sprite de [object] en el mundo.
Rect _objectRect(
  ScenarioObject object,
  Size worldSize,
  Map<String, ui.Image> images,
) {
  final asset = scenarioAssetById(object.assetId);
  if (asset == null) return Rect.zero;
  final image = asset.path == null ? null : images[asset.path];
  final height = asset.logicalHeight * object.scale;
  final width = image == null ? height : height * image.width / image.height;
  return Rect.fromLTWH(
    object.x * worldSize.width - width * object.anchorX,
    object.y * worldSize.height - height * object.anchorY,
    width,
    height,
  );
}

/// Lo que la vista previa debe encuadrar: el sprite y su punto de orden.
Rect _previewContentBounds(
  ScenarioObject object,
  Size worldSize,
  Map<String, ui.Image> images,
  String? selectedObjectId,
) {
  final bounds = _objectRect(object, worldSize, images);
  if (object.id != selectedObjectId ||
      object.depthMode != ScenarioDepthMode.ySorted) {
    return bounds;
  }
  return bounds.expandToInclude(
    Rect.fromCircle(
      center: Offset(object.x * worldSize.width, object.sortYIn(worldSize)),
      radius: 1,
    ),
  );
}

double _fitPreviewZoom(Rect bounds, Size size, double scale, double fill) {
  if (bounds.isEmpty) return 1;
  const margin = 8.0;
  final widthZoom = (size.width - margin * 2) / (bounds.width * scale);
  final heightZoom = (size.height - margin * 2) / (bounds.height * scale);
  return math.min(widthZoom, heightZoom) * fill;
}

/// Globito de material sobre la cabeza de [actor], en coordenadas del mundo.
Rect _materialBubbleRect(PetRoamingActor actor, Size worldSize) {
  final size = actor.renderSize(worldSize);
  final side = math.max(size * .8, 16.0);
  return Rect.fromLTWH(
    actor.x + size / 2 - side / 2,
    actor.y + size * .15 - side,
    side,
    side,
  );
}

/// "+N" flotante que sale al recoger un material.
class _MaterialGain {
  _MaterialGain({
    required this.origin,
    required this.size,
    required this.label,
    required this.material,
  });

  static const seconds = 1.1;

  final Offset origin;
  final double size;
  final String label;
  final HomeMaterial material;
  double age = 0;
}

/// Globito de material de un objeto colocado: sobre su parte de arriba.
Rect? _objectBubbleRect(
  ScenarioObject object,
  Size worldSize,
  ui.Image? image,
) {
  final asset = scenarioAssetById(object.assetId);
  if (asset == null) return null;
  final height = asset.logicalHeight * object.scale;
  final width = image == null ? height : height * image.width / image.height;
  final left = object.x * worldSize.width - width * object.anchorX;
  final top = object.y * worldSize.height - height * object.anchorY;
  final side = math.max(height * .4, 16.0);
  return Rect.fromLTWH(
    left + width / 2 - side / 2,
    top + height * .12 - side,
    side,
    side,
  );
}

class _DepthItem {
  const _DepthItem(this.depth, {this.actor, this.object, this.opacity = 1});

  final double depth;
  final PetRoamingActor? actor;
  final ScenarioObject? object;
  final double opacity;
}

class _SharedScenarioImage {
  _SharedScenarioImage(this.imageFuture);

  final Future<ui.Image> imageFuture;
  int references = 0;
  bool keepAlive = false;
  ui.Image? image;
}

class _ScenarioImageCache {
  static final Map<String, _SharedScenarioImage> _images = {};

  static ui.Image? cachedImage(String path) => _images[path]?.image;

  static Future<void> prepareGroundAsset(String path) async {
    await acquire(path, keepAlive: true);
    release(path);
  }

  static Future<ui.Image> acquire(String path, {bool keepAlive = false}) async {
    final entry = _images.putIfAbsent(
      path,
      () => _SharedScenarioImage(_decode(path)),
    );
    entry.keepAlive = entry.keepAlive || keepAlive;
    entry.references++;
    try {
      final image = await entry.imageFuture;
      entry.image = image;
      return image;
    } catch (_) {
      release(path);
      rethrow;
    }
  }

  static void release(String path) {
    final entry = _images[path];
    if (entry == null) return;
    if (entry.references > 0) entry.references--;
    if (entry.references > 0 || entry.keepAlive) return;
    _images.remove(path);
    entry.imageFuture.then((image) => image.dispose()).catchError((_) {});
  }

  static Future<ui.Image> _decode(String path) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}
