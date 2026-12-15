import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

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
    this.previewZoom = 1,
    this.onCanvasTap,
    this.onCanvasLongPress,
    this.onCanvasDrag,
    this.onDuplicateSelected,
    this.onDeleteSelected,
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
  final double previewZoom;
  final ValueChanged<Offset>? onCanvasTap;
  final ValueChanged<Offset>? onCanvasLongPress;
  final ValueChanged<Offset>? onCanvasDrag;
  final VoidCallback? onDuplicateSelected;
  final VoidCallback? onDeleteSelected;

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
  Duration? _lastTick;
  Object? _assetError;
  bool _reducedMotion = false;

  Size get _worldSize =>
      widget.worldSizeOverride ?? widget.definition.worldSize;

  @override
  void initState() {
    super.initState();
    _simulation = _createSimulation();
    _ticker = createTicker(_tick);
    widget.pageAnimation?.addListener(_syncTicker);
    _loadAssets();
    _syncTicker();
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
        oldWidget.previewZoom != widget.previewZoom) {
      _paintRevision.value++;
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
    _paintRevision.value++;
  }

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
          keepAlive: path == widget.definition.groundAsset,
        );
        if (!mounted || !_requestedPaths.contains(path)) {
          _ScenarioImageCache.release(path);
          continue;
        }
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

  void _handleTap(TapUpDetails details, Size size) {
    final position = _worldPosition(details.localPosition, size);
    if (widget.onCanvasTap case final callback?) {
      callback(position);
    } else {
      _simulation.tap(position);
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
                previewZoom: widget.previewZoom,
                repaint: _paintRevision,
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleTap(details, size),
                onLongPressStart: widget.onCanvasLongPress == null
                    ? null
                    : (details) => _handleLongPress(details, size),
                onPanUpdate: widget.onCanvasDrag == null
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
    required this.previewZoom,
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
  final double previewZoom;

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
    final previewObject = _previewObject;
    if (previewObject != null) {
      final zoom = _fitPreviewZoom(previewObject, size, scale);
      final focus = _previewContentBounds(previewObject).center;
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
      _drawObject(canvas, object);
    }

    final actorsAndObjects = <_DepthItem>[
      for (final actor in actors)
        _DepthItem(actor.feetY(worldSize), actor: actor),
      for (final object in sorted)
        _DepthItem(object.sortYIn(worldSize), object: object),
    ]..sort((a, b) => a.depth.compareTo(b.depth));
    for (final item in actorsAndObjects) {
      if (item.actor case final actor?) {
        _drawActor(canvas, actor);
      } else if (item.object case final object?) {
        _drawObject(canvas, object);
      }
    }
    for (final object in front) {
      _drawObject(canvas, object);
    }

    canvas.restore();
  }

  ScenarioObject? get _previewObject {
    final id = previewObjectId;
    if (id == null) return null;
    for (final object in scene.objects) {
      if (object.id == id) return object;
    }
    return null;
  }

  double _fitPreviewZoom(ScenarioObject object, Size size, double scale) {
    final bounds = _previewContentBounds(object);
    if (bounds.isEmpty) return previewZoom;
    const previewMargin = 8.0;
    final widthZoom = (size.width - previewMargin * 2) / (bounds.width * scale);
    final heightZoom =
        (size.height - previewMargin * 2) / (bounds.height * scale);
    return math.min(previewZoom, math.min(widthZoom, heightZoom));
  }

  Rect _previewObjectBounds(ScenarioObject object) {
    final asset = scenarioAssetById(object.assetId);
    if (asset == null) return Rect.zero;
    final image = asset.path == null ? null : images[asset.path];
    final height = asset.logicalHeight * object.scale;
    final width = image == null ? height : height * image.width / image.height;
    final anchor = Offset(
      object.x * worldSize.width,
      object.y * worldSize.height,
    );
    return Rect.fromLTWH(
      anchor.dx - width * object.anchorX,
      anchor.dy - height * object.anchorY,
      width,
      height,
    );
  }

  Rect _previewContentBounds(ScenarioObject object) {
    final bounds = _previewObjectBounds(object);
    if (object.id != selectedObjectId ||
        object.depthMode != ScenarioDepthMode.ySorted) {
      return bounds;
    }
    final sortPoint = Offset(
      object.x * worldSize.width,
      object.sortYIn(worldSize),
    );
    return bounds.expandToInclude(
      Rect.fromCircle(center: sortPoint, radius: 7),
    );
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

  void _drawObject(Canvas canvas, ScenarioObject object) {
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
        ..strokeWidth = selected ? 2 : 1;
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
            ..strokeWidth = 1.5,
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
              ..strokeWidth = 2,
          );
        }
        canvas.drawCircle(
          sortPoint,
          7,
          Paint()
            ..color = const Color(0xFF7C8CFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        canvas.drawCircle(
          sortPoint,
          2.5,
          Paint()..color = const Color(0xFF7C8CFF),
        );
      }
      canvas.drawCircle(
        Offset(x, y),
        selected ? 5 : 3,
        Paint()..color = selected ? const Color(0xFFFFCE54) : Colors.white,
      );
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

  void _drawActor(Canvas canvas, PetRoamingActor actor) {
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
        (frame * actor.pet.frameSize).toDouble(),
        0,
        actor.pet.frameSize.toDouble(),
        actor.pet.frameSize.toDouble(),
      ),
      Rect.fromLTWH(0, 0, size, size),
      Paint()
        ..filterQuality = FilterQuality.none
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
      oldDelegate.fillViewport != fillViewport;
}

class _DepthItem {
  const _DepthItem(this.depth, {this.actor, this.object});

  final double depth;
  final PetRoamingActor? actor;
  final ScenarioObject? object;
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
