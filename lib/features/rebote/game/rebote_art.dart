import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../domain/rebote_scenario.dart';

/// Los dibujos de Rebote ya cargados y cómo se pinta un escenario. Lo usan el
/// juego y el editor. Avisa cada vez que llega un dibujo.
class ReboteArt extends ChangeNotifier {
  final _images = <String, ui.Image>{};
  final _asked = <String>{};
  bool _disposed = false;

  ui.Image? operator [](String asset) => _images[asset];

  static String tile(int mask) =>
      'assets/images/backgrounds/paths/camino_'
      '${mask.toString().padLeft(2, '0')}.webp';

  /// Carga [asset] una sola vez, al ancho dado para que no salga dentado.
  void ask(String asset, {int? width}) {
    if (_asked.add(asset)) unawaited(_load(asset, width));
  }

  void askScenario(ReboteScenario scenario) {
    ask(scenario.ground, width: 512);
    ask(scenario.house, width: 256);
    for (var mask = 0; mask < 16; mask++) {
      ask(tile(mask));
    }
    for (final zone in scenario.zones) {
      ask(zone.shape.asset);
    }
    for (final object in scenario.objects) {
      ask(object.image, width: 192);
    }
  }

  Future<void> _load(String asset, int? width) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        targetWidth: width,
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (_disposed) {
        image.dispose();
        return;
      }
      _images[asset] = image;
      notifyListeners();
    } catch (error) {
      debugPrint('[REBOTE][SPRITE] $asset: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }

  /// Dibuja una imagen ya cargada; [source] en píxeles de la imagen.
  void draw(Canvas canvas, String asset, Rect target, {Rect? source}) {
    final image = _images[asset];
    if (image == null) return;
    canvas.drawImageRect(
      image,
      source ??
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      target,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  /// El césped, repetido para que no se vea estirado.
  void paintGround(Canvas canvas, ReboteScenario scenario, Rect bounds) {
    canvas.drawRect(bounds, Paint()..color = const Color(0xFF6B7F2A));
    final image = _images[scenario.ground];
    if (image == null) return;
    final size = Size(360, 360 * image.height / image.width);
    for (var x = bounds.left; x < bounds.right; x += size.width) {
      for (var y = bounds.top; y < bounds.bottom; y += size.height) {
        draw(canvas, scenario.ground, Offset(x, y) & size);
      }
    }
  }

  void paintPath(Canvas canvas, ReboteScenario scenario, int stage) {
    const side = ReboteScenario.cell;
    for (final MapEntry(key: (col, row), value: mask)
        in scenario.tiles(stage).entries) {
      final (x, y) = ReboteScenario.centerOf(col, row);
      // Un pelo más grande para que no se vean las uniones.
      draw(
        canvas,
        tile(mask),
        Rect.fromCenter(
          center: Offset(x, y),
          width: side + .6,
          height: side + .6,
        ),
      );
    }
  }

  /// El terreno de esa etapa.
  static Rect boundsOf(int stage) {
    final (left, top) = ReboteScenario.originOf(stage);
    final (width, height) = ReboteScenario.sizeOf(stage);
    return Rect.fromLTWH(left, top, width, height);
  }

  static Rect zoneRect(ReboteZone zone) => Rect.fromCenter(
    center: Offset(zone.x, zone.y),
    width: zone.shape.width,
    height: zone.shape.height,
  );

  void paintZone(Canvas canvas, ReboteZone zone) {
    final shape = zone.shape;
    final image = _images[shape.asset];
    if (image == null) return;
    final rect = zoneRect(zone);
    if (shape.id != 'marco_madera_delgado') {
      // La madera empieza a 4 píxeles de cada orilla.
      draw(
        canvas,
        shape.asset,
        rect,
        source: Rect.fromLTRB(4, 4, image.width - 4, image.height - 4),
      );
      return;
    }
    // El delgado se parte en nueve: en la imagen la madera va de 7,39 a
    // 488,475 y mide 25.
    const scale = ReboteScenario.border / 25;
    canvas.save();
    canvas.scale(scale);
    canvas.drawImageNine(
      image,
      const Rect.fromLTRB(47, 79, 448, 435),
      // Se agranda lo que la imagen deja vacío alrededor.
      Rect.fromLTRB(
        rect.left / scale - 7,
        rect.top / scale - 39,
        rect.right / scale + 24,
        rect.bottom / scale + 37,
      ),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  /// Un adorno, con su alto y sin deformarse.
  Rect objectRect(String asset, double x, double y, double height) {
    final image = _images[asset];
    final width = image == null ? height : height * image.width / image.height;
    return Rect.fromCenter(center: Offset(x, y), width: width, height: height);
  }

  static const houseHeight = 98.0;

  /// Dónde va mi casa: sobre la última casilla del camino de esa etapa.
  static Offset? houseAt(ReboteScenario scenario, int stage) {
    final path = scenario.pathAt(stage);
    if (path.isEmpty) return null;
    final end = path.last;
    final (x, y) = ReboteScenario.centerOf(end.col, end.row);
    return Offset(x, y);
  }

  /// Adornos y casa, de atrás hacia adelante.
  void paintObjects(Canvas canvas, ReboteScenario scenario, int stage) {
    final home = houseAt(scenario, stage);
    final things = [
      for (final object in scenario.objects)
        if (object.stage <= stage)
          (object.image, object.x, object.y, object.height),
      if (home != null) (scenario.house, home.dx, home.dy, houseHeight),
    ]..sort((a, b) => (a.$3 + a.$4 / 2).compareTo(b.$3 + b.$4 / 2));
    for (final (asset, x, y, height) in things) {
      draw(canvas, asset, objectRect(asset, x, y, height));
    }
  }

  void paintMap(
    Canvas canvas,
    ReboteScenario scenario,
    int stage,
    Rect bounds,
  ) {
    paintGround(canvas, scenario, bounds);
    paintPath(canvas, scenario, stage);
    for (final zone in scenario.zonesAt(stage)) {
      paintZone(canvas, zone);
    }
    paintObjects(canvas, scenario, stage);
  }
}
