import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class ScenarioGroundBackdrop extends StatefulWidget {
  const ScenarioGroundBackdrop({
    super.key,
    required this.assetPath,
    required this.backgroundColor,
    required this.camera,
  });

  final String assetPath;
  final Color backgroundColor;
  final TransformationController camera;

  /// Loads a ground texture before its scene is placed on screen.
  static Future<void> prepareAsset(BuildContext context, String path) async {
    try {
      await _ScenarioGroundImageCache.load(context, path);
    } catch (error) {
      debugPrint('[SCENARIO_GROUND][ERROR] $path: $error');
    }
  }

  @override
  State<ScenarioGroundBackdrop> createState() => _ScenarioGroundBackdropState();
}

class _ScenarioGroundBackdropState extends State<ScenarioGroundBackdrop> {
  String? _resolvedPath;
  ui.Image? _image;
  int _loadGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant ScenarioGroundBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) _resolveImage();
  }

  void _resolveImage() {
    if (_resolvedPath == widget.assetPath) return;
    _resolvedPath = widget.assetPath;
    final generation = ++_loadGeneration;
    final cachedImage = _ScenarioGroundImageCache.cachedImage(widget.assetPath);
    if (cachedImage != null) {
      _image = cachedImage;
      return;
    }

    _ScenarioGroundImageCache.load(context, widget.assetPath).then((image) {
      if (!mounted || generation != _loadGeneration || image == null) return;
      setState(() => _image = image);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: CustomPaint(
      painter: _ScenarioGroundBackdropPainter(
        image: _image,
        backgroundColor: widget.backgroundColor,
        camera: widget.camera,
      ),
    ),
  );

  @override
  void dispose() {
    _loadGeneration++;
    super.dispose();
  }
}

abstract final class _ScenarioGroundImageCache {
  static final Map<String, ui.Image> _images = {};
  static final Map<String, Future<ui.Image?>> _pending = {};

  static ui.Image? cachedImage(String path) => _images[path];

  static Future<ui.Image?> load(BuildContext context, String path) {
    final cached = _images[path];
    if (cached != null) return Future.value(cached);
    final pending = _pending[path];
    if (pending != null) return pending;

    final completer = Completer<ui.Image?>();
    final stream = AssetImage(
      path,
    ).resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        _images[path] = info.image;
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (error, stackTrace) {
        debugPrint('[SCENARIO_GROUND][ERROR] $path: $error');
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    final future = completer.future;
    _pending[path] = future;
    future.whenComplete(() {
      if (identical(_pending[path], future)) _pending.remove(path);
    });
    stream.addListener(listener);
    return future;
  }
}

class _ScenarioGroundBackdropPainter extends CustomPainter {
  _ScenarioGroundBackdropPainter({
    required this.image,
    required this.backgroundColor,
    required this.camera,
  }) : super(repaint: camera);

  final ui.Image? image;
  final Color backgroundColor;
  final TransformationController camera;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(backgroundColor, BlendMode.src);
    final ground = image;
    if (ground == null || size.isEmpty) return;

    final visible = Rect.fromPoints(
      camera.toScene(Offset.zero),
      camera.toScene(Offset(size.width, size.height)),
    ).inflate(math.max(ground.width, ground.height).toDouble());

    canvas
      ..save()
      ..transform(camera.value.storage)
      ..drawRect(
        visible,
        Paint()
          ..shader = ui.ImageShader(
            ground,
            ui.TileMode.repeated,
            ui.TileMode.repeated,
            Matrix4.identity().storage,
          )
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _ScenarioGroundBackdropPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.camera != camera;
}
