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
    this.onLongPress,
  });

  final Widget child;
  final VoidCallback? onPressed;

  /// Acción al mantener pulsado. Con ella, el nombre emergente ya no usa ese
  /// gesto.
  final VoidCallback? onLongPress;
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
          onLongPress: onLongPress,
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
      button = Tooltip(
        message: value,
        triggerMode: onLongPress == null ? null : TooltipTriggerMode.manual,
        child: button,
      );
    }
    return button;
  }
}
