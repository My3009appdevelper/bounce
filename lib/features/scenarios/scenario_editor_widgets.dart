import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/widgets/game_icons.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_slider.dart';

/// Botón cuadrado de madera de los editores.
class EditorSquareButton extends StatelessWidget {
  const EditorSquareButton({
    required this.tooltip,
    this.icon,
    this.image,
    required this.onPressed,
    this.iconColor,
    super.key,
  });

  final String tooltip;
  final IconData? icon;

  /// Ícono del juego, en lugar de [icon].
  final String? image;
  final VoidCallback? onPressed;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: WoodPlaqueSize.medium.squareSide,
    child: WoodPlaqueButton(
      tooltip: tooltip,
      onPressed: onPressed,
      size: WoodPlaqueSize.medium,
      variant: WoodPlaqueConfig.editorAction,
      child: switch (image) {
        final image? => Opacity(
          opacity: onPressed == null ? .45 : 1,
          child: GameIcon(image, size: 30),
        ),
        null => Icon(icon, color: iconColor ?? factoryPlaqueText, size: 22),
      },
    ),
  );
}

/// Deslizador de los editores: nombre, valor que se puede escribir y barra.
class EditorSlider extends StatelessWidget {
  const EditorSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.spanish,
    required this.onChanged,
    this.axis = Axis.horizontal,
    super.key,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool spanish;
  final ValueChanged<double> onChanged;
  final Axis axis;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          _EditableSliderValue(
            key: ValueKey(label),
            label: label,
            value: value,
            min: min,
            max: max,
            spanish: spanish,
            onChanged: onChanged,
          ),
        ],
      ),
      WoodPlaqueSlider(
        value: value.clamp(min, max).toDouble(),
        min: min,
        max: max,
        onChanged: onChanged,
        axis: axis,
      ),
    ],
  );
}

class _EditableSliderValue extends StatefulWidget {
  const _EditableSliderValue({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.spanish,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool spanish;
  final ValueChanged<double> onChanged;

  @override
  State<_EditableSliderValue> createState() => _EditableSliderValueState();
}

class _EditableSliderValueState extends State<_EditableSliderValue> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formattedValue);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _EditableSliderValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _controller.text = _formattedValue;
    }
  }

  String get _formattedValue => widget.value.toStringAsFixed(2);

  void _beginEditing() {
    final text = _formattedValue;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editing = true);
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) _finishEditing();
  }

  void _finishEditing() {
    if (!_editing) return;
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    final isValid =
        parsed != null &&
        parsed.isFinite &&
        parsed >= widget.min &&
        parsed <= widget.max;
    final nextValue = isValid ? parsed : widget.value;

    setState(() {
      _editing = false;
      _controller.text = nextValue.toStringAsFixed(2);
    });
    _focusNode.unfocus();
    if (isValid && nextValue != widget.value) widget.onChanged(nextValue);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return SizedBox(
        width: 56,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          textAlign: TextAlign.end,
          textInputAction: TextInputAction.done,
          keyboardType: TextInputType.numberWithOptions(
            decimal: true,
            signed: widget.min < 0,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
          ],
          style: Theme.of(context).textTheme.labelMedium,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
          onSubmitted: (_) => _finishEditing(),
          onEditingComplete: _finishEditing,
        ),
      );
    }

    return Tooltip(
      message: widget.spanish ? 'Presiona para editar' : 'Tap to edit',
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: _beginEditing,
        child: Text(
          _formattedValue,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
  }
}
