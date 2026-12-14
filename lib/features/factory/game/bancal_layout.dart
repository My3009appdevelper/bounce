import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../catalog/floor_catalog.dart';
import 'planting_bed.dart';

/// Positions the artwork, physics bounds and tap target on the same grid.
class BancalLayout {
  factory BancalLayout(
    Size viewport,
    FloorDefinition floor, {
    int? visibleCount,
  }) {
    final count = visibleCount ?? floor.products.length;
    final columns = math.min(floor.columnCount, count);
    final rows = columns == 0 ? 0 : (count + columns - 1) ~/ columns;
    return BancalLayout._(viewport, count, columns, rows);
  }

  BancalLayout._(
    this.viewport,
    this.plotCount,
    this.columnCount,
    this.rowCount,
  );

  static const _columnGap = 8.0;
  static const _rowGap = 5.0;
  static double _maxCaptionHeight(int columns) => columns == 1 ? 86 : 58;

  /// Gives every row room at the available width inside the scroll view.
  static double scrollHeight(double width, int columns, int plotCount) {
    if (plotCount == 0) return 0;
    final visibleColumns = math.min(columns, plotCount);
    final rows = (plotCount + visibleColumns - 1) ~/ visibleColumns;
    final bedWidth =
        (width - (visibleColumns - 1) * _columnGap) / visibleColumns;
    final bedHeight =
        math.max(0.0, bedWidth) * PlantingBed.height / PlantingBed.width;
    return rows * (bedHeight + _maxCaptionHeight(visibleColumns)) +
        (rows - 1) * _rowGap;
  }

  final Size viewport;
  final int plotCount;
  final int columnCount;
  final int rowCount;

  double get _verticalGaps => math.max(0, rowCount - 1) * _rowGap;
  late final double captionHeight = rowCount == 0
      ? 0
      : math.min(
          _maxCaptionHeight(columnCount),
          viewport.height * .38 / rowCount,
        );
  late final double scale = rowCount == 0
      ? 0
      : math.max(
          0.0,
          math.min(
            (viewport.width - (columnCount - 1) * _columnGap) /
                (columnCount * PlantingBed.width),
            (viewport.height - _verticalGaps - rowCount * captionHeight) /
                (rowCount * PlantingBed.height),
          ),
        );
  bool get hasRoom => scale > 0;

  double get _bedWidth => PlantingBed.width * scale;
  double get _bedHeight => PlantingBed.height * scale;
  double get _rowHeight => _bedHeight + captionHeight;
  double get _gridHeight => rowCount * _rowHeight + _verticalGaps;

  BedPlot plotAt(int index) =>
      BedPlot(index ~/ columnCount, index % columnCount);

  Rect plotBounds(BedPlot plot) {
    final inRow = math.min(columnCount, plotCount - plot.row * columnCount);
    final rowWidth = inRow * _bedWidth + (inRow - 1) * _columnGap;
    return Rect.fromLTWH(
      (viewport.width - rowWidth) / 2 + plot.column * (_bedWidth + _columnGap),
      viewport.height -
          _gridHeight +
          plot.row * (_rowHeight + _rowGap) +
          captionHeight,
      _bedWidth,
      _bedHeight,
    );
  }

  Rect plotHeader(BedPlot plot) {
    final bounds = plotBounds(plot);
    return Rect.fromLTWH(
      bounds.left,
      bounds.top - captionHeight,
      bounds.width,
      captionHeight,
    );
  }

  Rect playBounds(BedPlot plot) {
    final outer = plotBounds(plot);
    return Rect.fromLTRB(
      outer.left + (PlantingBed.soilLeft - PlantingBed.left) * scale,
      outer.top + (PlantingBed.soilTop - PlantingBed.top) * scale,
      outer.left + (PlantingBed.soilRight - PlantingBed.left) * scale,
      outer.top + (PlantingBed.soilBottom - PlantingBed.top) * scale,
    );
  }
}
