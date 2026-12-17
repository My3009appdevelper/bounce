import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../catalog/pet_catalog.dart';
import 'pet_roaming_actor.dart';

/// Un mueble en medio de las mascotas: no lo pisan y lo pasan por delante o
/// por detrás según dónde estén sus pies.
class PetSceneProp {
  const PetSceneProp({
    required this.rect,
    required this.sortY,
    required this.child,
    this.hitbox,
    this.onTap,
  });

  final Rect rect;
  final Rect? hitbox;
  final double sortY;
  final Widget child;
  final VoidCallback? onTap;
}

/// Draws and animates a bounded roster of pets using Home's roaming behavior.
///
/// A single ticker and one decoded sprite per clip are shared by the whole
/// roster, so a large crowd does not create one ticker/image set per pet.
class PetRoamingScene extends StatefulWidget {
  const PetRoamingScene({
    super.key,
    required this.pets,
    required this.active,
    this.pageAnimation,
    this.prop,
  });

  /// Arma el mueble para el tamaño de la escena.
  final PetSceneProp Function(Size area)? prop;

  final List<PetDefinition> pets;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  State<PetRoamingScene> createState() => _PetRoamingSceneState();
}

class _PetRoamingSceneState extends State<PetRoamingScene>
    with SingleTickerProviderStateMixin {
  final _images = <String, ui.Image>{};
  final _requestedPaths = <String>{};
  final _paintRevision = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late List<PetRoamingActor> _actors;
  Duration? _lastTick;
  Size _size = Size.zero;
  bool _ready = false;
  PetSceneProp? _prop;
  bool _reducedMotion = false;
  bool _tickerModeEnabled = true;
  Object? _assetError;

  @override
  void initState() {
    super.initState();
    _actors = _createActors(widget.pets);
    _ticker = createTicker(_tick);
    widget.pageAnimation?.addListener(_syncTicker);
    _loadAssets();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _tickerModeEnabled = TickerMode.valuesOf(context).enabled;
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant PetRoamingScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageAnimation != widget.pageAnimation) {
      oldWidget.pageAnimation?.removeListener(_syncTicker);
      widget.pageAnimation?.addListener(_syncTicker);
    }
    if (!_sameRoster(oldWidget.pets, widget.pets)) {
      _actors = _reconcileActors(_actors, widget.pets);
      if (!_size.isEmpty) _initializeUnplacedActors(_size);
      _loadAssets();
      _paintRevision.value++;
    }
    _syncTicker();
  }

  List<PetRoamingActor> _createActors(List<PetDefinition> pets) => [
    for (final (index, pet) in pets.take(maxVisiblePetActors).indexed)
      PetRoamingActor(
        pet,
        random: math.Random(petRoamingActorSeed(pet.id, index)),
      ),
  ];

  List<PetRoamingActor> _reconcileActors(
    List<PetRoamingActor> previous,
    List<PetDefinition> pets,
  ) {
    final available = <String, List<PetRoamingActor>>{};
    for (final actor in previous) {
      (available[actor.pet.id] ??= []).add(actor);
    }

    return [
      for (final (index, pet) in pets.take(maxVisiblePetActors).indexed)
        if ((available[pet.id]?.isNotEmpty ?? false))
          available[pet.id]!.removeAt(0)
        else
          PetRoamingActor(
            pet,
            random: math.Random(petRoamingActorSeed(pet.id, index)),
          ),
    ];
  }

  bool _sameRoster(List<PetDefinition> first, List<PetDefinition> second) {
    final firstVisible = first.take(maxVisiblePetActors).toList();
    final secondVisible = second.take(maxVisiblePetActors).toList();
    if (firstVisible.length != secondVisible.length) return false;
    for (var index = 0; index < firstVisible.length; index++) {
      if (firstVisible[index].id != secondVisible[index].id) return false;
    }
    return true;
  }

  Future<void> _loadAssets() async {
    final assets = <String, (PetDefinition, PetAction)>{};
    for (final actor in _actors) {
      for (final action in actor.pet.clips.keys) {
        assets.putIfAbsent(
          actor.pet.assetFor(action),
          () => (actor.pet, action),
        );
      }
    }

    for (final entry in assets.entries) {
      final path = entry.key;
      if (!_requestedPaths.add(path)) continue;
      try {
        final data = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        final ui.Image image;
        try {
          image = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
        if (!mounted) {
          image.dispose();
          return;
        }
        final (pet, action) = entry.value;
        final clip = pet.clips[action]!;
        if (image.width != pet.frameSize * clip.frames ||
            image.height != pet.frameSize) {
          image.dispose();
          throw StateError('Invalid sprite sheet: ${clip.file}');
        }
        _images[path] = image;
        _paintRevision.value++;
      } catch (error) {
        if (!mounted) return;
        _assetError ??= error;
      }
    }
    if (!mounted) return;
    _ready = true;
    _syncTicker();
    _paintRevision.value++;
  }

  void _syncTicker() {
    if (!mounted) return;
    final run =
        _ready &&
        _actors.isNotEmpty &&
        widget.active &&
        _tickerModeEnabled &&
        !_reducedMotion &&
        (widget.pageAnimation?.value ?? 1) > 0;
    if (run && !_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
      _lastTick = null;
    }
  }

  void _setSize(Size size) {
    if (size == _size) return;
    if (_size.isEmpty) {
      for (final actor in _actors) {
        actor.initialize(size);
      }
    } else {
      for (final actor in _actors) {
        actor.resize(_size, size);
      }
    }
    _size = size;
    _paintRevision.value++;
  }

  void _initializeUnplacedActors(Size size) {
    for (final actor in _actors) {
      if (!actor.initialized) actor.initialize(size);
    }
  }

  void _tick(Duration now) {
    final previous = _lastTick;
    _lastTick = now;
    if (previous == null) return;
    final dt = math.min(.05, (now - previous).inMicroseconds / 1000000);
    final hitbox = _prop?.hitbox;
    final obstacles = [?hitbox];
    for (final actor in _actors) {
      // Si quedó encima (el mueble se movió), primero se sale.
      actor.update(
        dt,
        _size,
        obstacles: actor.standsOn(_size, obstacles) ? const [] : obstacles,
      );
    }
    _paintRevision.value++;
  }

  void _tap(Offset position) {
    PetRoamingActor? closest;
    var closestDistance = double.infinity;
    for (final actor in _actors) {
      final size = actor.renderSize(_size);
      final bounds = Rect.fromLTWH(actor.x, actor.y, size, size);
      if (!bounds.contains(position)) continue;
      final distance = (bounds.center - position).distance;
      if (distance < closestDistance) {
        closest = actor;
        closestDistance = distance;
      }
    }
    final prop = _prop;
    if (prop != null &&
        prop.rect.contains(position) &&
        (closest == null || closest.feetY(_size) <= prop.sortY)) {
      prop.onTap?.call();
      return;
    }
    closest?.tap();
    if (closest != null) _paintRevision.value++;
  }

  @override
  void dispose() {
    widget.pageAnimation?.removeListener(_syncTicker);
    _ticker.dispose();
    _paintRevision.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = bounds.biggest;
      if (!size.width.isFinite || !size.height.isFinite || size.isEmpty) {
        return const SizedBox.shrink();
      }
      _setSize(size);
      final prop = _prop = widget.prop?.call(size);
      if (prop?.hitbox case final hitbox?) {
        // Ninguna aparece dentro de la base del mueble.
        for (final actor in _actors) {
          if (actor.moveOff(size, [hitbox])) _paintRevision.value++;
        }
      }
      _PetRoamingPainter painter([bool? behind]) => _PetRoamingPainter(
        actors: _actors,
        images: _images,
        repaint: _paintRevision,
        size: size,
        splitY: prop?.sortY,
        behind: behind,
      );
      final taps = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) => _tap(details.localPosition),
        child: const SizedBox.expand(),
      );
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          if (prop == null)
            RepaintBoundary(
              child: CustomPaint(painter: painter(), child: taps),
            )
          else ...[
            RepaintBoundary(child: CustomPaint(painter: painter(true))),
            Positioned.fromRect(rect: prop.rect, child: prop.child),
            RepaintBoundary(child: CustomPaint(painter: painter(false))),
            taps,
          ],
          if (_assetError != null)
            Positioned(
              bottom: 8,
              left: 8,
              child: Tooltip(
                message: '$_assetError',
                child: const Icon(Icons.error_outline),
              ),
            ),
        ],
      );
    },
  );
}

class _PetRoamingPainter extends CustomPainter {
  const _PetRoamingPainter({
    required this.actors,
    required this.images,
    required this.size,
    required Listenable repaint,
    this.splitY,
    this.behind,
  }) : super(repaint: repaint);

  /// Con [behind] solo se pintan las que quedan detrás (o delante) de [splitY].
  final double? splitY;
  final bool? behind;

  final List<PetRoamingActor> actors;
  final Map<String, ui.Image> images;
  final Size size;

  @override
  void paint(Canvas canvas, Size _) {
    for (final actor in actors) {
      if (behind != null && (actor.feetY(size) <= splitY!) != behind) continue;
      final clip = actor.pet.clips[actor.action]!;
      final image = images[actor.pet.assetFor(actor.action)];
      if (image == null) continue;
      final rawFrame = (actor.elapsed / clip.seconds).floor();
      final once =
          actor.action == PetAction.sit ||
          actor.action == PetAction.lieDown ||
          actor.action == PetAction.surprise;
      final frame = once
          ? math.min(rawFrame, clip.frames - 1)
          : rawFrame % clip.frames;
      final actorSize = actor.renderSize(size);

      canvas.save();
      if (!actor.right) {
        canvas.translate(actor.x + actorSize, actor.y);
        canvas.scale(-1, 1);
      } else {
        canvas.translate(actor.x, actor.y);
      }
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(
          (frame * actor.pet.frameSize).toDouble(),
          0,
          actor.pet.frameSize.toDouble(),
          actor.pet.frameSize.toDouble(),
        ),
        Rect.fromLTWH(0, 0, actorSize, actorSize),
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PetRoamingPainter oldDelegate) =>
      oldDelegate.actors != actors ||
      oldDelegate.images != images ||
      oldDelegate.size != size ||
      oldDelegate.splitY != splitY ||
      oldDelegate.behind != behind;
}
