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

  @override
  State<ScenarioGroundBackdrop> createState() => _ScenarioGroundBackdropState();
}

class _ScenarioGroundBackdropState extends State<ScenarioGroundBackdrop> {
  String? _resolvedPath;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ui.Image? _image;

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
    _removeImageListener();
    _resolvedPath = widget.assetPath;
    _image = null;

    final stream = AssetImage(
      widget.assetPath,
    ).resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        setState(() => _image = info.image);
      },
      onError: (error, stackTrace) {
        debugPrint('[SCENARIO_GROUND][ERROR] ${widget.assetPath}: $error');
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _removeImageListener() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _stream = null;
    _listener = null;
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
    _removeImageListener();
    super.dispose();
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
