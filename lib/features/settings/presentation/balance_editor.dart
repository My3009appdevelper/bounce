import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/factory_chrome.dart'
    show FactoryGrass, factoryPlaqueText;
import '../../../shared/artwork/fruit_palette.dart';
import '../../../core/formatting/economy_amount.dart';
import '../domain/game_balance.dart';
import 'market_balance_summary.dart';

class BalanceEditor extends StatefulWidget {
  const BalanceEditor({
    required this.balance,
    required this.spanish,
    super.key,
  });

  final GameBalance balance;
  final bool spanish;

  @override
  State<BalanceEditor> createState() => _BalanceEditorState();
}

class _BalanceEditorState extends State<BalanceEditor> {
  final _form = GlobalKey<FormState>();
  static const _orderedFields = [
    BalanceField.speed,
    BalanceField.speedIncrement,
    BalanceField.reward,
    BalanceField.rewardIncrease,
    BalanceField.productRewardGrowth,
    BalanceField.milestoneGoldBonusPercent,
    BalanceField.openingPremiumGoldPercent,
    BalanceField.fruitSaleMultiplier,
    BalanceField.fruitSaleMilestoneStep,
    BalanceField.colorPrice,
    BalanceField.colorPriceGrowth,
    BalanceField.productPriceGrowth,
    BalanceField.orderDemandMinFactor,
    BalanceField.orderDemandMaxFactor,
    BalanceField.orderProductionWeight,
    BalanceField.orderInventoryWeight,
    BalanceField.orderAvailabilityWeight,
    BalanceField.orderRandomWeight,
    BalanceField.orderProductionHorizonFactor,
  ];
  late final _fields = {
    for (final field in BalanceField.values)
      field: TextEditingController(text: _display(field, widget.balance)),
  };

  String _text(String en, String es) => widget.spanish ? es : en;
  String _display(BalanceField field, GameBalance balance) {
    if (field.monetary) return balance.money(field).toDecimalString();
    final value = balance[field];
    return value == value.round() ? value.toInt().toString() : value.toString();
  }

  Object? _parseValue(BalanceField field, String text) {
    final normalized = text.trim().replaceAll(',', '.');
    return field.monetary
        ? DecimalRatio.tryParse(normalized)
        : double.tryParse(normalized);
  }

  Object? _read(BalanceField field) => _parseValue(field, _fields[field]!.text);

  Object _currentValue(BalanceField field) => field.monetary
      ? widget.balance.money(field).toDecimalString()
      : widget.balance[field];

  GameBalance _previewBalance() => GameBalance.fromJson({
    for (final field in BalanceField.values)
      field.name: _read(field) ?? _currentValue(field),
  });

  String? _validate(BalanceField field) => _validateWith(field, _read);

  String? _validateWith(
    BalanceField field,
    Object? Function(BalanceField field) read,
  ) {
    final value = read(field);
    if (value == null || !field.acceptsValue(value)) {
      final range = field.monetary
          ? '${_displayLimit(field.min)} – '
                '${_text('no upper limit', 'sin límite superior')}'
          : '${_displayLimit(field.min)} – ${_displayLimit(field.max)}';
      return field.whole
          ? _text('Whole number ($range)', 'Número entero ($range)')
          : _text('Allowed range $range', 'Rango permitido $range');
    }
    if ((field == BalanceField.orderDemandMinFactor ||
            field == BalanceField.orderDemandMaxFactor) &&
        ((read(BalanceField.orderDemandMinFactor) as num? ?? 0) >
            (read(BalanceField.orderDemandMaxFactor) as num? ?? 0))) {
      return _text(
        'Minimum must not exceed maximum',
        'El mínimo no puede superar el máximo',
      );
    }
    return null;
  }

  String _displayLimit(double value) =>
      value == value.round() ? value.toInt().toString() : value.toString();

  Future<void> _editMarketParameters(
    String title,
    List<BalanceField> fields,
  ) async {
    final result = await showDialog<Map<BalanceField, String>>(
      context: context,
      builder: (context) => _MarketParameterDialog(
        title: title,
        spanish: widget.spanish,
        fields: fields,
        initialValues: {
          for (final field in fields) field: _fields[field]!.text,
        },
        helpText: _help,
        validator: (field, values) => _validateWith(
          field,
          (candidate) => _parseValue(candidate, values[candidate]!),
        ),
      ),
    );
    if (!mounted || result == null) return;
    for (final entry in result.entries) {
      _fields[entry.key]!.text = entry.value;
    }
    setState(() {});
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    final balance = GameBalance.fromJson({
      for (final field in BalanceField.values) field.name: _read(field)!,
    });
    Navigator.of(context).pop(balance);
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: factoryPlaqueText,
      fontWeight: FontWeight.w800,
      shadows: const [
        Shadow(
          color: FactoryPalette.woodShadow,
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ],
    );

    return FactoryGrass(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: factoryPlaqueText,
          centerTitle: true,
          title: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190, maxHeight: 56),
            child: WoodPlaque(
              size: WoodPlaqueSize.medium,
              child: Text(
                _text('Game settings', 'Ajustes del juego'),
                style: titleStyle,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: Form(
            key: _form,
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: SizedBox(
                  width: math.min(constraints.maxWidth, 520),
                  height: constraints.maxHeight,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MarketBalanceSummary(
                          balance: _previewBalance(),
                          spanish: widget.spanish,
                          onEdit: _editMarketParameters,
                        ),
                        const SizedBox(height: 8),
                        for (final field in _orderedFields) ...[
                          if (_section(field) case final title?)
                            _heading(title),
                          _parameterField(field),
                        ],
                        const SizedBox(height: 4),
                        Center(
                          child: SizedBox(
                            width: 190,
                            height: 62,
                            child: _woodAction(
                              _text(
                                'Load defaults',
                                'Cargar valores iniciales',
                              ),
                              () {
                                for (final field in BalanceField.values) {
                                  _fields[field]!.text = field.monetary
                                      ? DecimalRatio.fromNum(
                                          field.initial,
                                        ).toDecimalString()
                                      : _displayLimit(field.initial);
                                }
                                setState(() {});
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: SizedBox(
            height: 62,
            child: Center(
              child: SizedBox(
                width: 210,
                height: 62,
                child: _woodAction(
                  _text('Apply changes', 'Aplicar cambios'),
                  _apply,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _parameterField(BalanceField field) {
    final inputTheme = Theme.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: BorderSide(
        color: FactoryPalette.plaqueMuted.withValues(alpha: .68),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: FactoryPalette.woodShadow.withValues(alpha: .78),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: FactoryPalette.plaqueMuted.withValues(alpha: .45),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 3,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
          child: TextFormField(
            controller: _fields[field],
            style: inputTheme.textTheme.bodyLarge?.copyWith(
              color: Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              labelText: _text(field.english, field.spanish),
              labelStyle: const TextStyle(color: FactoryPalette.plaqueText),
              helperText: _help(field),
              helperStyle: const TextStyle(color: FactoryPalette.plaqueMuted),
              helperMaxLines: 2,
              filled: true,
              fillColor: Colors.black.withValues(alpha: .18),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              enabledBorder: border,
              border: border,
              focusedBorder: border.copyWith(
                borderSide: const BorderSide(
                  color: FactoryPalette.plaqueText,
                  width: 2,
                ),
              ),
              errorBorder: border.copyWith(
                borderSide: const BorderSide(color: Color(0xffffb4ab)),
              ),
              focusedErrorBorder: border.copyWith(
                borderSide: const BorderSide(
                  color: Color(0xffffb4ab),
                  width: 2,
                ),
              ),
              errorStyle: const TextStyle(color: Color(0xffffd9d3)),
            ),
            keyboardType: TextInputType.numberWithOptions(
              decimal: !field.whole,
            ),
            onChanged: (_) => setState(() {}),
            validator: (_) => _validate(field),
          ),
        ),
      ),
    );
  }

  Widget _woodAction(String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: WoodPlaqueButton(
      onPressed: onTap,
      size: WoodPlaqueSize.medium,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: factoryPlaqueText,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(
              color: FactoryPalette.woodShadow,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    ),
  );

  String? _help(BalanceField field) => switch (field) {
    BalanceField.milestoneGoldBonusPercent => _text(
      '0% keeps the pigment bonus. 100% applies the full bonus to gold.',
      'Con 0% el bono sigue en los pigmentos. Con 100% también se aplica completo al oro.',
    ),
    BalanceField.openingPremiumGoldPercent => _text(
      'If the first ball costs double its base price, 50% gives ×1.5 gold per bounce.',
      'Si la primera bola cuesta el doble de su precio base, 50% da ×1.5 oro por rebote.',
    ),
    BalanceField.fruitSaleMultiplier => _text(
      'At ×20, a 1-coin bounce gives a sale price of 20 coins per fruit.',
      'Con ×20, un rebote de 1 moneda da un precio de 20 monedas por fruta.',
    ),
    BalanceField.fruitSaleMilestoneStep => _text(
      'Added at each milestone. With +5, ×20 becomes ×25, then ×30.',
      'Se suma en cada hito. Con +5, ×20 pasa a ×25 y luego a ×30.',
    ),
    BalanceField.whitePriceMultiplier => _text(
      'With ×10 and a starting price of 200, the next prices are 2,000 and 20,000.',
      'Con ×10 y un precio inicial de 200, los siguientes cuestan 2,000 y 20,000.',
    ),
    BalanceField.customerWholesaleMin => _text(
      'Trucks consider stock and two minutes of estimated harvest.',
      'Los camiones consideran el inventario y dos minutos de cosecha estimada.',
    ),
    BalanceField.customerWholesaleUnlockStock => _text(
      'Trucks prefer fruit with this much stock. They can place smaller orders when supply is low.',
      'Los camiones prefieren frutas con estas existencias. Si hay poca oferta, pueden pedir menos.',
    ),
    BalanceField.advancedOrderMinimumBase => _text(
      'Capacity used by advanced vehicles at level 1.',
      'Capacidad de los vehículos avanzados en el nivel 1.',
    ),
    BalanceField.advancedOrderMaximumBase => _text(
      'Finite vehicles reach this base at level 9.',
      'Los vehículos finitos alcanzan esta base en el nivel 9.',
    ),
    BalanceField.advancedSpaceshipOrderMaximum => _text(
      'Caps the spaceship demand at every level; its default is 1 billion fruits.',
      'Limita el pedido de la nave espacial en todos los niveles; por defecto es de 1,000 millones de frutas.',
    ),
    BalanceField.advancedUpgradePriceGrowth => _text(
      'Multiplies each next advanced vehicle improvement price.',
      'Multiplica el precio de cada siguiente mejora avanzada.',
    ),
    BalanceField.rocketUpgradePriceBase => _text(
      'Lower this value to make the rocket more accessible.',
      'Baja este valor para que el cohete sea más accesible.',
    ),
    BalanceField.spaceshipUpgradePriceBase => _text(
      'Lower this value to make the spaceship more accessible.',
      'Baja este valor para que la nave espacial sea más accesible.',
    ),
    _ => null,
  };

  String? _section(BalanceField field) => switch (field) {
    BalanceField.orderDemandMinFactor => _text(
      'Order demand',
      'Demanda de pedidos',
    ),
    BalanceField.speed => _text('Characteristics', 'Características'),
    BalanceField.reward => _text('Economy and gold', 'Economía y oro'),
    BalanceField.fruitSaleMultiplier => _text('Fruit sales', 'Venta de frutas'),
    BalanceField.colorPrice => _text('Ball prices', 'Precios de bolas'),
    _ => null,
  };

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 250, maxHeight: 56),
        child: WoodPlaque(
          size: WoodPlaqueSize.medium,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: factoryPlaqueText,
              fontWeight: FontWeight.w800,
              shadows: const [
                Shadow(
                  color: FactoryPalette.woodShadow,
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _MarketParameterDialog extends StatefulWidget {
  const _MarketParameterDialog({
    required this.title,
    required this.spanish,
    required this.fields,
    required this.initialValues,
    required this.helpText,
    required this.validator,
  });

  final String title;
  final bool spanish;
  final List<BalanceField> fields;
  final Map<BalanceField, String> initialValues;
  final String? Function(BalanceField field) helpText;
  final String? Function(BalanceField field, Map<BalanceField, String> values)
  validator;

  @override
  State<_MarketParameterDialog> createState() => _MarketParameterDialogState();
}

class _MarketParameterDialogState extends State<_MarketParameterDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<BalanceField, TextEditingController> _controllers = {
    for (final field in widget.fields)
      field: TextEditingController(text: widget.initialValues[field]),
  };

  String _text(String en, String es) => widget.spanish ? es : en;

  Map<BalanceField, String> get _values => {
    for (final field in widget.fields) field: _controllers[field]!.text,
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: factoryPlaqueText,
      fontWeight: FontWeight.w800,
      shadows: const [
        Shadow(
          color: FactoryPalette.woodShadow,
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ],
    );

    return BounceDialog(
      maxWidth: 520,
      maxHeightFactor: .82,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      padding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 56),
                  child: WoodPlaque(
                    size: WoodPlaqueSize.medium,
                    child: Text(
                      _text('Edit ${widget.title}', 'Editar ${widget.title}'),
                      textAlign: TextAlign.center,
                      style: titleStyle,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _text(
                    'Tap Save to apply these values to this vehicle family.',
                    'Pulsa Guardar para aplicar estos valores a esta familia de mercado.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: FactoryPalette.plaqueMuted,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                for (final field in widget.fields) _field(context, field),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 132,
                      height: 56,
                      child: _woodAction(
                        _text('Cancel', 'Cancelar'),
                        () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 132,
                      height: 56,
                      child: _woodAction(_text('Save', 'Guardar'), () {
                        if (_form.currentState!.validate()) {
                          Navigator.of(context).pop(_values);
                        }
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(BuildContext context, BalanceField field) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: BorderSide(
        color: FactoryPalette.plaqueMuted.withValues(alpha: .68),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: TextFormField(
        key: ValueKey('market-edit-${field.name}'),
        controller: _controllers[field],
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          labelText: _text(field.english, field.spanish),
          labelStyle: const TextStyle(color: FactoryPalette.plaqueText),
          helperText: widget.helpText(field),
          helperStyle: const TextStyle(color: FactoryPalette.plaqueMuted),
          helperMaxLines: 2,
          filled: true,
          fillColor: Colors.black.withValues(alpha: .18),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          enabledBorder: border,
          border: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(
              color: FactoryPalette.plaqueText,
              width: 2,
            ),
          ),
          errorBorder: border.copyWith(
            borderSide: const BorderSide(color: Color(0xffffb4ab)),
          ),
          focusedErrorBorder: border.copyWith(
            borderSide: const BorderSide(color: Color(0xffffb4ab), width: 2),
          ),
          errorStyle: const TextStyle(color: Color(0xffffd9d3)),
        ),
        keyboardType: TextInputType.numberWithOptions(decimal: !field.whole),
        validator: (_) => widget.validator(field, _values),
      ),
    );
  }

  Widget _woodAction(String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: WoodPlaqueButton(
      onPressed: onTap,
      size: WoodPlaqueSize.medium,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: factoryPlaqueText,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(
              color: FactoryPalette.woodShadow,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    ),
  );
}
