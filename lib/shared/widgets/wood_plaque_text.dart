import 'package:flutter/material.dart';

import '../artwork/fruit_palette.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

/// Text styles and plaque treatments shared by the game's wooden UI.
enum WoodPlaqueTextType {
  primaryTitle,
  longTitle,
  closeSquare,
  communityCompleteTitle,
  communityProgressTitle,
  smallChip,
}

/// Displays a label either on its own plaque or inside an existing plaque.
///
/// Use [WoodPlaqueText.content] when a [WoodPlaque] or [WoodPlaqueButton]
/// already provides the wooden background.
class WoodPlaqueText extends StatelessWidget {
  const WoodPlaqueText({
    super.key,
    required this.type,
    this.text,
    this.child,
    this.footer,
    this.size,
    this.dimensions,
    this.contentInsets,
    this.style,
    this.textColor,
    this.textAlign = TextAlign.center,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textKey,
    this.fitChild = true,
  }) : assert((text == null) != (child == null)),
       _drawPlaque = true;

  const WoodPlaqueText.content({
    super.key,
    required this.type,
    this.text,
    this.child,
    this.footer,
    this.style,
    this.textColor,
    this.textAlign = TextAlign.center,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textKey,
  }) : assert((text == null) != (child == null)),
       size = null,
       dimensions = null,
       contentInsets = null,
       fitChild = true,
       _drawPlaque = false;

  final WoodPlaqueTextType type;
  final String? text;
  final Widget? child;
  final Widget? footer;
  final WoodPlaqueSize? size;
  final Size? dimensions;
  final EdgeInsets? contentInsets;
  final TextStyle? style;
  final Color? textColor;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow overflow;
  final Key? textKey;
  final bool fitChild;
  final bool _drawPlaque;

  static TextStyle styleFor(
    BuildContext context,
    WoodPlaqueTextType type, {
    TextStyle? style,
    Color? color,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final base = switch (type) {
      WoodPlaqueTextType.primaryTitle => textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      WoodPlaqueTextType.longTitle => textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      WoodPlaqueTextType.closeSquare => textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w900,
      ),
      WoodPlaqueTextType.communityCompleteTitle ||
      WoodPlaqueTextType.communityProgressTitle =>
        textTheme.titleMedium?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w900,
        ),
      WoodPlaqueTextType.smallChip => textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    };
    return (base ?? const TextStyle())
        .copyWith(color: color ?? FactoryPalette.plaqueText)
        .merge(style);
  }

  WoodPlaqueVariant get _plaqueVariant => switch (type) {
    WoodPlaqueTextType.primaryTitle => WoodPlaqueConfig.dialogTitle,
    WoodPlaqueTextType.longTitle => WoodPlaqueConfig.dropdownButton,
    WoodPlaqueTextType.closeSquare => WoodPlaqueConfig.dialogCloseButton,
    WoodPlaqueTextType.communityCompleteTitle ||
    WoodPlaqueTextType.communityProgressTitle =>
      WoodPlaqueConfig.communityCatalogInformation,
    WoodPlaqueTextType.smallChip => WoodPlaqueVariant.landscape640x256,
  };

  WoodPlaqueSize get _plaqueSize =>
      size ??
      switch (type) {
        WoodPlaqueTextType.primaryTitle ||
        WoodPlaqueTextType.communityCompleteTitle ||
        WoodPlaqueTextType.communityProgressTitle => WoodPlaqueSize.large,
        WoodPlaqueTextType.longTitle => WoodPlaqueSize.large,
        WoodPlaqueTextType.closeSquare ||
        WoodPlaqueTextType.smallChip => WoodPlaqueSize.small,
      };

  Widget _label(BuildContext context) {
    final resolvedStyle = styleFor(
      context,
      type,
      style: style,
      color: textColor,
    );
    if (text case final value?) {
      return Text(
        value,
        key: textKey,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: maxLines != 1,
        textAlign: textAlign,
        style: resolvedStyle,
      );
    }
    return DefaultTextStyle.merge(
      style: resolvedStyle,
      textAlign: textAlign,
      child: child ?? const SizedBox.shrink(),
    );
  }

  Widget _communityLabel(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final showFooter =
          type == WoodPlaqueTextType.communityProgressTitle && footer != null;

      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            left: width * .10,
            right: width * .10,
            top: showFooter ? height * .29 : 0,
            bottom: showFooter ? height * .46 : 0,
            child: Align(
              alignment: Alignment.center,
              child: FittedBox(fit: BoxFit.scaleDown, child: _label(context)),
            ),
          ),
          if (showFooter)
            Positioned(
              left: width * .12,
              right: width * .12,
              top: height * .50,
              height: height * .17,
              child: footer!,
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final isCommunity =
        type == WoodPlaqueTextType.communityCompleteTitle ||
        type == WoodPlaqueTextType.communityProgressTitle;
    final content = isCommunity ? _communityLabel(context) : _label(context);
    if (!_drawPlaque) return content;

    return WoodPlaque(
      size: _plaqueSize,
      variant: _plaqueVariant,
      dimensions: dimensions,
      contentInsets: contentInsets ?? (isCommunity ? EdgeInsets.zero : null),
      fitChild: isCommunity ? false : fitChild,
      child: content,
    );
  }
}
