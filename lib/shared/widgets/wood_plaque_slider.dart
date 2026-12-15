import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

/// A horizontal or vertical slider with a fixed-size wooden plaque thumb.
class WoodPlaqueSlider extends StatelessWidget {
  const WoodPlaqueSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.axis = Axis.horizontal,
    this.verticalExtent = 180,
    super.key,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final Axis axis;
  final double verticalExtent;

  static const _trackThickness = 6.0;

  double get _thumbLength => axis == Axis.horizontal
      ? WoodPlaqueSize.small.squareSide
      : WoodPlaqueSize.small.rectangleWidth;

  double get _thumbCrossExtent => axis == Axis.horizontal
      ? WoodPlaqueSize.small.squareSide
      : WoodPlaqueSize.small.rectangleHeight;

  double get _progress {
    if (max <= min) return 0;
    return ((value.clamp(min, max) - min) / (max - min))
        .clamp(0.0, 1.0)
        .toDouble();
  }

  void _updateValue(double mainAxisPosition, double travel) {
    if (max <= min || travel <= 0) return;
    var progress = ((mainAxisPosition - _thumbLength / 2) / travel).clamp(
      0.0,
      1.0,
    );
    if (axis == Axis.vertical) progress = 1 - progress;
    onChanged(min + (max - min) * progress);
  }

  @override
  Widget build(BuildContext context) {
    final current = value.clamp(min, max).toDouble();
    final step = (max - min) / 100;
    final canChange = step.isFinite && step > 0;
    final horizontal = axis == Axis.horizontal;
    return Semantics(
      slider: true,
      value: current.toStringAsFixed(2),
      increasedValue: math.min(max, current + step).toStringAsFixed(2),
      decreasedValue: math.max(min, current - step).toStringAsFixed(2),
      onIncrease: canChange
          ? () => onChanged(math.min(max, current + step))
          : null,
      onDecrease: canChange
          ? () => onChanged(math.max(min, current - step))
          : null,
      child: SizedBox(
        width: horizontal ? double.infinity : _thumbCrossExtent,
        height: horizontal ? _thumbCrossExtent : verticalExtent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final extent = horizontal
                ? constraints.maxWidth
                : constraints.maxHeight;
            if (!extent.isFinite || extent <= _thumbLength) {
              return const SizedBox.shrink();
            }
            final travel = extent - _thumbLength;
            final progress = _progress;
            final position = horizontal
                ? progress * travel
                : (1 - progress) * travel;
            final thumb = _thumb();
            final gestureDetector = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _updateValue(
                horizontal
                    ? details.localPosition.dx
                    : details.localPosition.dy,
                travel,
              ),
              onHorizontalDragUpdate: horizontal
                  ? (details) => _updateValue(details.localPosition.dx, travel)
                  : null,
              onVerticalDragUpdate: horizontal
                  ? null
                  : (details) => _updateValue(details.localPosition.dy, travel),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (horizontal) ...[
                    Positioned(
                      left: _thumbLength / 2,
                      right: _thumbLength / 2,
                      top: (_thumbCrossExtent - _trackThickness) / 2,
                      height: _trackThickness,
                      child: const _SliderTrack(),
                    ),
                    Positioned(
                      left: position,
                      top: 0,
                      width: _thumbLength,
                      height: _thumbCrossExtent,
                      child: thumb,
                    ),
                  ] else ...[
                    Positioned(
                      top: _thumbLength / 2,
                      bottom: _thumbLength / 2,
                      left: (_thumbCrossExtent - _trackThickness) / 2,
                      width: _trackThickness,
                      child: const _SliderTrack(),
                    ),
                    Positioned(
                      top: position,
                      left: 0,
                      width: _thumbCrossExtent,
                      height: _thumbLength,
                      child: thumb,
                    ),
                  ],
                ],
              ),
            );

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: gestureDetector,
            );
          },
        ),
      ),
    );
  }

  Widget _thumb() => IgnorePointer(
    child: axis == Axis.horizontal
        ? WoodPlaque(
            size: WoodPlaqueSize.small,
            variant: WoodPlaqueConfig.editorSliderThumb,
            child: const Icon(
              Icons.drag_indicator_rounded,
              size: 18,
              color: Color(0xFF542D12),
            ),
          )
        : RotatedBox(
            quarterTurns: 1,
            child: WoodPlaque(
              size: WoodPlaqueSize.small,
              variant: WoodPlaqueConfig.editorScrollbarThumb,
              child: const Icon(
                Icons.drag_indicator_rounded,
                size: 18,
                color: Color(0xFF542D12),
              ),
            ),
          ),
  );
}

class _SliderTrack extends StatelessWidget {
  const _SliderTrack();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x66452B17),
      borderRadius: BorderRadius.circular(8),
    ),
  );
}
