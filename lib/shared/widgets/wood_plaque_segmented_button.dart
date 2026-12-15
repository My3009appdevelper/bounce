import 'package:flutter/material.dart';

import 'buttons/wood_plaque_button.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

class WoodPlaqueSegmentedOption<T> {
  const WoodPlaqueSegmentedOption({
    required this.value,
    required this.label,
    required this.child,
  });

  final T value;
  final String label;
  final Widget child;
}

/// Horizontal selection control made from two to four square wood plaques.
class WoodPlaqueSegmentedButton<T> extends StatelessWidget {
  const WoodPlaqueSegmentedButton({
    required this.options,
    required this.value,
    required this.onChanged,
    this.size = WoodPlaqueSize.medium,
    this.spacing = 4,
    super.key,
  }) : assert(options.length >= 2 && options.length <= 4);

  final List<WoodPlaqueSegmentedOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final WoodPlaqueSize size;
  final double spacing;

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < options.length; index++) ...[
          if (index > 0) SizedBox(width: spacing),
          _SegmentButton<T>(
            option: options[index],
            selected: options[index].value == value,
            size: size,
            onPressed: () => onChanged(options[index].value),
          ),
        ],
      ],
    ),
  );
}

class _SegmentButton<T> extends StatelessWidget {
  const _SegmentButton({
    required this.option,
    required this.selected,
    required this.size,
    required this.onPressed,
  });

  final WoodPlaqueSegmentedOption<T> option;
  final bool selected;
  final WoodPlaqueSize size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final side = size.squareSide;
    return Tooltip(
      message: option.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: option.label,
        onTap: onPressed,
        excludeSemantics: true,
        child: SizedBox(
          width: side,
          height: side,
          child: Stack(
            children: [
              Positioned.fill(
                child: WoodPlaqueButton(
                  size: size,
                  variant: WoodPlaqueConfig.editorSegment,
                  onPressed: onPressed,
                  tooltip: null,
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: selected
                          ? const Color(0xFFFFD16A)
                          : const Color(0xFFFFE4B5),
                    ),
                    child: option.child,
                  ),
                ),
              ),
              if (selected)
                Positioned(
                  right: 2,
                  bottom: 1,
                  child: IgnorePointer(
                    child: Icon(
                      Icons.check_circle,
                      size: side * .3,
                      color: const Color(0xFF79E2B8),
                      shadows: const [
                        Shadow(color: Color(0xFF40220F), blurRadius: 2),
                      ],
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
