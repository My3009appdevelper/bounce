import 'package:flutter/material.dart';

import '../../artwork/fruit_palette.dart';

class FactoryProgressBar extends StatelessWidget {
  const FactoryProgressBar({
    super.key,
    required this.value,
    this.height = 16,
    this.color,
    this.backgroundColor,
    this.showPercentage = true,
    this.decimals = 1,
  });

  final double value;
  final double height;
  final Color? color;
  final Color? backgroundColor;
  final bool showPercentage;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    final fraction = value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.0;

    final percentage = '${(fraction * 100).toStringAsFixed(decimals)}%';

    return Semantics(
      label: 'Progress',
      value: percentage,
      child: SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: backgroundColor ?? Colors.black38),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: fraction,
                  heightFactor: 1,
                  child: ColoredBox(
                    color: color ?? FactoryPalette.purchaseGlow,
                  ),
                ),
              ),

              if (showPercentage)
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      percentage,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        shadows: const [
                          Shadow(
                            color: Colors.black87,
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
