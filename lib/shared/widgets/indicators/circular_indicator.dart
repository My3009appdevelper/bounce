import 'package:flutter/material.dart';

class CircularIndicator extends StatelessWidget {
  const CircularIndicator({
    super.key,
    required this.size,
    required this.child,
    this.tooltip,
    this.semanticsLabel,
  });

  final double size;
  final Widget child;
  final String? tooltip;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    Widget indicator = SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Image.asset(
            'assets/images/bolas/aro-bola-especial.webp',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
            excludeFromSemantics: true,
          ),
          Center(child: child),
        ],
      ),
    );

    if (semanticsLabel != null) {
      indicator = Semantics(label: semanticsLabel, child: indicator);
    }
    if (tooltip case final value?) {
      indicator = Tooltip(message: value, child: indicator);
    }
    return indicator;
  }
}
