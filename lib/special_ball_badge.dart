import 'dart:async';

import 'package:flutter/material.dart';

import 'fruit_palette.dart';
import 'pixel_art.dart';
import 'progress.dart';

class SpecialBallBadge extends StatefulWidget {
  const SpecialBallBadge({
    super.key,
    required this.count,
    this.size = 44,
    this.total = false,
  });

  final int? count;
  final bool total;
  final double size;

  @override
  State<SpecialBallBadge> createState() => _SpecialBallBadgeState();
}

class _SpecialBallBadgeState extends State<SpecialBallBadge> {
  late final List<String> _assets;
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();

    _assets = campaignArtwork
        .map((art) => art.asset)
        .whereType<String>()
        .toList(growable: false);

    if (_assets.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (!mounted) return;

        setState(() {
          _index = (_index + 1) % _assets.length;
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';

    return Tooltip(
      message: es
          ? '${widget.total ? 'Bolas especiales totales' : 'Mis bolas especiales'}: ${widget.count ?? '—'}'
          : '${widget.total ? 'Total special balls' : 'My special balls'}: ${widget.count ?? '—'}',
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // Marco circular de madera.
            Image.asset(
              'assets/images/aro-bola-especial.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),

            // Fruta decorativa que cambia periódicamente.
            if (_assets.isNotEmpty)
              Center(
                child: FractionallySizedBox(
                  widthFactor: .55,
                  heightFactor: .55,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Image.asset(
                      _assets[_index],
                      key: ValueKey(_assets[_index]),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              ),

            // Cantidad real de bolas especiales.
            Positioned(
              bottom: -2,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: FactoryPalette.woodShadow.withValues(alpha: .85),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    widget.count == null
                        ? '—'
                        : formatCompactQuantity(widget.count!),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: FactoryPalette.plaqueText,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
