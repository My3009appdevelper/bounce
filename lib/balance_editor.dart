import 'package:flutter/material.dart';

import 'game_balance.dart';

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
  late final _fields = {
    for (final field in BalanceField.values)
      field: TextEditingController(text: _display(widget.balance[field])),
  };

  String _text(String en, String es) => widget.spanish ? es : en;
  String _display(double value) =>
      value == value.round() ? value.toInt().toString() : value.toString();

  double? _read(BalanceField field) =>
      double.tryParse(_fields[field]!.text.trim().replaceAll(',', '.'));

  String? _validate(BalanceField field) {
    final value = _read(field);
    if (value == null || !field.accepts(value)) {
      final range = '${_display(field.min)} – ${_display(field.max)}';
      return field.whole
          ? _text('Whole number ($range)', 'Número entero ($range)')
          : _text('Allowed range $range', 'Rango permitido $range');
    }
    if (field == BalanceField.customerWholesaleMax &&
        value < (_read(BalanceField.customerWholesaleMin) ?? 0)) {
      return _text(
        'Must be at least the truck minimum',
        'Debe ser igual o mayor al mínimo del camión',
      );
    }
    return null;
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_text('Game settings', 'Ajustes del juego'))),
    body: SafeArea(
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final field in BalanceField.values) ...[
                if (field == BalanceField.speed)
                  _heading(_text('Motion', 'Movimiento')),
                if (field == BalanceField.reward)
                  _heading(_text('Gold per bounce', 'Oro por rebote')),
                if (field == BalanceField.fruitSaleMultiplier)
                  _heading(_text('Fruit sales', 'Venta de frutas')),
                if (field == BalanceField.colorPrice)
                  _heading(_text('Prices in coins', 'Precios en monedas')),
                if (field == BalanceField.customerInterval)
                  _heading(
                    _text('Customers and wholesale', 'Clientes y mayoreo'),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _fields[field],
                    decoration: InputDecoration(
                      labelText: _text(field.english, field.spanish),
                      helperText: _help(field),
                      helperMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: !field.whole,
                    ),
                    validator: (_) => _validate(field),
                  ),
                ),
              ],
              OutlinedButton(
                onPressed: () {
                  for (final field in BalanceField.values) {
                    _fields[field]!.text = _display(field.initial);
                  }
                },
                child: Text(_text('Load defaults', 'Cargar valores iniciales')),
              ),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: FilledButton(
        onPressed: _apply,
        child: Text(_text('Apply changes', 'Aplicar cambios')),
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
    _ => null,
  };

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}
