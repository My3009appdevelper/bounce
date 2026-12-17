import 'dart:math' as math;
import 'dart:ui';

/// Cómo se arma y dónde se pone la máquina de gacha en Mascotas. Se ajusta en
/// Escenarios.
///
/// Las medidas de la máquina van en unidades del mueble: 512 es su ancho y el
/// (0, 0) su esquina de arriba a la izquierda. La posición en el jardín va en
/// fracciones del área donde andan las mascotas.
class GachaMachineLayout {
  const GachaMachineLayout({
    this.x = .846,
    this.y = .624,
    this.size = .264,
    this.globeSize = 586,
    this.globeY = -115,
    this.knobSize = 124,
    this.knobY = 157,
    this.capsuleSize = 124,
    this.hitboxX = 256,
    this.hitboxY = 355,
    this.hitboxWidth = 460,
    this.hitboxHeight = 146,
    this.depthY = 355,
  });

  /// Centro y base del mueble en el jardín.
  final double x, y;

  /// Ancho del mueble, en fracción del ancho del jardín.
  final double size;

  /// Bola de cristal: ancho y altura de su centro.
  final double globeSize, globeY;

  /// Perilla: ancho y altura de su centro.
  final double knobSize, knobY;
  final double capsuleSize;

  /// Base que las mascotas no pisan: centro y medidas.
  final double hitboxX, hitboxY, hitboxWidth, hitboxHeight;

  /// Punto de orden: la altura que decide quién se ve detrás o enfrente.
  final double depthY;

  static const furnitureWidth = 512.0;

  /// Donde el dibujo del mueble toca el piso.
  static const floorY = 492.0;

  /// Todo lo que ocupa el dibujo, en unidades del mueble.
  Rect get bounds => Rect.fromLTRB(
    math.min(0, furnitureWidth / 2 - globeSize / 2),
    math.min(0, globeY - globeSize / 2),
    math.max(furnitureWidth, furnitureWidth / 2 + globeSize / 2),
    furnitureWidth,
  );

  /// Dónde queda el dibujo completo en un jardín de [area].
  Rect rectIn(Size area) {
    final unit = size * area.width / furnitureWidth;
    final origin = Offset(
      x * area.width - furnitureWidth / 2 * unit,
      y * area.height - floorY * unit,
    );
    final box = bounds;
    return Rect.fromLTRB(
      origin.dx + box.left * unit,
      origin.dy + box.top * unit,
      origin.dx + box.right * unit,
      origin.dy + box.bottom * unit,
    );
  }

  /// Borde de arriba del cristal en el jardín (el dibujo de la bola trae 24 de
  /// sus 512 puntos vacíos arriba).
  double glassTopIn(Size area) =>
      y * area.height +
      (globeY - globeSize / 2 + globeSize * 24 / 512 - floorY) *
          size *
          area.width /
          furnitureWidth;

  /// La misma máquina, achicada si con el botón de [signHeight] no cabe de
  /// alto en [area]. Su base no se mueve.
  GachaMachineLayout fitting(Size area, double signHeight) {
    // Del piso al borde de arriba del cristal, en unidades del mueble.
    final tall = floorY - (globeY - globeSize / 2 + globeSize * 24 / 512);
    final room = y * area.height - signHeight;
    if (tall <= 0 || room <= 0 || area.width <= 0) return this;
    final fits = room / tall * furnitureWidth / area.width;
    return fits < size ? copyWith(size: fits) : this;
  }

  /// La base que bloquea el paso, en el jardín. `null` si no tiene.
  Rect? hitboxIn(Size area) {
    if (hitboxWidth <= 0 || hitboxHeight <= 0) return null;
    final unit = size * area.width / furnitureWidth;
    return Rect.fromCenter(
      center: Offset(
        x * area.width + (hitboxX - furnitureWidth / 2) * unit,
        y * area.height + (hitboxY - floorY) * unit,
      ),
      width: hitboxWidth * unit,
      height: hitboxHeight * unit,
    );
  }

  /// Las mascotas con los pies por encima de esta altura se ven detrás.
  double sortYIn(Size area) =>
      y * area.height + (depthY - floorY) * size * area.width / furnitureWidth;

  GachaMachineLayout copyWith({
    double? x,
    double? y,
    double? size,
    double? globeSize,
    double? globeY,
    double? knobSize,
    double? knobY,
    double? capsuleSize,
    double? hitboxX,
    double? hitboxY,
    double? hitboxWidth,
    double? hitboxHeight,
    double? depthY,
  }) => GachaMachineLayout(
    x: x ?? this.x,
    y: y ?? this.y,
    size: size ?? this.size,
    globeSize: globeSize ?? this.globeSize,
    globeY: globeY ?? this.globeY,
    knobSize: knobSize ?? this.knobSize,
    knobY: knobY ?? this.knobY,
    capsuleSize: capsuleSize ?? this.capsuleSize,
    hitboxX: hitboxX ?? this.hitboxX,
    hitboxY: hitboxY ?? this.hitboxY,
    hitboxWidth: hitboxWidth ?? this.hitboxWidth,
    hitboxHeight: hitboxHeight ?? this.hitboxHeight,
    depthY: depthY ?? this.depthY,
  );

  Map<String, double> toJson() => {
    'x': x,
    'y': y,
    'size': size,
    'globe_size': globeSize,
    'globe_y': globeY,
    'knob_size': knobSize,
    'knob_y': knobY,
    'capsule_size': capsuleSize,
    'hitbox_x': hitboxX,
    'hitbox_y': hitboxY,
    'hitbox_width': hitboxWidth,
    'hitbox_height': hitboxHeight,
    'depth_y': depthY,
  };

  factory GachaMachineLayout.fromJson(Map<String, dynamic> json) {
    const base = GachaMachineLayout();
    double read(String key, double fallback) => switch (json[key]) {
      final num value when value.isFinite => value.toDouble(),
      _ => fallback,
    };
    return GachaMachineLayout(
      x: read('x', base.x),
      y: read('y', base.y),
      size: read('size', base.size),
      globeSize: read('globe_size', base.globeSize),
      globeY: read('globe_y', base.globeY),
      knobSize: read('knob_size', base.knobSize),
      knobY: read('knob_y', base.knobY),
      capsuleSize: read('capsule_size', base.capsuleSize),
      hitboxX: read('hitbox_x', base.hitboxX),
      hitboxY: read('hitbox_y', base.hitboxY),
      hitboxWidth: read('hitbox_width', base.hitboxWidth),
      hitboxHeight: read('hitbox_height', base.hitboxHeight),
      // Un ajuste guardado sin punto de orden usaba el centro de la base.
      depthY: read('depth_y', read('hitbox_y', base.depthY)),
    );
  }
}
