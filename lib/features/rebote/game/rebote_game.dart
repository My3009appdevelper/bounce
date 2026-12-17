import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../domain/rebote_run.dart';
import 'rebote_art.dart';

const _ring = 'assets/images/bolas/aro-bola-especial.webp';
const _plaque = 'assets/images/ui/placas/placa-madera-640x256.webp';

/// Dibuja la corrida y hace correr el tiempo. Las reglas están en [ReboteRun].
class ReboteGame extends FlameGame {
  ReboteGame({required this.run, required this.onPhaseChanged});

  final ReboteRun run;
  final VoidCallback onPhaseChanged;

  /// Veces más rápido que lo normal.
  int speed = 1;

  /// Elige las cartas y empieza las oleadas sin mí.
  bool auto = false;

  /// El automático espera mientras haya un diálogo abierto.
  bool hold = false;

  /// Lo que espera antes de cada paso, para alcanzar a ver.
  static const autoDelay = 1.2;
  double _autoWait = 0;

  /// Bola elegida para cambiarla de zona.
  int? selected;

  /// Cambia varias veces por segundo durante la oleada, para el marcador.
  final progress = ValueNotifier<int>(0);

  final _art = ReboteArt();

  /// Césped, camino, marcos y adornos de la etapa, ya dibujados: con el mapa
  /// grande no conviene armarlos en cada cuadro.
  ui.Picture? _map;
  int _mapStage = 0;
  final _fruitPictures = <String, ui.Picture>{};
  double _clock = 0;
  double _sinceReport = 0;

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    // Sin esperar: la corrida avanza aunque un dibujo tarde en llegar.
    _art
      // Cada dibujo que llega obliga a armar el mapa otra vez.
      ..addListener(_forgetMap)
      ..askScenario(run.scenario)
      ..ask(_ring, width: 160)
      ..ask(_plaque, width: 128);
    for (final pet in homePets) {
      _art.ask(pet.assetFor(PetAction.walk));
    }
    for (final fruit in run.fruits) {
      final asset = fruit.art.asset;
      if (asset != null) _art.ask(asset, width: 128);
    }
  }

  @override
  void onRemove() {
    _art.dispose();
    for (final picture in _fruitPictures.values) {
      picture.dispose();
    }
    _fruitPictures.clear();
    _forgetMap();
    super.onRemove();
  }

  void _forgetMap() {
    _map?.dispose();
    _map = null;
  }

  ui.Picture _paintMap(int stage, Rect bounds) {
    final recorder = ui.PictureRecorder();
    _art.paintMap(Canvas(recorder), run.scenario, stage, bounds);
    _mapStage = stage;
    return recorder.endRecording();
  }

  @override
  void update(double dt) {
    super.update(dt);
    final step = math.min(dt, .04);
    _clock += step;
    if (run.phase != RebotePhase.wave) {
      _autoPlay(step);
      return;
    }
    for (var i = 0; i < speed && run.phase == RebotePhase.wave; i++) {
      run.update(step);
    }
    _sinceReport += step;
    if (run.phase != RebotePhase.wave) {
      // Que la siguiente oleada no avise al primer cuadro, a media pintada.
      _sinceReport = 0;
      progress.value++;
      onPhaseChanged();
    } else if (_sinceReport >= .1) {
      _sinceReport = 0;
      progress.value++;
    }
  }

  void _autoPlay(double dt) {
    if (!auto || hold || run.phase == RebotePhase.over) {
      _autoWait = 0;
      return;
    }
    if ((_autoWait += dt) < autoDelay) return;
    _autoWait = 0;
    if (run.phase == RebotePhase.choosing) {
      run.choose(run.autoCard);
    } else {
      selected = null;
      run.startWave();
    }
    progress.value++;
    onPhaseChanged();
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final stage = run.level + 1;
    final bounds = ReboteArt.boundsOf(stage);
    canvas.save();
    canvas.scale(size.x / bounds.width);
    canvas.translate(-bounds.left, -bounds.top);
    canvas.clipRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(12)),
    );
    if (_mapStage != stage) _forgetMap();
    canvas.drawPicture(_map ??= _paintMap(stage, bounds));
    _drawAuras(canvas);
    _drawTargets(canvas);
    _drawCounts(canvas);
    _drawCompanion(canvas);
    _drawEnemies(canvas);
    for (final ball in run.balls) {
      _drawBall(canvas, ball);
    }
    for (final hit in run.hits) {
      _text(
        canvas,
        '${hit.damage}',
        hit.x,
        hit.y - (ReboteHit.lasts - hit.left) * 30,
        12,
        Color(hit.color),
      );
    }
    canvas.restore();
  }

  void _circle(Canvas canvas, double x, double y, double radius, Color color) =>
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);

  /// Los marcos helados y venenosos se tiñen.
  void _drawAuras(Canvas canvas) {
    for (final (index, zone) in run.zones.indexed) {
      final auras = {
        for (final ball in run.ballsIn(index))
          if (run.stacksOf(ball.fruit.block, ReboteSlot.aura) > 0)
            ball.fruit.block.aura,
      };
      for (final aura in auras) {
        final paint = Paint()
          ..color = aura == ReboteCardKind.frost
              ? const Color(0x559FDCFF)
              : const Color(0x5577E04A);
        final rect = ReboteArt.zoneRect(zone).deflate(4);
        if (zone.shape.round) {
          canvas.drawOval(rect, paint);
        } else {
          canvas.drawRect(rect, paint);
        }
      }
    }
  }

  /// Brillan los marcos donde cabe la bola elegida.
  void _drawTargets(Canvas canvas) {
    ReboteBall? chosen;
    for (final ball in run.roster) {
      if (ball.id == selected) chosen = ball;
    }
    if (chosen == null) return;
    for (final (index, zone) in run.zones.indexed) {
      if (chosen.zone == index ||
          run.ballsIn(index).length >= run.capacityOf(index)) {
        continue;
      }
      final glow = Paint()
        ..color = FactoryPalette.purchaseGlow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      final rect = ReboteArt.zoneRect(zone).inflate(1);
      if (zone.shape.round) {
        canvas.drawOval(rect, glow);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(5)),
          glow,
        );
      }
    }
  }

  /// Sobre la esquina de cada marco, cuántas bolas tiene y cuántas le caben.
  void _drawCounts(Canvas canvas) {
    for (final (index, zone) in run.zones.indexed) {
      final frame = ReboteArt.zoneRect(zone);
      final sign = Rect.fromLTWH(frame.right - 30, frame.top - 15, 30, 14);
      final count = run.ballsIn(index).length, room = run.capacityOf(index);
      _art.draw(canvas, _plaque, sign);
      _text(
        canvas,
        '$count/$room',
        sign.center.dx,
        sign.center.dy,
        9,
        count >= room ? FactoryPalette.purchaseGlow : FactoryPalette.plaqueText,
      );
    }
  }

  void _drawPet(
    Canvas canvas,
    PetDefinition pet,
    double x,
    double y,
    double side, {
    required bool facingLeft,
    required double time,
    double opacity = 1,
  }) {
    final sheet = _art[pet.assetFor(PetAction.walk)];
    if (sheet == null) {
      _circle(canvas, x, y, side / 4, FactoryPalette.woodShadow);
      return;
    }
    final clip = pet.clips[PetAction.walk]!;
    final frame = clip.firstFrame + (time / clip.seconds).floor() % clip.frames;
    final source = pet.frameSize.toDouble();
    canvas.save();
    canvas.translate(x, y);
    if (facingLeft) canvas.scale(-1, 1);
    canvas.drawImageRect(
      sheet,
      Rect.fromLTWH(frame * source, 0, source, source),
      Rect.fromLTWH(-side / 2, -side * .62, side, side),
      Paint()
        ..filterQuality = FilterQuality.none
        ..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  void _drawCompanion(Canvas canvas) {
    final companion = run.companion;
    final home = ReboteArt.houseAt(run.scenario, run.level + 1);
    if (companion == null || home == null) return;
    _drawPet(
      canvas,
      companion.pet,
      home.dx - 48,
      home.dy + 42,
      40,
      facingLeft: false,
      time: _clock / 3,
    );
  }

  void _drawEnemies(Canvas canvas) {
    for (final enemy in run.enemies) {
      final side = enemy.boss ? 78.0 : 42.0;
      if (enemy.poison > 0) {
        _circle(
          canvas,
          enemy.x,
          enemy.y + 6,
          enemy.radius + 5,
          const Color(0x9977E04A),
        );
      }
      if (enemy.slow > 0 || enemy.frost > 0 || enemy.frozen > 0) {
        _circle(
          canvas,
          enemy.x,
          enemy.y + 6,
          enemy.radius + 3,
          const Color(0x999FDCFF),
        );
      }
      if (enemy.burn > 0) {
        _circle(
          canvas,
          enemy.x,
          enemy.y + 6,
          enemy.radius,
          const Color(0x99FF7A2F),
        );
      }
      _drawPet(
        canvas,
        enemy.pet,
        enemy.x,
        enemy.y,
        side,
        facingLeft: enemy.facingLeft,
        time: run.time + enemy.id,
        opacity: enemy.hurt > 0 ? .6 : 1,
      );
      // Barra de vida.
      final length = enemy.boss ? 52.0 : 26.0;
      final top = enemy.y - side / 2 - 6;
      canvas.drawRect(
        Rect.fromLTWH(enemy.x - length / 2 - 1, top - 1, length + 2, 6),
        Paint()..color = FactoryPalette.woodShadow,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          enemy.x - length / 2,
          top,
          length * math.max(0, enemy.health / enemy.maxHealth),
          4,
        ),
        Paint()
          ..color = enemy.boss
              ? const Color(0xFFFF5A4A)
              : const Color(0xFF7DDC5A),
      );
    }
  }

  /// La misma bola especial de Home: el aro con la fruta en medio.
  void _drawBall(Canvas canvas, ReboteBall ball) {
    // El radio de la imagen: su aro mide justo lo que pega la bola.
    final edge = run.radiusOf(ball), radius = edge / .83;
    final x = ball.x, y = ball.y;
    if (ball.id == selected) {
      _circle(canvas, x, y, edge + 5, FactoryPalette.purchaseGlow);
    }
    final block = ball.fruit.block;
    if (run.stacksOf(block, ReboteSlot.element) > 0) {
      final fire = block.element == ReboteCardKind.fire;
      _circle(
        canvas,
        x,
        y,
        edge + (fire ? 3 : 1.5),
        Color(fire ? 0xFFFF7A2F : 0xFF9FDCFF),
      );
    }
    _drawFruitBall(canvas, ball.fruit.art, x, y, radius);
    final twins = run.stacksOf(block, ReboteSlot.twin);
    for (var twin = 0; twin < twins; twin++) {
      // Repartidas alrededor de la bola.
      final angle = _clock * 9 + twin * math.pi * 2 / twins;
      _drawFruitBall(
        canvas,
        ball.fruit.art,
        x + math.cos(angle) * (edge + 7),
        y + math.sin(angle) * (edge + 7),
        radius * .55,
      );
    }
  }

  void _drawFruitBall(
    Canvas canvas,
    PixelArt art,
    double x,
    double y,
    double radius,
  ) {
    _art.draw(
      canvas,
      _ring,
      Rect.fromCircle(center: Offset(x, y), radius: radius),
    );
    final inside = Rect.fromCircle(center: Offset(x, y), radius: radius * .55);
    final asset = art.asset;
    if (asset != null) {
      _art.draw(canvas, asset, inside);
      return;
    }
    canvas.save();
    canvas.translate(inside.left, inside.top);
    canvas.scale(inside.width / math.max(art.width, art.rows.length));
    canvas.drawPicture(_fruitPictures[art.id] ??= _pixels(art));
    canvas.restore();
  }

  /// Las frutas dibujadas a píxeles, en una unidad por píxel.
  ui.Picture _pixels(PixelArt art) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..isAntiAlias = false;
    for (final entry in art.pixelsByColor.entries) {
      paint.color = Color(entry.key.argb);
      for (final pixel in entry.value) {
        canvas.drawRect(
          Rect.fromLTWH(pixel.x.toDouble(), pixel.y.toDouble(), 1, 1),
          paint,
        );
      }
    }
    return recorder.endRecording();
  }

  void _text(
    Canvas canvas,
    String text,
    double x,
    double y,
    double fontSize,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          shadows: const [
            Shadow(color: FactoryPalette.woodShadow, offset: Offset(1.2, 1.2)),
            Shadow(color: FactoryPalette.woodShadow, offset: Offset(-1, -1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(x - painter.width / 2, y - painter.height / 2),
    );
    painter.dispose();
  }
}
