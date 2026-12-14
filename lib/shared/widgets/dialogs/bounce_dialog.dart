import 'package:flutter/material.dart';

import '../../artwork/fruit_palette.dart';
import '../buttons/wood_plaque_button.dart';
import '../factory_chrome.dart';
import '../wood_plaque.dart';

class BounceDialog extends StatelessWidget {
  const BounceDialog({
    super.key,
    required this.child,
    this.maxWidth = 520,
    this.maxHeightFactor = .84,
    this.maxHeight,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 24,
    ),
    this.padding = const EdgeInsets.all(12),
    this.shaded = true,
  });

  final Widget child;
  final double maxWidth;
  final double maxHeightFactor;
  final double? maxHeight;
  final EdgeInsets insetPadding;
  final EdgeInsets padding;
  final bool shaded;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    insetPadding: insetPadding,
    clipBehavior: Clip.antiAlias,
    child: Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(
          context,
        ).colorScheme.copyWith(onSurface: FactoryPalette.plaqueText),
        textTheme: Theme.of(context).textTheme.apply(
          bodyColor: FactoryPalette.plaqueText,
          displayColor: FactoryPalette.plaqueText,
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight:
              maxHeight ?? MediaQuery.sizeOf(context).height * maxHeightFactor,
        ),
        child: FactoryGrass(
          shaded: shaded,
          child: Padding(padding: padding, child: child),
        ),
      ),
    ),
  );
}

class BounceAlertDialog extends StatelessWidget {
  const BounceAlertDialog({
    super.key,
    this.title,
    required this.content,
    this.actions = const [],
    this.titleSize = WoodPlaqueSize.large,
    this.maxWidth = 520,
    this.scrollable = false,
    this.insetPadding,
  });

  final Widget? title;
  final Widget content;
  final List<Widget> actions;
  final WoodPlaqueSize titleSize;
  final double maxWidth;
  final bool scrollable;
  final EdgeInsets? insetPadding;

  @override
  Widget build(BuildContext context) => BounceDialog(
    maxWidth: maxWidth,
    insetPadding:
        insetPadding ??
        const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          title is WoodPlaqueTitle
              ? title!
              : WoodPlaqueTitle(size: titleSize, child: title!),
          const SizedBox(height: 8),
        ],
        Flexible(
          fit: FlexFit.loose,
          child: scrollable ? SingleChildScrollView(child: content) : content,
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: actions,
          ),
        ],
      ],
    ),
  );
}

class WoodPlaqueDialogButton extends StatelessWidget {
  const WoodPlaqueDialogButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.size = WoodPlaqueSize.medium,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final WoodPlaqueSize size;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
    );
    return WoodPlaqueButton(
      onPressed: onPressed,
      size: size,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: FactoryPalette.plaqueText, size: 18),
            const SizedBox(width: 4),
          ],
          Text(label, style: style),
        ],
      ),
    );
  }
}
