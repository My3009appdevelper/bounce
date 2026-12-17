import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/wood_plaque_scrollbar.dart';
import '../../../shared/widgets/wood_plaque_snackbar.dart';
import '../../../shared/widgets/wood_plaque_switch.dart';
import '../../floors/game_floor_catalog.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../pets/scene/pet_roaming_scene.dart';
import '../../scenarios/scenario_editor_widgets.dart';
import '../data/gacha_machine_layout_repository.dart';
import '../domain/gacha_machine_layout.dart';
import 'gacha_machine_prop.dart';

/// Arma la máquina de gacha y la acomoda en el jardín de Mascotas, con las
/// mascotas paseando para ver cómo la rodean. [petIds] son las del jugador; sin
/// ninguna pasean todas.
Future<void> showGachaMachineEditor(
  BuildContext context, {
  Set<String> petIds = const {},
}) => showDialog<void>(
  context: context,
  builder: (context) => _GachaMachineEditor(petIds: petIds),
);

class _GachaMachineEditor extends StatefulWidget {
  const _GachaMachineEditor({required this.petIds});

  final Set<String> petIds;

  @override
  State<_GachaMachineEditor> createState() => _GachaMachineEditorState();
}

class _GachaMachineEditorState extends State<_GachaMachineEditor> {
  final _repository = GachaMachineLayoutRepository.instance;
  final _scroll = ScrollController();
  var _showHitbox = true;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String es, String en) => _spanish ? es : en;

  @override
  void initState() {
    super.initState();
    unawaited(_repository.load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    final contents = _repository.exportJson();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        title: Text(
          _text('Exportar configuración JSON', 'Export object settings JSON'),
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              contents,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: contents));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (!mounted) return;
              WoodPlaqueSnackBar.show(
                context,
                _text('JSON copiado.', 'JSON copied.'),
              );
            },
            icon: Icons.copy,
            label: _text('Copiar', 'Copy'),
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(dialogContext),
            label: _text('Cerrar', 'Close'),
          ),
        ],
      ),
    );
  }

  Widget _preview(GachaMachineLayout layout) => LayoutBuilder(
    builder: (context, space) => GestureDetector(
      // Arrastrar mueve la máquina.
      onPanUpdate: (details) => _repository.update(
        layout.copyWith(
          x: (layout.x + details.delta.dx / space.maxWidth).clamp(0, 1),
          y: (layout.y + details.delta.dy / space.maxHeight).clamp(0, 1.1),
        ),
      ),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              floorGroundAsset,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.none,
            ),
            PetRoamingScene(
              pets: [
                for (final pet in homePets)
                  if (widget.petIds.isEmpty || widget.petIds.contains(pet.id))
                    pet,
              ],
              active: true,
              prop: (area) => gachaMachineProp(layout, area),
            ),
            if (_showHitbox)
              if (layout.hitboxIn(space.biggest) case final hitbox?)
                Positioned.fromRect(
                  rect: hitbox,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0x55FF3030),
                        border: Border.fromBorderSide(
                          BorderSide(color: Color(0xFFFF3030), width: 1.5),
                        ),
                      ),
                    ),
                  ),
                ),
            IgnorePointer(
              child: CustomPaint(
                painter: _DepthPointPainter(
                  base: Offset(
                    layout.x * space.maxWidth,
                    layout.y * space.maxHeight,
                  ),
                  depth: layout.sortYIn(space.biggest),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _controls(GachaMachineLayout layout) {
    Widget slider(
      String label,
      double value,
      double min,
      double max,
      GachaMachineLayout Function(double) change,
    ) => EditorSlider(
      label: label,
      value: value.clamp(min, max).toDouble(),
      min: min,
      max: max,
      spanish: _spanish,
      onChanged: (next) => _repository.update(change(next)),
    );
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
    final size = _text('Tamaño', 'Size');
    final height = _text('Altura', 'Height');
    final sideways = _text('Izquierda / derecha', 'Left / right');
    final upDown = _text('Arriba / abajo', 'Up / down');

    return [
      section(_text('Máquina', 'Machine')),
      slider(size, layout.size, .1, .6, (v) => layout.copyWith(size: v)),
      slider(sideways, layout.x, 0, 1, (v) => layout.copyWith(x: v)),
      slider(upDown, layout.y, 0, 1.1, (v) => layout.copyWith(y: v)),
      slider(
        _text(
          'Ajuste vertical del punto de orden',
          'Depth point vertical adjustment',
        ),
        layout.depthY,
        0,
        600,
        (v) => layout.copyWith(depthY: v),
      ),
      const Divider(height: 28),
      section(_text('Bola de cristal', 'Glass ball')),
      slider(
        _text('Tamaño de la bola', 'Ball size'),
        layout.globeSize,
        250,
        800,
        (v) => layout.copyWith(globeSize: v),
      ),
      slider(
        _text('Altura de la bola', 'Ball height'),
        layout.globeY,
        -350,
        100,
        (v) => layout.copyWith(globeY: v),
      ),
      const Divider(height: 28),
      section(_text('Perilla', 'Knob')),
      slider(
        _text('Tamaño de la perilla', 'Knob size'),
        layout.knobSize,
        40,
        240,
        (v) => layout.copyWith(knobSize: v),
      ),
      slider(height, layout.knobY, 60, 400, (v) => layout.copyWith(knobY: v)),
      const Divider(height: 28),
      section(_text('Cápsulas', 'Capsules')),
      slider(
        _text('Tamaño de las cápsulas', 'Capsule size'),
        layout.capsuleSize,
        40,
        220,
        (v) => layout.copyWith(capsuleSize: v),
      ),
      const Divider(height: 28),
      section(_text('Colisión', 'Collision')),
      WoodPlaqueSwitch(
        label: _text('Ver hitbox', 'Show hitbox'),
        spanish: _spanish,
        value: _showHitbox,
        onChanged: (value) => setState(() => _showHitbox = value),
      ),
      slider(
        _text('Ancho', 'Width'),
        layout.hitboxWidth,
        0,
        800,
        (v) => layout.copyWith(hitboxWidth: v),
      ),
      slider(
        _text('Alto', 'Height'),
        layout.hitboxHeight,
        0,
        400,
        (v) => layout.copyWith(hitboxHeight: v),
      ),
      slider(
        _text('Posición horizontal', 'Horizontal position'),
        layout.hitboxX,
        -100,
        612,
        (v) => layout.copyWith(hitboxX: v),
      ),
      slider(
        _text('Posición vertical', 'Vertical position'),
        layout.hitboxY,
        100,
        600,
        (v) => layout.copyWith(hitboxY: v),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // La misma estructura que la configuración de un objeto.
    final screenSize = MediaQuery.sizeOf(context);
    final dialogHeight = math.min(820.0, screenSize.height - 48).toDouble();
    final previewHeight = math
        .min(400.0, math.max(280.0, dialogHeight * .48))
        .toDouble();

    return BounceDialog(
      maxWidth: 720,
      maxHeight: dialogHeight,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: math.min(720.0, screenSize.width - 32).toDouble(),
        height: dialogHeight,
        child: ValueListenableBuilder<GachaMachineLayout>(
          valueListenable: _repository.layout,
          builder: (context, layout, _) => Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: BounceDialogTitle(
                            child: Text(
                              _text('Máquina de gacha', 'Gacha machine'),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: BounceDialogCloseButton.buttonDimension,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      height: previewHeight,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _preview(layout),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                EditorSquareButton(
                                  tooltip: _text(
                                    'Exportar configuración JSON',
                                    'Export object settings JSON',
                                  ),
                                  icon: Icons.ios_share_rounded,
                                  onPressed: _export,
                                ),
                                const SizedBox(width: 6),
                                EditorSquareButton(
                                  tooltip: _text('Restaurar', 'Reset'),
                                  icon: Icons.restart_alt_rounded,
                                  onPressed: _repository.reset,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 20),
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: FactoryPalette.plaqueText),
                      child: WoodPlaqueScrollbar(
                        controller: _scroll,
                        child: ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                          children: _controls(layout),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              BounceDialogCloseButton(
                tooltip: _text('Cerrar', 'Close'),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La marca de los objetos del escenario: el apoyo y el punto de orden, que
/// decide qué mascotas se ven detrás o enfrente.
class _DepthPointPainter extends CustomPainter {
  const _DepthPointPainter({required this.base, required this.depth});

  final Offset base;
  final double depth;

  @override
  void paint(Canvas canvas, Size size) {
    const blue = Color(0xFF7C8CFF);
    final point = Offset(base.dx, depth);
    canvas.drawLine(
      base,
      point,
      Paint()
        ..color = const Color(0xCC7C8CFF)
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      point,
      7,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(point, 2.5, Paint()..color = blue);
    canvas.drawCircle(base, 5, Paint()..color = const Color(0xFFFFCE54));
  }

  @override
  bool shouldRepaint(_DepthPointPainter old) =>
      old.base != base || old.depth != depth;
}
