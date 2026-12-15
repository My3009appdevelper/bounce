import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wood_plaque.dart';

// The plaque artwork is rendered at a shared 4x source scale.
const double _woodPlaqueAssetScale = 4;

enum WoodPlaqueTextFormFieldType {
  square(WoodPlaqueVariant.square512x512),
  shortRectangle(WoodPlaqueVariant.landscape384x256),
  longRectangle(WoodPlaqueVariant.landscape1280x256);

  const WoodPlaqueTextFormFieldType(this.variant);

  final WoodPlaqueVariant variant;

  Size get displaySize => Size(
    variant.pixelWidth / _woodPlaqueAssetScale,
    variant.pixelHeight / _woodPlaqueAssetScale,
  );
}

/// Text form field drawn over the selected plaque asset at a shared image scale.
class WoodPlaqueTextFormField extends StatelessWidget {
  const WoodPlaqueTextFormField({
    required this.decoration,
    this.fieldKey,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.style,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.validator,
    this.onEditingComplete,
    this.textAlign = TextAlign.center,
    this.textAlignVertical = TextAlignVertical.center,
    this.enabled = true,
    this.plaqueType = WoodPlaqueTextFormFieldType.longRectangle,
    this.contentInsets,
    this.maxLines = 1,
    super.key,
  });

  final Key? fieldKey;
  final InputDecoration decoration;
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final TextStyle? style;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final VoidCallback? onEditingComplete;
  final TextAlign textAlign;
  final TextAlignVertical textAlignVertical;
  final bool enabled;
  final WoodPlaqueTextFormFieldType plaqueType;

  final EdgeInsets? contentInsets;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final imageSize = plaqueType.displaySize;
    final insets = contentInsets ?? _defaultInsets(imageSize);
    final theme = Theme.of(context);
    final titleStyle =
        decoration.labelStyle ??
        theme.inputDecorationTheme.labelStyle ??
        theme.textTheme.labelLarge;
    final title =
        decoration.label ??
        (decoration.labelText == null
            ? null
            : Text(decoration.labelText!, style: titleStyle));
    final helperText = decoration.helperText;
    final helperStyle =
        decoration.helperStyle ?? theme.inputDecorationTheme.helperStyle;

    return Center(
      child: UnconstrainedBox(
        constrainedAxis: Axis.vertical,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (title != null || decoration.prefixIcon != null) ...[
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: imageSize.width),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    if (decoration.prefixIcon case final icon?) icon,
                    if (title case final titleWidget?)
                      DefaultTextStyle(
                        style: titleStyle ?? const TextStyle(),
                        textAlign: TextAlign.center,
                        child: titleWidget,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
            ],
            Stack(
              alignment: Alignment.center,
              children: [
                Image.asset(
                  plaqueType.variant.assetPath,
                  scale: _woodPlaqueAssetScale,
                  fit: BoxFit.none,
                  filterQuality: FilterQuality.none,
                  excludeFromSemantics: true,
                ),
                Positioned.fill(
                  child: Padding(
                    padding: insets,
                    child: Center(
                      child: TextFormField(
                        key: fieldKey,
                        controller: controller,
                        initialValue: initialValue,
                        focusNode: focusNode,
                        style: style,
                        keyboardType: keyboardType,
                        textInputAction: textInputAction,
                        inputFormatters: inputFormatters,
                        onChanged: onChanged,
                        validator: validator,
                        onEditingComplete: onEditingComplete,
                        textAlign: textAlign,
                        textAlignVertical: textAlignVertical,
                        enabled: enabled,
                        maxLines: maxLines,
                        decoration: InputDecoration(
                          hintText: decoration.hintText,
                          hintStyle: decoration.hintStyle,
                          hintMaxLines: decoration.hintMaxLines,
                          errorText: decoration.errorText,
                          errorStyle: decoration.errorStyle,
                          errorMaxLines: decoration.errorMaxLines,
                          suffixIcon: decoration.suffixIcon,
                          suffixIconConstraints:
                              decoration.suffixIconConstraints,
                          isDense: true,
                          filled: false,
                          fillColor: Colors.transparent,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 0,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (helperText != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: imageSize.width),
                child: Text(
                  helperText,
                  style: helperStyle,
                  maxLines: decoration.helperMaxLines,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  EdgeInsets _defaultInsets(Size plaqueSize) => switch (plaqueType) {
    WoodPlaqueTextFormFieldType.square => EdgeInsets.fromLTRB(
      plaqueSize.width * .14,
      plaqueSize.height * .12,
      plaqueSize.width * .14,
      plaqueSize.height * .12,
    ),
    WoodPlaqueTextFormFieldType.shortRectangle ||
    WoodPlaqueTextFormFieldType.longRectangle => EdgeInsets.fromLTRB(
      plaqueSize.width * .06,
      plaqueSize.height * .08,
      plaqueSize.width * .06,
      plaqueSize.height * .08,
    ),
  };
}
