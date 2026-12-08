import 'dart:math' as math;

/// One independent bed in the shared 3 × 2 layout.
class BedPlot {
  const BedPlot(this.row, this.column);

  final int row;
  final int column;
}

class PlantingBed {
  static const asset = 'bancal-rectangular-individual.png';

  // Crop the outer transparent margin, leaving the wooden frame intact.
  static const left = 164.0;
  static const top = 164.0;
  static const right = 1239.0;
  static const bottom = 960.0;
  static const width = right - left;
  static const height = bottom - top;

  // The four inner edges of the frame bound the soil and the simulation.
  static const soilLeft = 245.0;
  static const soilTop = 248.0;
  static const soilRight = 1158.0;
  static const soilBottom = 862.0;
  static const pixelsPerUnit = (soilBottom - soilTop) / 1.5;
  static const _halfWidth = (soilRight - soilLeft) / (2 * pixelsPerUnit);
  static const _halfHeight = (soilBottom - soilTop) / (2 * pixelsPerUnit);

  static const physicsVertices = [
    math.Point(-_halfWidth, -_halfHeight),
    math.Point(_halfWidth, -_halfHeight),
    math.Point(_halfWidth, _halfHeight),
    math.Point(-_halfWidth, _halfHeight),
  ];
}
