import 'package:flutter/material.dart';

class FloorBuildPanel extends StatelessWidget {
  const FloorBuildPanel({
    required this.backgroundAsset,
    required this.fraction,
    required this.spanish,
    super.key,
  });

  final String backgroundAsset;
  final double fraction;
  final bool spanish;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: AspectRatio(
              aspectRatio: .8,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: ClipRect(
                  clipper: _BackgroundReveal(fraction),
                  child: Image.asset(backgroundAsset, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ),
      ),
      Text(
        '${spanish ? 'Fondo' : 'Background'} ${(fraction * 100).floor()} %',
        textAlign: TextAlign.center,
      ),
    ],
  );
}

class _BackgroundReveal extends CustomClipper<Rect> {
  const _BackgroundReveal(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * fraction);

  @override
  bool shouldReclip(_BackgroundReveal oldClipper) =>
      fraction != oldClipper.fraction;
}
