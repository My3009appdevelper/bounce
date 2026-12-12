import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'pet_catalog.dart';
import 'pet_progress_dialog.dart';
import 'home_simulation.dart';

class HomePets extends StatelessWidget {
  const HomePets({
    required this.simulation,
    required this.active,
    this.pageAnimation,
    super.key,
  });
  final HomeSimulation simulation;
  final bool active;
  final Animation<double>? pageAnimation;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: simulation.unlockedPets,
    builder: (context, _, child) => LayoutBuilder(
      builder: (context, bounds) {
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (final (index, pet) in homePets.indexed)
              if (simulation.isUnlocked(pet))
                _PetActor(
                  key: ValueKey(pet.id),
                  pet: pet,
                  simulation: simulation,
                  index: index,
                  width: bounds.maxWidth,
                  height: bounds.maxHeight,
                  active: active,
                  pageAnimation: pageAnimation,
                ),
          ],
        );
      },
    ),
  );
}

class _PetActor extends StatefulWidget {
  const _PetActor({
    required this.pet,
    required this.simulation,
    required this.index,
    required this.width,
    required this.height,
    required this.active,
    this.pageAnimation,
    super.key,
  });
  final PetDefinition pet;
  final HomeSimulation simulation;
  final int index;
  final double width, height;
  final bool active;
  final Animation<double>? pageAnimation;
  @override
  State<_PetActor> createState() => _PetActorState();
}

class _PetActorState extends State<_PetActor>
    with SingleTickerProviderStateMixin {
  final _random = math.Random();
  final _images = <PetAction, ui.Image>{};
  late final Ticker _ticker;
  Duration? _last;
  PetAction _action = PetAction.idle;
  double _elapsed = 0, _duration = 2;

  double _x = 0;
  double _y = 0;

  double _directionX = 1;
  double _directionY = 0;
  bool _right = true, _ready = false, _reduced = false;
  Object? _error;

  double get _size =>
      math.min(widget.pet.displaySize, math.min(widget.width, widget.height));
  double get _limitX => math.max(0.0, widget.width - _size);

  double get _limitY => math.max(0.0, widget.height - _size);
  @override
  void initState() {
    super.initState();
    _x = _limitX * (.2 + .15 * (widget.index % 5));
    _y = _limitY * .85;
    _ticker = createTicker(_tick);
    widget.pageAnimation?.addListener(_sync);
    _load();
  }

  Future<void> _load() async {
    try {
      for (final entry in widget.pet.clips.entries) {
        final bytes = await rootBundle.load(
          '${widget.pet.folder}/${entry.value.file}',
        );
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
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
        if (image.width != widget.pet.frameSize * entry.value.frames ||
            image.height != widget.pet.frameSize) {
          image.dispose();
          throw StateError('Invalid sprite sheet: ${entry.value.file}');
        }
        _images[entry.key] = image;
      }
      if (!mounted) return;
      setState(() => _ready = true);
      _sync();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(covariant _PetActor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageAnimation != widget.pageAnimation) {
      oldWidget.pageAnimation?.removeListener(_sync);
      widget.pageAnimation?.addListener(_sync);
    }
    _x = _x.clamp(0.0, _limitX).toDouble();
    _y = _y.clamp(0.0, _limitY).toDouble();
    _sync();
  }

  void _sync() {
    final run =
        _ready &&
        widget.active &&
        !_reduced &&
        (widget.pageAnimation?.value ?? 1) > 0;
    if (run && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
    if (!run && _ticker.isActive) {
      _ticker.stop();
      _last = null;
    }
  }

  void _start(PetAction action, double duration) {
    _action = action;
    _elapsed = 0;
    _duration = duration;
  }

  void _chooseDirection() {
    final angle = _random.nextDouble() * 2 * math.pi;

    _directionX = math.cos(angle);
    _directionY = math.sin(angle);

    if (_directionX.abs() > .05) {
      _right = _directionX > 0;
    }
  }

  void _next() {
    if (_action == PetAction.lieDown) {
      _start(PetAction.sleep, 5 + _random.nextDouble() * 8);
      return;
    }
    final roll = _random.nextInt(100);
    if (roll < 45) {
      _chooseDirection();

      _start(PetAction.walk, 2 + _random.nextDouble() * 3);
    } else if (roll < 65) {
      _start(PetAction.idle, 2);
    } else if (roll < 80) {
      _start(PetAction.sit, 2);
    } else if (roll < 92) {
      _start(PetAction.eat, 2);
    } else {
      _start(PetAction.lieDown, .6);
    }
  }

  void _tick(Duration now) {
    final previous = _last;
    _last = now;
    if (previous == null) return;
    final dt = math.min(.05, (now - previous).inMicroseconds / 1000000);
    setState(() {
      _elapsed += dt;
      if (_action == PetAction.walk) {
        final distance = widget.pet.speed * dt;

        _x += _directionX * distance;
        _y += _directionY * distance;

        // Límites horizontales.
        if (_x >= _limitX) {
          _x = _limitX;
          _directionX = -_directionX.abs();
        } else if (_x <= 0) {
          _x = 0;
          _directionX = _directionX.abs();
        }

        // Límites verticales.
        if (_y >= _limitY) {
          _y = _limitY;
          _directionY = -_directionY.abs();
        } else if (_y <= 0) {
          _y = 0;
          _directionY = _directionY.abs();
        }

        // Orientación visual de la mascota.
        if (_directionX.abs() > .05) {
          _right = _directionX > 0;
        }
      }
      if (_elapsed >= _duration) _next();
    });
  }

  @override
  void dispose() {
    widget.pageAnimation?.removeListener(_sync);
    _ticker.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Positioned(
        bottom: 8,
        left: 8,
        child: Tooltip(
          message: '$_error',
          child: const Icon(Icons.error_outline),
        ),
      );
    }
    if (!_ready || _size <= 0) return const SizedBox.shrink();
    final clip = widget.pet.clips[_action]!;
    final raw = (_elapsed / clip.seconds).floor();
    final once =
        _action == PetAction.sit ||
        _action == PetAction.lieDown ||
        _action == PetAction.surprise;
    final frame = once ? math.min(raw, clip.frames - 1) : raw % clip.frames;
    return Positioned(
      left: _x,
      top: _y,
      width: _size,
      height: _size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(
            () => _start(
              _action == PetAction.sleep ? PetAction.surprise : PetAction.happy,
              1.2,
            ),
          );
          showPetProgress(context, widget.simulation, widget.pet);
        },
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PetPainter(
              _images[_action]!,
              frame,
              widget.pet.frameSize,
              _right,
            ),
          ),
        ),
      ),
    );
  }
}

class _PetPainter extends CustomPainter {
  const _PetPainter(this.image, this.frame, this.frameSize, this.right);
  final ui.Image image;
  final int frame, frameSize;
  final bool right;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (!right) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(
        (frame * frameSize).toDouble(),
        0,
        frameSize.toDouble(),
        frameSize.toDouble(),
      ),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PetPainter oldDelegate) =>
      image != oldDelegate.image ||
      frame != oldDelegate.frame ||
      right != oldDelegate.right ||
      frameSize != oldDelegate.frameSize;
}
