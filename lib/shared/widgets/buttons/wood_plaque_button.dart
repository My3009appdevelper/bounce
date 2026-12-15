import 'package:flutter/material.dart';

import '../wood_plaque_config.dart';
import '../wood_plaque.dart';

class WoodPlaqueButton extends StatelessWidget {
  const WoodPlaqueButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.size = WoodPlaqueSize.medium,
    this.variant = WoodPlaqueConfig.dialogButton,
    this.dimensions,
    this.contentInsets,
    this.fitChild = true,
    this.tooltip,
    this.disabledOpacity = .5,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final WoodPlaqueSize size;
  final WoodPlaqueVariant? variant;
  final Size? dimensions;
  final EdgeInsets? contentInsets;
  final bool fitChild;
  final String? tooltip;
  final double disabledOpacity;

  @override
  Widget build(BuildContext context) {
    Widget button = Semantics(
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed == null ? disabledOpacity : 1,
        child: InkWell(
          onTap: onPressed,
          child: WoodPlaque(
            size: size,
            variant: variant,
            dimensions: dimensions,
            contentInsets: contentInsets,
            fitChild: fitChild,
            child: child,
          ),
        ),
      ),
    );

    if (tooltip case final value?) {
      button = Tooltip(message: value, child: button);
    }
    return button;
  }
}
