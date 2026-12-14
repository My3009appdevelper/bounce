import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Camera transforms and pan limits for a scenario's logical world.
abstract final class ScenarioCameraViewport {
  /// Adds only the margin required to reach the minimum scale when the world
  /// becomes smaller than the viewport. The camera controller still clamps
  /// movement to the world itself.
  static EdgeInsets boundaryMarginForMinimumZoom(
    Size worldSize,
    Size viewportSize,
    double minimumZoom,
  ) {
    final safeScale = minimumZoom.isFinite && minimumZoom > 0
        ? minimumZoom
        : 1.0;
    final horizontal = math.max(
      0.0,
      (viewportSize.width / safeScale - worldSize.width) / 2,
    );
    final vertical = math.max(
      0.0,
      (viewportSize.height / safeScale - worldSize.height) / 2,
    );
    return EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical);
  }

  static Matrix4 clampTransformToWorld(
    Matrix4 transform,
    Size worldSize,
    Size viewportSize,
  ) {
    final scale = transform.entry(0, 0).abs();
    if (!scale.isFinite || scale <= 0) return transform;

    return transform.clone()
      ..setEntry(
        0,
        3,
        _clampTranslation(
          transform.entry(0, 3),
          worldSize.width,
          viewportSize.width,
          scale,
        ),
      )
      ..setEntry(
        1,
        3,
        _clampTranslation(
          transform.entry(1, 3),
          worldSize.height,
          viewportSize.height,
          scale,
        ),
      );
  }

  static Matrix4 transformForZoom(
    Size worldSize,
    Size viewportSize,
    double scale,
  ) {
    return transformForScenePoint(
      worldSize,
      viewportSize,
      scale,
      Offset(worldSize.width / 2, worldSize.height / 2),
    );
  }

  static Matrix4 preserveViewportCenter(
    TransformationController controller,
    Size previousViewportSize,
    Size nextViewportSize,
    Size worldSize,
  ) {
    final scale = controller.value.getMaxScaleOnAxis();
    final sceneCenter = controller.toScene(
      Offset(previousViewportSize.width / 2, previousViewportSize.height / 2),
    );
    return transformForScenePoint(
      worldSize,
      nextViewportSize,
      scale,
      sceneCenter,
    );
  }

  static Matrix4 transformForScenePoint(
    Size worldSize,
    Size viewportSize,
    double scale,
    Offset scenePoint,
  ) {
    final matrix = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(
        0,
        3,
        _clampTranslation(
          viewportSize.width / 2 - scenePoint.dx * scale,
          worldSize.width,
          viewportSize.width,
          scale,
        ),
      )
      ..setEntry(
        1,
        3,
        _clampTranslation(
          viewportSize.height / 2 - scenePoint.dy * scale,
          worldSize.height,
          viewportSize.height,
          scale,
        ),
      );
    return matrix;
  }

  static double _clampTranslation(
    double translation,
    double worldExtent,
    double viewportExtent,
    double scale,
  ) {
    final scaledExtent = worldExtent * scale;
    if (scaledExtent <= viewportExtent) {
      return (viewportExtent - scaledExtent) / 2;
    }
    return translation.clamp(viewportExtent - scaledExtent, 0.0).toDouble();
  }
}

/// Applies the scene's hard camera bounds to every transform update, including
/// gesture movement and InteractiveViewer's post-gesture inertia.
class ScenarioCameraController extends TransformationController {
  Size? _worldSize;
  Size? _viewportSize;

  void configureBounds({required Size worldSize, required Size viewportSize}) {
    _worldSize = worldSize;
    _viewportSize = viewportSize;
  }

  @override
  set value(Matrix4 nextValue) {
    final worldSize = _worldSize;
    final viewportSize = _viewportSize;
    super.value = worldSize == null || viewportSize == null
        ? nextValue
        : ScenarioCameraViewport.clampTransformToWorld(
            nextValue,
            worldSize,
            viewportSize,
          );
  }
}
