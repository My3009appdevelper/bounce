import 'package:flutter/material.dart';

import '../game_icons.dart';
import '../../artwork/fruit_palette.dart';
import '../buttons/wood_plaque_button.dart';
import '../factory_chrome.dart';
import '../wood_plaque.dart';
import '../wood_plaque_config.dart';
import '../wood_plaque_text.dart';

class BounceDialog extends StatelessWidget {
  static const double defaultCornerRadius = 12;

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
    this.cornerRadius = defaultCornerRadius,
  });

  final Widget child;
  final double maxWidth;
  final double maxHeightFactor;
  final double? maxHeight;
  final EdgeInsets insetPadding;
  final EdgeInsets padding;
  final bool shaded;
  final double cornerRadius;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    insetPadding: insetPadding,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cornerRadius),
    ),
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

/// Square close control shared by dialogs so its size, placement and icon
/// alignment stay consistent across screens.
class BounceDialogCloseButton extends StatelessWidget {
  const BounceDialogCloseButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.buttonKey,
  });

  static const double buttonDimension = 40;
  static const double edgeInset = 8;
  static const double iconSize = 20;

  final String tooltip;
  final VoidCallback? onPressed;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Positioned(
    top: edgeInset,
    right: edgeInset,
    child: Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: buttonDimension,
        child: WoodPlaqueButton(
          key: buttonKey,
          onPressed: onPressed,
          size: WoodPlaqueSize.small,
          variant: WoodPlaqueConfig.dialogCloseButton,
          dimensions: const Size.square(buttonDimension),
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.closeSquare,
            child: const Center(
              child: GameIcon(GameIcon.close, size: iconSize),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Shared plaque, dimensions, typography, and color for framed dialog titles.
class BounceDialogTitle extends StatelessWidget {
  const BounceDialogTitle({
    super.key,
    required this.child,
    this.size = WoodPlaqueSize.large,
  });

  final Widget child;
  final WoodPlaqueSize size;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
    );

    return WoodPlaqueText(
      type: WoodPlaqueTextType.primaryTitle,
      size: size,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DefaultTextStyle.merge(
            style: style,
            textAlign: TextAlign.center,
            child: child,
          ),
        ),
      ),
    );
  }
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
    this.showCloseButton = true,
  });

  final Widget? title;
  final Widget content;
  final List<Widget> actions;
  final WoodPlaqueSize titleSize;
  final double maxWidth;
  final bool scrollable;
  final EdgeInsets? insetPadding;
  final bool showCloseButton;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final dialogBody = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          BounceDialogTitle(size: titleSize, child: title!),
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
    );

    return BounceDialog(
      maxWidth: maxWidth,
      insetPadding:
          insetPadding ??
          const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      padding: EdgeInsets.zero,
      child: showCloseButton
          ? Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: BounceDialogCloseButton.buttonDimension + 4,
                    ),
                    child: dialogBody,
                  ),
                ),
                BounceDialogCloseButton(
                  tooltip: spanish ? 'Cerrar' : 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: dialogBody,
            ),
    );
  }
}

class WoodPlaqueDialogButton extends StatelessWidget {
  const WoodPlaqueDialogButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.image,
    this.size = WoodPlaqueSize.medium,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Ícono del juego, en lugar de [icon].
  final String? image;
  final WoodPlaqueSize size;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800);
    return WoodPlaqueButton(
      onPressed: onPressed,
      size: size,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (image case final image?) ...[
            GameIcon(image, size: 22),
            const SizedBox(width: 4),
          ] else if (icon != null) ...[
            Icon(icon, color: FactoryPalette.plaqueText, size: 18),
            const SizedBox(width: 4),
          ],
          WoodPlaqueText.content(
            type: WoodPlaqueTextType.primaryTitle,
            text: label,
            style: style,
          ),
        ],
      ),
    );
  }
}
