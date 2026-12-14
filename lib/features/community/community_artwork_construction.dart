import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../shared/rendering/construction_picture.dart';

/// Resolves and caches the artwork source used by community rooms.
///
/// Community artwork is bundled with the app and addressed by its local asset
/// path. Image bytes are not loaded from Supabase Storage.
abstract final class CommunityArtworkSource {
  static _ArtworkSource? _resolve(String rawPath) {
    final path = rawPath.trim();
    if (!path.startsWith('assets/')) return null;

    return _ArtworkSource(
      key: 'asset:$path',
      provider: AssetImage(path),
      description: path,
    );
  }
}

class CommunityArtworkConstruction extends StatefulWidget {
  const CommunityArtworkConstruction({
    super.key,
    required this.imagePath,
    required this.width,
    required this.height,
    required this.progress,
  });

  final String imagePath;
  final int width;
  final int height;
  final double progress;

  @override
  State<CommunityArtworkConstruction> createState() =>
      _CommunityArtworkConstructionState();
}

class _CommunityArtworkConstructionState
    extends State<CommunityArtworkConstruction> {
  static final _cache = <String, _ArtworkLoad>{};

  _ArtworkLoad? _displayed;
  _ArtworkLoad? _pending;

  @override
  void initState() {
    super.initState();
    _selectSource();
  }

  @override
  void didUpdateWidget(covariant CommunityArtworkConstruction oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPath = oldWidget.imagePath.trim();
    final newPath = widget.imagePath.trim();
    if (oldPath != newPath ||
        (widget.imagePath.trim().isNotEmpty &&
            _displayed?.image == null &&
            _pending == null)) {
      _selectSource();
    }
  }

  void _selectSource() {
    final source = CommunityArtworkSource._resolve(widget.imagePath);
    if (source == null) {
      debugPrint(
        '[COMMUNITY_ARTWORK][ERROR] Could not resolve image_path: '
        '"${widget.imagePath}". Expected a local assets/ path.',
      );
      if (_displayed?.image == null && mounted) {
        setState(() => _displayed = null);
      }
      return;
    }

    final next = _cachedLoad(source);
    if (_displayed?.source.key == source.key ||
        _pending?.source.key == source.key) {
      _observe(next);
      return;
    }

    if (_displayed?.image != null) {
      _pending = next;
    } else {
      _displayed = next;
    }
    _observe(next);
  }

  static _ArtworkLoad _cachedLoad(_ArtworkSource source) {
    final current = _cache[source.key];
    if (current != null &&
        (current.image != null ||
            current.failure == null ||
            DateTime.now().difference(current.attemptedAt) <
                const Duration(seconds: 5))) {
      return current;
    }

    final load = _ArtworkLoad(source);
    _cache[source.key] = load;
    return load;
  }

  void _observe(_ArtworkLoad load) {
    unawaited(
      load.ensure().then((_) {
        if (!mounted) return;
        if (load.image != null) {
          setState(() {
            _displayed = load;
            if (identical(_pending, load)) _pending = null;
          });
        } else if (identical(_pending, load)) {
          // Keep the last successful image during a temporary refresh error.
          setState(() => _pending = null);
        } else {
          setState(() {});
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final load = _displayed;
    final image = load?.image;
    final metrics = load?.metrics;

    // The wood plaque remains visible while loading or after an error.
    if (image == null || metrics == null) return const SizedBox.expand();

    final fraction = widget.progress.isFinite
        ? widget.progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final aspectRatio = image.width > 0 && image.height > 0
        ? image.width / image.height
        : widget.width > 0 && widget.height > 0
        ? widget.width / widget.height
        : 1.0;

    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColorFiltered(
                colorFilter: constructionShadow,
                child: _ArtworkBitmap(image),
              ),
              if (fraction > 0)
                ClipPath(
                  clipper: _CommunityArtworkClipper(metrics, fraction),
                  clipBehavior: Clip.hardEdge,
                  child: _ArtworkBitmap(image),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtworkSource {
  const _ArtworkSource({
    required this.key,
    required this.provider,
    required this.description,
  });

  final String key;
  final ImageProvider<Object> provider;
  final String description;
}

class _ArtworkLoad {
  _ArtworkLoad(this.source) : attemptedAt = DateTime.now();

  final _ArtworkSource source;
  final DateTime attemptedAt;
  ui.Image? image;
  _ArtworkMetrics? metrics;
  Object? failure;
  Future<void>? _future;

  Future<void> ensure() => _future ??= _load();

  Future<void> _load() {
    final completer = Completer<void>();
    late ImageStream stream;
    late ImageStreamListener listener;
    var finished = false;

    void finish() {
      if (finished) return;
      finished = true;
      stream.removeListener(listener);
      if (!completer.isCompleted) completer.complete();
    }

    try {
      debugPrint('[COMMUNITY_ARTWORK] Loading ${source.description}');
      stream = source.provider.resolve(const ImageConfiguration());
      listener = ImageStreamListener(
        (info, _) {
          if (finished) return;
          image = info.image;
          finished = true;
          stream.removeListener(listener);
          unawaited(_prepareMetrics(info.image, completer));
        },
        onError: (error, stackTrace) {
          if (finished) return;
          failure = error;
          debugPrint(
            '[COMMUNITY_ARTWORK][ERROR] Failed to load '
            '${source.description}: $error',
          );
          debugPrintStack(stackTrace: stackTrace);
          finish();
        },
      );
      stream.addListener(listener);
    } catch (error, stackTrace) {
      failure = error;
      debugPrint(
        '[COMMUNITY_ARTWORK][ERROR] Failed to resolve '
        '${source.description}: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      completer.complete();
    }
    return completer.future;
  }

  Future<void> _prepareMetrics(
    ui.Image resolved,
    Completer<void> completer,
  ) async {
    try {
      metrics = await _ArtworkMetrics.fromImage(resolved);
    } catch (error, stackTrace) {
      failure = error;
      debugPrint(
        '[COMMUNITY_ARTWORK][ERROR] Failed to inspect alpha channel '
        'for ${source.description}: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      metrics = _ArtworkMetrics.allVisible(resolved.width, resolved.height);
    } finally {
      if (!completer.isCompleted) completer.complete();
    }
  }
}

class _ArtworkMetrics {
  _ArtworkMetrics({
    required this.width,
    required this.height,
    required this.rowColumns,
    required this.suffixCounts,
  }) : visiblePixels = suffixCounts.first;

  final int width;
  final int height;
  final List<List<int>> rowColumns;
  final List<int> suffixCounts;
  final int visiblePixels;

  static Future<_ArtworkMetrics> fromImage(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      throw StateError('rawRgba data unavailable');
    }

    final bytes = Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return compute(
      _scanArtworkAlpha,
      _ArtworkAlphaInput(bytes, image.width, image.height),
    );
  }

  static _ArtworkMetrics allVisible(int width, int height) => _fromRows(
    width,
    height,
    List<List<int>>.generate(
      height,
      (_) => List<int>.generate(width, (x) => x, growable: false),
      growable: false,
    ),
  );

  static _ArtworkMetrics _fromRows(
    int width,
    int height,
    List<List<int>> rows,
  ) {
    final suffix = List<int>.filled(height + 1, 0);
    for (var y = height - 1; y >= 0; y--) {
      suffix[y] = suffix[y + 1] + rows[y].length;
    }
    return _ArtworkMetrics(
      width: width,
      height: height,
      rowColumns: rows,
      suffixCounts: suffix,
    );
  }

  Path clipPath(Size size, double fraction) {
    if (fraction <= 0 || visiblePixels == 0) return Path();
    if (fraction >= 1) return Path()..addRect(Offset.zero & size);

    final target = (visiblePixels * fraction)
        .ceil()
        .clamp(1, visiblePixels)
        .toInt();
    var low = 0;
    var high = height - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (suffixCounts[middle] >= target) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }

    final row = low;
    final below = suffixCounts[row + 1];
    final neededInRow = target - below;
    final columns = rowColumns[row];
    final revealColumn = columns[neededInRow - 1] + 1;
    final dy = size.height / height;
    final path = Path();

    path.addRect(
      Rect.fromLTWH(
        0,
        (row + 1) * dy,
        size.width,
        size.height - (row + 1) * dy,
      ),
    );
    path.addRect(
      Rect.fromLTWH(0, row * dy, size.width * revealColumn / width, dy),
    );
    return path;
  }
}

class _ArtworkAlphaInput {
  const _ArtworkAlphaInput(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

_ArtworkMetrics _scanArtworkAlpha(_ArtworkAlphaInput input) {
  final rows = List<List<int>>.generate(
    input.height,
    (_) => <int>[],
    growable: false,
  );

  for (var y = 0; y < input.height; y++) {
    final row = rows[y];
    for (var x = 0; x < input.width; x++) {
      final alphaIndex = (y * input.width + x) * 4 + 3;
      if (alphaIndex < input.bytes.length && input.bytes[alphaIndex] != 0) {
        row.add(x);
      }
    }
  }
  return _ArtworkMetrics._fromRows(input.width, input.height, rows);
}

class _CommunityArtworkClipper extends CustomClipper<Path> {
  const _CommunityArtworkClipper(this.metrics, this.progress);

  final _ArtworkMetrics metrics;
  final double progress;

  @override
  Path getClip(Size size) => metrics.clipPath(size, progress);

  @override
  bool shouldReclip(_CommunityArtworkClipper oldClipper) =>
      metrics != oldClipper.metrics || progress != oldClipper.progress;
}

class _ArtworkBitmap extends StatelessWidget {
  const _ArtworkBitmap(this.image);

  final ui.Image image;

  @override
  Widget build(BuildContext context) => RawImage(
    image: image,
    fit: BoxFit.fill,
    filterQuality: FilterQuality.none,
  );
}
