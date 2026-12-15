import 'package:flutter/material.dart';

import 'buttons/wood_plaque_button.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

/// A labeled switch with a rectangular wooden track and a square wooden thumb.
class WoodPlaqueSwitch extends StatelessWidget {
  const WoodPlaqueSwitch({
    required this.value,
    required this.onChanged,
    this.label,
    this.subtitle,
    this.spanish = true,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? label;
  final String? subtitle;
  final bool spanish;

  @override
  Widget build(BuildContext context) {
    final size = WoodPlaqueSize.medium;
    final width = size.rectangleWidth;
    final height = size.rectangleHeight;
    final thumbSide = size.squareSide;

    return Row(
      children: [
        if (label != null || subtitle != null)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (label != null)
                    Text(label!, style: Theme.of(context).textTheme.titleSmall),
                  if (subtitle != null) ...[
                    if (label != null) const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        Semantics(
          button: true,
          toggled: value,
          enabled: true,
          label: label,
          onTap: () => onChanged(!value),
          excludeSemantics: true,
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                WoodPlaque(
                  size: size,
                  variant: WoodPlaqueConfig.editorSwitchTrack,
                  contentInsets: EdgeInsets.zero,
                  fitChild: false,
                  child: const SizedBox.expand(),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  left: value ? width - thumbSide - 4 : 4,
                  top: (height - thumbSide) / 2,
                  child: WoodPlaqueButton(
                    size: size,
                    variant: WoodPlaqueConfig.editorSwitchThumb,
                    tooltip: value
                        ? (spanish ? 'Desactivar' : 'Turn off')
                        : (spanish ? 'Activar' : 'Turn on'),
                    onPressed: () => onChanged(!value),
                    child: Icon(
                      value ? Icons.check_rounded : Icons.close_rounded,
                      size: 22,
                      color: const Color(0xFFFFE4B5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
