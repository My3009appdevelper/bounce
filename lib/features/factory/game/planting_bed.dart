import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

/// One independent bed in a floor's grid.
class BedPlot {
  const BedPlot(this.row, this.column);

  final int row;
  final int column;
}

class PlantingBed {
  /// Flame carga las imágenes desde `assets/images/`.
  static String imageFor(String asset) =>
      asset.replaceFirst('assets/images/', '');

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

  /// La madera dentro de un bancal dibujado a [size] (lo demás del recorte es
  /// transparente), siguiendo sus esquinas escalonadas.
  static List<Rect> woodIn(Size size) {
    Rect part(double l, double t, double r, double b) => Rect.fromLTRB(
      (l - left) * size.width / width,
      (t - top) * size.height / height,
      (r - left) * size.width / width,
      (b - top) * size.height / height,
    );
    return [
      part(196, 173, 1206, 189),
      part(177, 189, 1225, 911),
      part(194, 911, 1208, 932),
      part(206, 932, 1196, 951),
    ];
  }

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
