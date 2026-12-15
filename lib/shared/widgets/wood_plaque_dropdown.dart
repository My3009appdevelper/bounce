import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'buttons/wood_plaque_button.dart';
import 'factory_chrome.dart';
import 'wood_plaque_config.dart';
import 'wood_plaque.dart';
import 'wood_plaque_text.dart';

class WoodPlaqueDropdownOption<T> {
  const WoodPlaqueDropdownOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// A reusable dropdown with wooden plaques and a grassy options panel.
class WoodPlaqueDropdown<T> extends StatefulWidget {
  const WoodPlaqueDropdown({
    super.key,
    required this.value,
    required this.hint,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.menuWidth = 152,
  });

  final T? value;
  final String hint;
  final List<WoodPlaqueDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final double menuWidth;

  @override
  State<WoodPlaqueDropdown<T>> createState() => _WoodPlaqueDropdownState<T>();
}

class _WoodPlaqueDropdownState<T> extends State<WoodPlaqueDropdown<T>> {
  static const _plaqueContentWidthFactor = .8;

  final _portalController = OverlayPortalController();
  final _layerLink = LayerLink();
  bool _isOpen = false;

  String? get _selectedLabel {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.label;
    }
    return null;
  }

  void _toggleMenu() {
    if (!widget.enabled || widget.options.isEmpty) return;
    setState(() => _isOpen = !_isOpen);
    if (_isOpen) {
      _portalController.show();
    } else {
      _portalController.hide();
    }
  }

  void _closeMenu() {
    if (!_isOpen) return;
    setState(() => _isOpen = false);
    _portalController.hide();
  }

  void _select(WoodPlaqueDropdownOption<T> option) {
    widget.onChanged(option.value);
    _closeMenu();
  }

  EdgeInsets _contentInsets(Size size) => EdgeInsets.fromLTRB(
    size.width * .10,
    size.height * .10,
    size.width * .10,
    size.height * .10,
  );

  Widget _buildPlaqueContent(
    BuildContext context, {
    required String label,
    required double plaqueWidth,
    TextAlign textAlign = TextAlign.start,
    Widget? trailing,
  }) => SizedBox(
    width: plaqueWidth * _plaqueContentWidthFactor,
    child: Row(
      children: [
        Expanded(
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.longTitle,
            text: label,
            textAlign: textAlign,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: factoryPlaqueText,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 4), trailing],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !_isOpen,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _closeMenu();
    },
    child: OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: _buildOptionsOverlay,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final variant = WoodPlaqueConfig.dropdownButton;
          final aspectRatio = variant.pixelWidth / variant.pixelHeight;
          final desiredHeight = WoodPlaqueConfig.dropdownButtonHeight;
          final desiredWidth = desiredHeight * aspectRatio;
          final width = constraints.maxWidth.isFinite
              ? math.min(desiredWidth, constraints.maxWidth).toDouble()
              : desiredWidth;
          final dimensions = Size(width, width / aspectRatio);

          return CompositedTransformTarget(
            link: _layerLink,
            child: WoodPlaqueButton(
              variant: variant,
              dimensions: dimensions,
              contentInsets: _contentInsets(dimensions),
              tooltip: _selectedLabel ?? widget.hint,
              onPressed: widget.enabled && widget.options.isNotEmpty
                  ? _toggleMenu
                  : null,
              size: WoodPlaqueSize.medium,
              child: _buildPlaqueContent(
                context,
                label: _selectedLabel ?? widget.hint,
                plaqueWidth: dimensions.width,
                trailing: Icon(
                  _isOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: factoryPlaqueText,
                  size: 18,
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _buildOptionsOverlay(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final panelWidth = math
        .min(widget.menuWidth, math.max(1.0, screen.width - 16))
        .toDouble();
    final panelMaxHeight = math.min(360.0, screen.height * .6).toDouble();

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _closeMenu,
            child: const SizedBox.expand(),
          ),
        ),
        CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(0, 6),
          child: Material(
            color: Colors.transparent,
            elevation: 8,
            shadowColor: const Color(0x99000000),
            borderRadius: BorderRadius.circular(14),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: panelWidth,
                child: FactoryGrass(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: panelMaxHeight),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: widget.options.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final option = widget.options[index];
                        final selected = option.value == widget.value;
                        final variant = WoodPlaqueConfig.dropdownButton;
                        final aspectRatio =
                            variant.pixelWidth / variant.pixelHeight;
                        final optionWidth = math
                            .max(1.0, panelWidth - 16)
                            .toDouble();
                        final dimensions = Size(
                          optionWidth,
                          optionWidth / aspectRatio,
                        );
                        return Center(
                          child: WoodPlaqueButton(
                            variant: variant,
                            dimensions: dimensions,
                            contentInsets: _contentInsets(dimensions),
                            tooltip: option.label,
                            onPressed: () => _select(option),
                            size: WoodPlaqueSize.medium,
                            child: _buildPlaqueContent(
                              context,
                              label: option.label,
                              plaqueWidth: dimensions.width,
                              textAlign: TextAlign.center,
                              trailing: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: factoryPlaqueText,
                                      size: 16,
                                    )
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
