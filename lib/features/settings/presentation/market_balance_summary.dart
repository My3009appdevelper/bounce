import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_text.dart';
import '../../market/presentation/customer_arrival.dart'
    show marketName, marketOrderSprite;
import '../../../shared/widgets/factory_chrome.dart' show factoryPlaqueText;
import '../../factory/catalog/floor_catalog.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../core/formatting/economy_amount.dart';
import '../domain/game_balance.dart';
import '../../market/domain/market_balance_rules.dart';
import '../../factory/domain/progress.dart';

typedef MarketBalanceEditCallback =
    void Function(String title, List<BalanceField> fields);

class MarketBalanceSummary extends StatelessWidget {
  const MarketBalanceSummary({
    required this.balance,
    required this.spanish,
    this.onEdit,
    super.key,
  });

  final GameBalance balance;
  final bool spanish;
  final MarketBalanceEditCallback? onEdit;

  String _text(String en, String es) => spanish ? es : en;

  String _seconds(double value) {
    final formatted = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
    return '$formatted s';
  }

  String _quantity(num value) => formatCompactQuantity(value.round());

  String _money(BalanceField field) =>
      formatCompactMoney(balance.money(field).toBigInt(AmountRounding.nearest));

  String _levelRange({
    required double base,
    required double reduction,
    required double minimum,
  }) {
    final levels = MarketBalanceRules.intervalLevels(
      base: base,
      reduction: reduction,
      minimum: minimum,
    );
    return '0–${levels - 1}';
  }

  String _intervalRange({
    required double base,
    required double reduction,
    required double minimum,
  }) => '${_seconds(base)} → ${_seconds(minimum)}';

  String _advancedCapacityRange(MarketOrderKind kind) {
    final first = MarketBalanceRules.advancedOrderCapacity(balance, kind, 1);
    final last = MarketBalanceRules.advancedOrderCapacity(
      balance,
      kind,
      MarketBalanceRules.advancedOrderLevels,
    );
    return '${_quantity(MarketBalanceRules.orderMinimum(balance, kind))}–${_quantity(first)} → ${_quantity(last)}';
  }

  String _advancedIntervalRange(MarketOrderKind kind) =>
      '${_seconds(MarketBalanceRules.advancedInterval(balance, kind, 1))} → '
      '${_seconds(MarketBalanceRules.advancedInterval(balance, kind, MarketBalanceRules.advancedOrderLevels))}';

  String _advancedLineRange(int productCount) {
    final maximum = MarketBalanceRules.advancedLineMaximum(
      productCount,
      MarketBalanceRules.advancedOrderLevels,
    );
    return '1 → $maximum';
  }

  String _advancedFruitRange(int productCount) =>
      '1 → ${MarketBalanceRules.unlockedFruitCount(productCount, MarketBalanceRules.advancedOrderLevels)}';

  static const _advancedKinds = [
    MarketOrderKind.train,
    MarketOrderKind.plane,
    MarketOrderKind.cruise,
    MarketOrderKind.rocket,
    MarketOrderKind.spaceship,
  ];

  List<_MarketRowData> _marketRows(int productCount) => [
    _MarketRowData(
      kind: MarketOrderKind.retail,
      title: marketName(MarketOrderKind.retail, spanish),
      levels: _levelRange(
        base: balance[BalanceField.customerInterval],
        reduction: balance[BalanceField.customerIntervalReduction],
        minimum: 2,
      ),
      arrival: _intervalRange(
        base: balance[BalanceField.customerInterval],
        reduction: balance[BalanceField.customerIntervalReduction],
        minimum: 2,
      ),
      capacity: '1–${balance[BalanceField.customerRetailMax].toInt()}',
      fruits: _text('All $productCount', 'Todas ($productCount)'),
      lines: '1–$productCount',
      upgrade:
          '${_money(BalanceField.customerArrivalUpgradeBase)} ×${balance[BalanceField.customerArrivalUpgradeGrowth].toStringAsFixed(2)}',
      fields: const [
        BalanceField.customerInterval,
        BalanceField.customerIntervalReduction,
        BalanceField.customerRetailMax,
        BalanceField.customerArrivalUpgradeBase,
        BalanceField.customerArrivalUpgradeGrowth,
      ],
    ),
    _MarketRowData(
      kind: MarketOrderKind.truck,
      title: marketName(MarketOrderKind.truck, spanish),
      levels: _levelRange(
        base: balance[BalanceField.truckInterval],
        reduction: balance[BalanceField.truckIntervalReduction],
        minimum: 5,
      ),
      arrival: _intervalRange(
        base: balance[BalanceField.truckInterval],
        reduction: balance[BalanceField.truckIntervalReduction],
        minimum: 5,
      ),
      capacity:
          '${MarketBalanceRules.orderMinimum(balance, MarketOrderKind.truck)}–${MarketBalanceRules.orderMaximum(balance, MarketOrderKind.truck)}',
      fruits: _text('All $productCount', 'Todas ($productCount)'),
      lines: '1–$productCount',
      upgrade:
          '${_money(BalanceField.truckArrivalUpgradeBase)} ×${balance[BalanceField.truckArrivalUpgradeGrowth].toStringAsFixed(2)}',
      fields: const [
        BalanceField.truckInterval,
        BalanceField.truckIntervalReduction,
        BalanceField.customerWholesaleMax,
        BalanceField.customerWholesaleUnlockStock,
        BalanceField.truckArrivalUpgradeBase,
        BalanceField.truckArrivalUpgradeGrowth,
      ],
    ),
    _MarketRowData(
      kind: MarketOrderKind.ship,
      title: marketName(MarketOrderKind.ship, spanish),
      levels: _levelRange(
        base: balance[BalanceField.shipInterval],
        reduction: balance[BalanceField.shipIntervalReduction],
        minimum: 15,
      ),
      arrival: _intervalRange(
        base: balance[BalanceField.shipInterval],
        reduction: balance[BalanceField.shipIntervalReduction],
        minimum: 15,
      ),
      capacity:
          '${MarketBalanceRules.orderMinimum(balance, MarketOrderKind.ship)}–${MarketBalanceRules.orderMaximum(balance, MarketOrderKind.ship)}',
      fruits: _text('All $productCount', 'Todas ($productCount)'),
      lines: '1–$productCount',
      upgrade:
          '${_money(BalanceField.shipArrivalUpgradeBase)} ×${balance[BalanceField.shipArrivalUpgradeGrowth].toStringAsFixed(2)}',
      fields: const [
        BalanceField.shipInterval,
        BalanceField.shipIntervalReduction,
        BalanceField.shipMaximumOrder,
        BalanceField.shipArrivalUpgradeBase,
        BalanceField.shipArrivalUpgradeGrowth,
      ],
    ),
    for (final kind in _advancedKinds) _advancedRow(kind, productCount),
  ];

  _MarketRowData _advancedRow(MarketOrderKind kind, int productCount) {
    final priceField = _advancedPriceField(kind);
    return _MarketRowData(
      kind: kind,
      title: marketName(kind, spanish),
      levels: '1–${MarketBalanceRules.advancedOrderLevels}',
      arrival: _advancedIntervalRange(kind),
      capacity: _advancedCapacityRange(kind),
      fruits: _advancedFruitRange(productCount),
      lines: _advancedLineRange(productCount),
      upgrade:
          '${_money(priceField)} ×${balance[BalanceField.advancedUpgradePriceGrowth].toStringAsFixed(2)}',
      fields: [
        _advancedMinimumField(kind),
        _advancedIntervalField(kind),
        _advancedReductionField(kind),
        BalanceField.advancedOrderMaximumBase,
        BalanceField.advancedOrderGrowth,
        priceField,
        BalanceField.advancedUpgradePriceGrowth,
        if (kind == MarketOrderKind.spaceship)
          BalanceField.advancedSpaceshipOrderMaximum,
      ],
    );
  }

  BalanceField _advancedMinimumField(MarketOrderKind kind) => switch (kind) {
    MarketOrderKind.train => BalanceField.advancedTrainMinimumInterval,
    MarketOrderKind.plane => BalanceField.advancedPlaneMinimumInterval,
    MarketOrderKind.cruise => BalanceField.advancedCruiseMinimumInterval,
    MarketOrderKind.rocket => BalanceField.advancedRocketMinimumInterval,
    MarketOrderKind.spaceship => BalanceField.advancedSpaceshipMinimumInterval,
    _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
  };

  BalanceField _advancedIntervalField(MarketOrderKind kind) => switch (kind) {
    MarketOrderKind.train => BalanceField.advancedTrainInterval,
    MarketOrderKind.plane => BalanceField.advancedPlaneInterval,
    MarketOrderKind.cruise => BalanceField.advancedCruiseInterval,
    MarketOrderKind.rocket => BalanceField.advancedRocketInterval,
    MarketOrderKind.spaceship => BalanceField.advancedSpaceshipInterval,
    _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
  };

  BalanceField _advancedReductionField(MarketOrderKind kind) => switch (kind) {
    MarketOrderKind.train => BalanceField.advancedTrainIntervalReduction,
    MarketOrderKind.plane => BalanceField.advancedPlaneIntervalReduction,
    MarketOrderKind.cruise => BalanceField.advancedCruiseIntervalReduction,
    MarketOrderKind.rocket => BalanceField.advancedRocketIntervalReduction,
    MarketOrderKind.spaceship =>
      BalanceField.advancedSpaceshipIntervalReduction,
    _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
  };

  BalanceField _advancedPriceField(MarketOrderKind kind) => switch (kind) {
    MarketOrderKind.train => BalanceField.trainUpgradePriceBase,
    MarketOrderKind.plane => BalanceField.planeUpgradePriceBase,
    MarketOrderKind.cruise => BalanceField.cruiseUpgradePriceBase,
    MarketOrderKind.rocket => BalanceField.rocketUpgradePriceBase,
    MarketOrderKind.spaceship => BalanceField.spaceshipUpgradePriceBase,
    _ => throw ArgumentError.value(kind, 'kind', 'Not an advanced vehicle'),
  };

  @override
  Widget build(BuildContext context) {
    final productCount = defaultFloorCatalog.products.length;
    final rows = _marketRows(productCount);
    final edit = onEdit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(context, _text('Market summary', 'Resumen del mercado')),
        _sectionTitle(
          context,
          _text('Customers and vehicles', 'Clientes y vehículos'),
        ),
        _note(
          context,
          _text(
            'Tap a row to edit its real balance parameters. A line is one different fruit inside the same order; it is not the quantity of fruit.',
            'Toca una fila para editar sus parámetros reales de balance. Una línea es una fruta distinta dentro del mismo pedido; no es la cantidad de fruta.',
          ),
        ),
        _table(
          context,
          headers: [
            _MarketCell.text(_text('Vehicle', 'Vehículo')),
            _MarketCell.text(_text('Levels', 'Niveles')),
            _MarketCell.text(_text('Arrival', 'Llegada')),
            _MarketCell.text(_text('Capacity', 'Capacidad')),
            _MarketCell.text(_text('Fruits unlocked', 'Frutas desbloqueadas')),
            _MarketCell.text(_text('Lines / order', 'Líneas / pedido')),
            _MarketCell.text(_text('Upgrade', 'Mejora')),
          ],
          rows: [
            for (final row in rows)
              [
                _MarketCell.widget(
                  _vehicleImage(row.kind, spanish),
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.levels,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.arrival,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.capacity,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.fruits,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.lines,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
                _MarketCell.text(
                  row.upgrade,
                  onTap: edit == null
                      ? null
                      : () => edit(row.title, row.fields),
                ),
              ],
          ],
        ),
        _table(
          context,
          title: _text('Progression by level', 'Progresión avanzada por nivel'),
          headers: [
            _MarketCell.text(_text('Level', 'Nivel')),
            _MarketCell.text(_text('Fruits', 'Frutas')),
            _MarketCell.text(_text('Lines', 'Líneas')),
            for (final kind in MarketOrderKind.values)
              _MarketCell.widget(_progressionHeader(kind, spanish)),
          ],
          rows: [
            for (var level = 0; level <= _progressionMaxLevel(); level++)
              [
                _MarketCell.text('$level'),
                _MarketCell.text(_progressionFruitCell(productCount, level)),
                _MarketCell.text(_progressionLinesCell(productCount, level)),
                for (final kind in MarketOrderKind.values)
                  _MarketCell.text(
                    _progressionValue(kind, level),
                    onTap: edit == null
                        ? null
                        : () => edit(
                            marketName(kind, spanish),
                            _fieldsForKind(kind, rows),
                          ),
                  ),
              ],
          ],
        ),
        _note(
          context,
          _text(
            'Basic customers, cars and trucks keep their current rules. Advanced vehicles unlock the first fruit for each level and use the shared four-order quota. Levels and unlocked fruits are derived from progression; arrival, capacity and upgrade values are the editable parameters.',
            'Clientes, autos y camiones conservan sus reglas actuales. Los vehículos avanzados desbloquean la primera fruta de cada nivel y usan el cupo compartido de cuatro pedidos. Los niveles y las frutas desbloqueadas se derivan de la progresión; llegada, capacidad y mejoras son los parámetros editables.',
          ),
        ),
      ],
    );
  }

  List<BalanceField> _fieldsForKind(
    MarketOrderKind kind,
    List<_MarketRowData> rows,
  ) => rows.firstWhere((row) => row.kind == kind).fields;

  int _progressionMaxLevel() {
    final basicLevelCount = [
      MarketBalanceRules.intervalLevels(
        base: balance[BalanceField.customerInterval],
        reduction: balance[BalanceField.customerIntervalReduction],
        minimum: 2,
      ),
      MarketBalanceRules.intervalLevels(
        base: balance[BalanceField.truckInterval],
        reduction: balance[BalanceField.truckIntervalReduction],
        minimum: 5,
      ),
      MarketBalanceRules.intervalLevels(
        base: balance[BalanceField.shipInterval],
        reduction: balance[BalanceField.shipIntervalReduction],
        minimum: 15,
      ),
    ].reduce((a, b) => math.max(a, b).toInt());
    return math
        .max(basicLevelCount - 1, MarketBalanceRules.advancedOrderLevels)
        .toInt();
  }

  String _progressionFruitCell(int productCount, int level) => level <= 0
      ? '—'
      : MarketBalanceRules.unlockedFruitCount(productCount, level).toString();

  String _progressionLinesCell(int productCount, int level) {
    if (level == 0) return '1–$productCount';
    if (level > MarketBalanceRules.advancedOrderLevels) return '—';
    return _advancedLinesAtLevel(productCount, level);
  }

  String _progressionValue(MarketOrderKind kind, int level) {
    switch (kind) {
      case MarketOrderKind.retail:
        if (level >
            MarketBalanceRules.intervalLevels(
                  base: balance[BalanceField.customerInterval],
                  reduction: balance[BalanceField.customerIntervalReduction],
                  minimum: 2,
                ) -
                1) {
          return '—';
        }
        return '${_seconds(math.max(2, balance[BalanceField.customerInterval] - balance[BalanceField.customerIntervalReduction] * level))}\n1–${balance[BalanceField.customerRetailMax].toInt()}';
      case MarketOrderKind.truck:
        if (level >
            MarketBalanceRules.intervalLevels(
                  base: balance[BalanceField.truckInterval],
                  reduction: balance[BalanceField.truckIntervalReduction],
                  minimum: 5,
                ) -
                1) {
          return '—';
        }
        return '${_seconds(math.max(5, balance[BalanceField.truckInterval] - balance[BalanceField.truckIntervalReduction] * level))}\n${MarketBalanceRules.orderMinimum(balance, MarketOrderKind.truck)}–${MarketBalanceRules.orderMaximum(balance, MarketOrderKind.truck)}';
      case MarketOrderKind.ship:
        if (level >
            MarketBalanceRules.intervalLevels(
                  base: balance[BalanceField.shipInterval],
                  reduction: balance[BalanceField.shipIntervalReduction],
                  minimum: 15,
                ) -
                1) {
          return '—';
        }
        return '${_seconds(math.max(15, balance[BalanceField.shipInterval] - balance[BalanceField.shipIntervalReduction] * level))}\n${MarketBalanceRules.orderMinimum(balance, MarketOrderKind.ship)}–${MarketBalanceRules.orderMaximum(balance, MarketOrderKind.ship)}';
      case MarketOrderKind.train:
      case MarketOrderKind.plane:
      case MarketOrderKind.cruise:
      case MarketOrderKind.rocket:
      case MarketOrderKind.spaceship:
        if (level < 1 || level > MarketBalanceRules.advancedOrderLevels) {
          return '—';
        }
        return '${_seconds(MarketBalanceRules.advancedInterval(balance, kind, level))}\n${_quantity(MarketBalanceRules.orderMinimum(balance, kind))}–${_quantity(MarketBalanceRules.advancedOrderCapacity(balance, kind, level))}';
    }
  }

  Widget _vehicleImage(MarketOrderKind kind, bool spanish) => Semantics(
    key: ValueKey('market-vehicle-${kind.name}'),
    label: marketName(kind, spanish),
    button: onEdit != null,
    child: Tooltip(
      message: marketName(kind, spanish),
      child: SizedBox(
        width: 62,
        height: 44,
        child: Image.asset(
          marketOrderSprite(kind),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      ),
    ),
  );

  Widget _progressionHeader(MarketOrderKind kind, bool spanish) => Semantics(
    label: marketName(kind, spanish),
    child: SizedBox(
      width: 62,
      height: 42,
      child: Image.asset(
        marketOrderSprite(kind),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      ),
    ),
  );

  String _advancedLinesAtLevel(int productCount, int level) =>
      '${MarketBalanceRules.advancedLineMaximum(productCount, level)}';

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 6),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280, maxHeight: 56),
        child: WoodPlaque(
          size: WoodPlaqueSize.medium,
          variant: WoodPlaqueConfig.gameSettingsPanel,
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.primaryTitle,
            text: title,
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

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: FactoryPalette.woodShadow.withValues(alpha: .78),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: FactoryPalette.plaqueMuted.withValues(alpha: .45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: FactoryPalette.plaqueMuted,
            height: 1.2,
          ),
        ),
      ),
    ),
  );

  Widget _table(
    BuildContext context, {
    String? title,
    required List<_MarketCell> headers,
    required List<List<_MarketCell>> rows,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: FactoryPalette.plaqueText,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: FactoryPalette.woodShadow.withValues(alpha: .88),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: FactoryPalette.plaqueMuted.withValues(alpha: .52),
              ),
            ),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder.all(
                color: FactoryPalette.plaqueMuted.withValues(alpha: .32),
              ),
              children: [
                TableRow(
                  decoration: BoxDecoration(
                    color: FactoryPalette.plaqueMuted.withValues(alpha: .18),
                  ),
                  children: [
                    for (final cell in headers)
                      _cell(context, cell, header: true),
                  ],
                ),
                for (final row in rows)
                  TableRow(
                    children: [for (final cell in row) _cell(context, cell)],
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _cell(BuildContext context, _MarketCell cell, {bool header = false}) {
    final child =
        cell.child ??
        Text(
          cell.text ?? '',
          textAlign: header ? TextAlign.center : TextAlign.left,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: header
                ? FactoryPalette.plaqueText
                : FactoryPalette.plaqueMuted,
            fontWeight: header ? FontWeight.w800 : FontWeight.w600,
            height: 1.15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 58, maxWidth: 132),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: cell.child == null ? 7 : 4,
          vertical: cell.child == null ? 6 : 4,
        ),
        child: child,
      ),
    );
    if (cell.onTap == null) return content;
    return InkWell(onTap: cell.onTap, child: content);
  }
}

class _MarketRowData {
  const _MarketRowData({
    required this.kind,
    required this.title,
    required this.levels,
    required this.arrival,
    required this.capacity,
    required this.fruits,
    required this.lines,
    required this.upgrade,
    required this.fields,
  });

  final MarketOrderKind kind;
  final String title;
  final String levels;
  final String arrival;
  final String capacity;
  final String fruits;
  final String lines;
  final String upgrade;
  final List<BalanceField> fields;
}

class _MarketCell {
  const _MarketCell.text(this.text, {this.onTap}) : child = null;

  const _MarketCell.widget(this.child, {this.onTap}) : text = null;

  final String? text;
  final Widget? child;
  final VoidCallback? onTap;
}
