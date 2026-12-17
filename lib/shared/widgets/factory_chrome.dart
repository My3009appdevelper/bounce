import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatting/coin_amount.dart';
import '../artwork/fruit_palette.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';
import 'wood_plaque_text.dart';

const factoryPlaqueText = FactoryPalette.plaqueText;

class FactoryGrass extends StatelessWidget {
  const FactoryGrass({
    required this.child,
    this.shaded = false,
    this.backgroundAsset,
    super.key,
  });

  final Widget child;
  final bool shaded;
  final String? backgroundAsset;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FactoryPalette.grass,
      image: DecorationImage(
        image: AssetImage(
          backgroundAsset ?? 'assets/images/edificio/suelos/cesped-fruteria.webp',
        ),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        colorFilter: shaded
            ? const ColorFilter.mode(Color(0x54000000), BlendMode.srcOver)
            : null,
      ),
    ),
    child: child,
  );
}

/// La barra de arriba de todas las pestañas: menú, título y oro. Sus tamaños
/// y su acomodo se cambian solo aquí.
class GameHeader extends StatelessWidget {
  const GameHeader({
    required this.menu,
    required this.title,
    required this.gold,
    required this.incomeRate,
    this.onTitlePressed,
    this.titleTooltip,
    this.previous,
    this.next,
    super.key,
  });

  /// Igual en todas las pestañas, para que lo de abajo mida lo mismo.
  static const height = 64.0;

  /// Lo que asoman las flechas a cada lado de la placa del título.
  static const _arrowOverhang = 6.0;

  /// Lo que ocupan el menú y el oro: iguales, para que el título quede al
  /// centro.
  static const sideWidth = 91.0;

  final Widget menu;
  final String title;
  final String gold;
  final String incomeRate;

  /// Tocar el título, cuando sirve para algo.
  final VoidCallback? onTitlePressed;
  final String? titleTooltip;

  /// Botones montados en los extremos del título, sin achicarlo.
  final Widget? previous, next;

  @override
  Widget build(BuildContext context) {
    Widget label = WoodPlaqueText(
      key: const ValueKey('header-title'),
      type: WoodPlaqueTextType.primaryTitle,
      text: title,
    );
    if (onTitlePressed != null) {
      label = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTitlePressed,
        child: label,
      );
      if (titleTooltip case final tooltip?) {
        label = Tooltip(message: tooltip, child: label);
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            SizedBox(
              width: sideWidth,
              child: Align(alignment: Alignment.centerLeft, child: menu),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: previous == null && next == null
                    ? label
                    : Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _arrowOverhang,
                            ),
                            child: label,
                          ),
                          if (previous case final button?)
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              child: Center(child: button),
                            ),
                          if (next case final button?)
                            Positioned(
                              right: 0,
                              top: 0,
                              bottom: 0,
                              child: Center(child: button),
                            ),
                        ],
                      ),
              ),
            ),
            SizedBox(
              width: sideWidth,
              child: Align(
                alignment: Alignment.centerRight,
                child: FactoryGoldPlaque(gold: gold, incomeRate: incomeRate),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La placa del oro y de lo que entra por segundo.
class FactoryGoldPlaque extends StatelessWidget {
  const FactoryGoldPlaque({
    required this.gold,
    required this.incomeRate,
    super.key,
  });

  final String gold;
  final String incomeRate;

  @override
  Widget build(BuildContext context) => FactoryHudPlaque(
    children: [
      CoinAmount(
        gold,
        style: FactoryHudPlaque.titleStyle(context, size: 13),
        iconSize: 14,
      ),
      Text('$incomeRate/s', style: FactoryHudPlaque.lineStyle(context)),
    ],
  );
}

/// Placa de la barra de arriba, siempre en su proporción original (896×512).
class FactoryHudPlaque extends StatelessWidget {
  const FactoryHudPlaque({required this.children, super.key});

  final List<Widget> children;

  static const _variant = WoodPlaqueVariant.landscape896x512;
  static const _maxHeight = 52.0;

  /// Texto de una línea de las placas.
  static TextStyle lineStyle(BuildContext context, {double size = 11}) =>
      WoodPlaqueText.styleFor(
        context,
        WoodPlaqueTextType.smallChip,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          height: 1.15,
          fontFeatures: const [FontFeature.tabularFigures()],
          shadows: const [
            Shadow(
              color: FactoryPalette.woodShadow,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        color: factoryPlaqueText,
      );

  /// Primera línea de cada placa, en otro color para que se lea como título.
  static TextStyle titleStyle(BuildContext context, {double size = 11}) =>
      lineStyle(context, size: size).copyWith(color: FactoryPalette.hudTitle);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final ratio = _variant.pixelWidth / _variant.pixelHeight;
      final height = math.min(_maxHeight, space.maxWidth / ratio);
      final width = height * ratio;
      // WoodPlaque se centra en todo el ancho libre; con la caja a su medida
      // se puede pegar a un lado.
      return SizedBox(
        width: width,
        height: height,
        child: WoodPlaque(
          size: WoodPlaqueSize.medium,
          variant: _variant,
          dimensions: Size(width, height),
          contentInsets: EdgeInsets.symmetric(
            horizontal: width * .09,
            vertical: height * .13,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );
    },
  );
}

class FactoryPlaqueTab extends StatelessWidget {
  const FactoryPlaqueTab(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Tab(
    height: 64,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 112, maxHeight: 56),
        child: WoodPlaque(
          size: WoodPlaqueSize.medium,
          variant: WoodPlaqueConfig.buildingHeader,
          child: WoodPlaqueText.content(
            type: WoodPlaqueTextType.longTitle,
            text: label,
          ),
        ),
      ),
    ),
  );
}
