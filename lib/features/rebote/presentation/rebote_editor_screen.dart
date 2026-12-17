import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_snackbar.dart';
import '../../../shared/widgets/wood_plaque_text.dart';
import '../../home/domain/home_simulation.dart';
import '../../scenarios/scenario_camera_viewport.dart';
import '../../scenarios/scenario_catalog.dart';
import '../data/rebote_progress.dart';
import '../data/rebote_scenario_repository.dart';
import '../domain/rebote_scenario.dart';
import '../game/rebote_art.dart';
import 'rebote_screen.dart';

enum _Tool { path, frames, objects }

/// Editor Defense: dibujo el camino, pongo los marcos donde rebotan las bolas
/// y adorno, etapa por etapa. Se guarda solo en el teléfono.
class ReboteEditorScreen extends StatefulWidget {
  const ReboteEditorScreen({
    super.key,
    required this.simulation,
    this.repository,
  });

  /// Para probar el escenario con mis bolas y mascotas.
  final HomeSimulation simulation;
  final ReboteScenarioRepository? repository;

  @override
  State<ReboteEditorScreen> createState() => _ReboteEditorScreenState();
}

class _ReboteEditorScreenState extends State<ReboteEditorScreen> {
  static const _snap = 10.0;
  static const _categories = [
    'trees',
    'rocks',
    'lanterns',
    'shop',
    'home_objects',
    'houses',
  ];

  late final ReboteScenarioRepository _repository =
      widget.repository ?? ReboteScenarioRepository();
  final _art = ReboteArt();
  final _undo = <ReboteScenario>[];

  ReboteScenario? _scenario;
  Future<void> _saving = Future.value();

  int _stage = 1;
  _Tool _tool = _Tool.path;
  ReboteZone? _zone;
  ReboteObject? _object;

  // El gesto en curso.
  final _pointers = <int>{};
  ReboteScenario? _before;
  bool _drawing = false;
  bool _fromEntrance = false;
  bool _dragging = false;
  Offset _grab = Offset.zero;

  ScenarioCameraController? _camera;
  int _cameraStage = 0;
  Size _viewport = Size.zero;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String english, String spanish) => _spanish ? spanish : english;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _camera?.dispose();
    _art.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final scenario = await _repository.load();
    if (mounted) setState(() => _scenario = scenario);
    // Los objetos y fondos pueden llegar después que el mapa.
    await loadScenarioCatalog();
    if (mounted) setState(() {});
  }

  void _message(String message) =>
      WoodPlaqueSnackBar.show(context, message, replaceCurrent: true);

  // ---- Cambios. ----

  void _save() {
    final scenario = _scenario;
    if (scenario == null) return;
    _saving = _saving.then((_) => _repository.saveDraft(scenario)).catchError((
      Object error,
    ) {
      debugPrint('[REBOTE][EDITOR] $error');
    });
  }

  /// Un cambio completo: se puede deshacer y se guarda.
  void _change(ReboteScenario next) {
    setState(() {
      _undo.add(_scenario!);
      _scenario = next;
    });
    _save();
  }

  void _undoLast() {
    if (_undo.isEmpty) return;
    setState(() {
      _scenario = _undo.removeLast();
      _zone = null;
      _object = null;
    });
    _save();
  }

  void _setStage(int stage) => setState(() {
    _stage = stage;
    _zone = null;
    _object = null;
  });

  void _setTool(_Tool tool) => setState(() {
    _tool = tool;
    _zone = null;
    _object = null;
  });

  // ---- Gestos sobre el mapa. ----

  Offset _clamp(Offset point) {
    final bounds = ReboteArt.boundsOf(_stage);
    double snap(double value, double from, double to) =>
        ((value / _snap).round() * _snap).clamp(from, to).toDouble();
    return Offset(
      snap(point.dx, bounds.left, bounds.right),
      snap(point.dy, bounds.top, bounds.bottom),
    );
  }

  (int, int) _cellAt(Offset point) {
    final (col, row) = ReboteScenario.cellAt(point.dx, point.dy);
    return (
      col.clamp(ReboteScenario.minCol(_stage), ReboteScenario.maxCol),
      row.clamp(ReboteScenario.minRow(_stage), ReboteScenario.maxRow),
    );
  }

  void _down(int pointer, Offset point) {
    _pointers.add(pointer);
    // Con dos dedos se hace zoom: lo que iba a medias se deshace.
    if (_pointers.length > 1) {
      setState(() {
        if (_before != null) _scenario = _before;
        _before = null;
        _drawing = false;
        _dragging = false;
      });
      return;
    }
    switch (_tool) {
      case _Tool.path:
        _startStroke(point);
      case _Tool.frames || _Tool.objects:
        _startDrag(point);
    }
  }

  void _startStroke(Offset point) {
    final scenario = _scenario!;
    if (!scenario.canDrawPath(_stage)) {
      _message(
        _text(
          'Erase the path of later stages first.',
          'Borra primero el camino de las etapas siguientes.',
        ),
      );
      return;
    }
    final (col, row) = _cellAt(point);
    if (scenario.path.isEmpty) {
      if (_stage != 1) {
        _message(_text('Draw stage 1 first.', 'Dibuja primero la etapa 1.'));
        return;
      }
      _before = scenario;
      _drawing = true;
      _fromEntrance = false;
      setState(
        () => _scenario = scenario.copyWith(
          path: [RebotePathCell(col, row, _stage)],
        ),
      );
      return;
    }
    if (scenario.path.last.at(col, row)) {
      _fromEntrance = false;
    } else if (_stage == 1 && scenario.path.first.at(col, row)) {
      _fromEntrance = true;
    } else {
      _message(
        _stage == 1
            ? _text(
                'Start on the entrance or the house.',
                'Empieza en la entrada o en la casa.',
              )
            : _text('Start on the house.', 'Empieza en la casa.'),
      );
      return;
    }
    _before = scenario;
    _drawing = true;
  }

  void _startDrag(Offset point) {
    final scenario = _scenario!;
    ReboteZone? zone;
    ReboteObject? object;
    // El de encima gana.
    if (_tool == _Tool.frames) {
      for (final item in scenario.zonesAt(_stage)) {
        if (item.contains(point.dx, point.dy)) zone = item;
      }
    } else {
      for (final item in scenario.objects) {
        if (item.stage <= _stage &&
            _art
                .objectRect(item.image, item.x, item.y, item.height)
                .inflate(4)
                .contains(point)) {
          object = item;
        }
      }
    }
    setState(() {
      _zone = zone;
      _object = object;
      if (zone == null && object == null) return;
      _before = scenario;
      _dragging = true;
      _grab =
          (zone != null
              ? Offset(zone.x, zone.y)
              : Offset(object!.x, object.y)) -
          point;
    });
  }

  void _move(Offset point) {
    final scenario = _scenario!;
    if (_pointers.length != 1) return;
    if (_drawing) {
      final (col, row) = _cellAt(point);
      final end = _fromEntrance ? scenario.path.first : scenario.path.last;
      if (end.at(col, row)) return;
      setState(
        () => _scenario = scenario.extendPath(
          _stage,
          col,
          row,
          fromEntrance: _fromEntrance,
        ),
      );
    } else if (_dragging) {
      final target = _clamp(point + _grab);
      if (_zone case final zone?) {
        if (target == Offset(zone.x, zone.y)) return;
        final moved = zone.moved(target.dx, target.dy);
        setState(() {
          _zone = moved;
          _scenario = scenario.copyWith(
            zones: [
              for (final item in scenario.zones)
                identical(item, zone) ? moved : item,
            ],
          );
        });
      } else if (_object case final object?) {
        if (target == Offset(object.x, object.y)) return;
        _replaceObject(object, object.copyWith(x: target.dx, y: target.dy));
      }
    }
  }

  void _replaceObject(ReboteObject from, ReboteObject to) {
    final scenario = _scenario!;
    setState(() {
      _object = to;
      _scenario = scenario.copyWith(
        objects: [
          for (final item in scenario.objects)
            identical(item, from) ? to : item,
        ],
      );
    });
  }

  void _up(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.isNotEmpty) return;
    final before = _before;
    setState(() {
      _before = null;
      _drawing = false;
      _dragging = false;
    });
    if (before != null && !identical(before, _scenario)) {
      _undo.add(before);
      _save();
    }
  }

  // ---- Agregar y quitar. ----

  Offset get _viewCenter {
    final camera = _camera;
    if (camera == null) return Offset.zero;
    return _clamp(
      camera.toScene(_viewport.center(Offset.zero)) +
          ReboteArt.boundsOf(_stage).topLeft,
    );
  }

  void _addZone(ReboteFrame frame) {
    final at = _viewCenter;
    final zone = ReboteZone(frame.id, at.dx, at.dy, _stage);
    _change(_scenario!.copyWith(zones: [..._scenario!.zones, zone]));
    setState(() => _zone = zone);
  }

  void _addObject(String category, ScenarioAssetDefinition asset) {
    final image = asset.path!;
    _art.ask(image, width: 192);
    if (category == 'houses') {
      _change(_scenario!.copyWith(house: image));
      return;
    }
    final factor = switch (category) {
      'trees' => .3,
      'rocks' => 1.2,
      'lanterns' => .95,
      _ => .5,
    };
    final at = _viewCenter;
    final object = ReboteObject(
      image,
      at.dx,
      at.dy,
      (asset.logicalHeight * factor).clamp(16, 200).roundToDouble(),
      _stage,
    );
    _change(_scenario!.copyWith(objects: [..._scenario!.objects, object]));
    setState(() => _object = object);
  }

  void _resize(double factor) {
    final object = _object;
    if (object == null) return;
    final next = object.copyWith(
      height: (object.height * factor).clamp(12, 260).roundToDouble(),
    );
    _undo.add(_scenario!);
    _replaceObject(object, next);
    _save();
  }

  void _removeSelected() {
    final scenario = _scenario!;
    final zone = _zone, object = _object;
    _change(
      scenario.copyWith(
        zones: [
          for (final item in scenario.zones)
            if (!identical(item, zone)) item,
        ],
        objects: [
          for (final item in scenario.objects)
            if (!identical(item, object)) item,
        ],
      ),
    );
    setState(() {
      _zone = null;
      _object = null;
    });
  }

  void _nextGround() {
    final grounds = [for (final item in scenarioEnvironments) item.groundAsset];
    if (grounds.isEmpty) return;
    final next =
        grounds[(grounds.indexOf(_scenario!.ground) + 1) % grounds.length];
    _art.ask(next, width: 512);
    _change(_scenario!.copyWith(ground: next));
  }

  // ---- Probar, exportar y restablecer. ----

  void _play() {
    final scenario = _scenario!;
    if (scenario.problem case final problem?) {
      _message(
        problem == 'path'
            ? _text('Draw the stage 1 path.', 'Dibuja el camino de la etapa 1.')
            : _text(
                'Add a frame in stage 1.',
                'Pon al menos un marco en la etapa 1.',
              ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            backgroundColor: FactoryPalette.grass,
            leadingWidth: 56,
            leading: _square(
              Icons.arrow_back_rounded,
              _text('Back', 'Regresar'),
              () => Navigator.pop(context),
            ),
          ),
          body: ReboteScreen(
            simulation: widget.simulation,
            active: true,
            // Probar no da diamantes ni récords.
            progress: ReboteProgress(null),
            scenario: scenario,
          ),
        ),
      ),
    );
  }

  Future<void> _export() async {
    final source = ReboteScenarioRepository.encode(_scenario!);
    await showDialog<void>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(_text('Export', 'Exportar')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(child: SelectableText(source)),
        ),
        actions: [
          WoodPlaqueDialogButton(
            label: _text('Copy', 'Copiar'),
            icon: Icons.copy_rounded,
            onPressed: () {
              unawaited(Clipboard.setData(ClipboardData(text: source)));
              Navigator.pop(context);
              _message(_text('Copied.', 'Copiado.'));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _reset() async {
    final reset = await showDialog<bool>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: Text(_text('Reset?', '¿Restablecer?')),
        content: Text(
          _text(
            'You go back to the scenario that ships with the game.',
            'Vuelves al escenario que trae el juego.',
          ),
          textAlign: TextAlign.center,
        ),
        actions: [
          WoodPlaqueDialogButton(
            label: _text('Cancel', 'Cancelar'),
            onPressed: () => Navigator.pop(context, false),
          ),
          WoodPlaqueDialogButton(
            label: _text('Reset', 'Restablecer'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (reset != true || !mounted) return;
    final scenario = await _repository.bundled();
    if (!mounted) return;
    _change(scenario);
    _saving = _saving.then((_) => _repository.discardDraft());
  }

  // ---- Pantalla. ----

  Widget _square(IconData icon, String tooltip, VoidCallback? onPressed) =>
      WoodPlaqueButton(
        tooltip: tooltip,
        variant: WoodPlaqueConfig.buildingMenuButton,
        onPressed: onPressed,
        child: Icon(icon, color: FactoryPalette.plaqueText, size: 22),
      );

  Widget _glow(bool selected, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      boxShadow: selected
          ? const [
              BoxShadow(color: FactoryPalette.purchaseGlow, spreadRadius: 3),
            ]
          : const [],
    ),
    child: child,
  );

  Widget _row(List<Widget> children) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 8,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scenario = _scenario;
    return Scaffold(
      body: FactoryGrass(
        child: SafeArea(
          child: scenario == null
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.all(8),
                  child: _editor(scenario),
                ),
        ),
      ),
    );
  }

  Widget _editor(ReboteScenario scenario) {
    _art.askScenario(scenario);
    return Column(
      spacing: 8,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _square(
              Icons.arrow_back_rounded,
              _text('Back', 'Regresar'),
              () => Navigator.pop(context),
            ),
            const WoodPlaqueText(
              type: WoodPlaqueTextType.longTitle,
              text: 'Editor Defense',
            ),
            _square(
              Icons.undo_rounded,
              _text('Undo', 'Deshacer'),
              _undo.isEmpty ? null : _undoLast,
            ),
          ],
        ),
        _row([
          for (var stage = 1; stage <= ReboteScenario.stages; stage++)
            _glow(
              stage == _stage,
              GestureDetector(
                key: ValueKey('editor-stage-$stage'),
                onTap: () => _setStage(stage),
                child: WoodPlaqueText(
                  type: WoodPlaqueTextType.smallChip,
                  text: '${_text('Stage', 'Etapa')} $stage',
                ),
              ),
            ),
        ]),
        Expanded(child: _canvas(scenario)),
        SizedBox(height: 116, child: _panel()),
        _row([
          for (final (tool, label, icon) in [
            (_Tool.path, _text('Path', 'Camino'), Icons.route_rounded),
            (
              _Tool.frames,
              _text('Frames', 'Marcos'),
              Icons.crop_square_rounded,
            ),
            (_Tool.objects, _text('Objects', 'Objetos'), Icons.park_rounded),
          ])
            _glow(
              tool == _tool,
              WoodPlaqueDialogButton(
                key: ValueKey('editor-tool-${tool.name}'),
                label: label,
                icon: icon,
                onPressed: () => _setTool(tool),
              ),
            ),
        ]),
        _row([
          WoodPlaqueDialogButton(
            label: _text('Test', 'Probar'),
            icon: Icons.play_arrow_rounded,
            onPressed: _play,
          ),
          WoodPlaqueDialogButton(
            label: _text('Export', 'Exportar'),
            icon: Icons.upload_rounded,
            onPressed: _export,
          ),
          WoodPlaqueDialogButton(
            label: _text('Reset', 'Restablecer'),
            icon: Icons.restart_alt_rounded,
            onPressed: _reset,
          ),
        ]),
      ],
    );
  }

  Widget _panel() {
    final note = TextStyle(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w700,
      fontSize: 13,
      shadows: const [
        Shadow(color: FactoryPalette.woodShadow, offset: Offset(0, 1)),
      ],
    );
    return switch (_tool) {
      _Tool.path => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _stage == 1
                  ? _text(
                      'Drag from the entrance to the house.\n'
                          'Drag back to erase.',
                      'Arrastra desde la entrada hasta la casa.\n'
                          'Regresa sobre el camino para borrar.',
                    )
                  : _text(
                      'Drag from the house into the new land.\n'
                          'Drag back to erase.',
                      'Arrastra desde la casa hacia lo nuevo.\n'
                          'Regresa sobre el camino para borrar.',
                    ),
              textAlign: TextAlign.center,
              style: note,
            ),
          ),
          WoodPlaqueDialogButton(
            label: _text('Erase path', 'Quitar camino'),
            icon: Icons.delete_outline_rounded,
            onPressed: () => _change(_scenario!.clearPath(_stage)),
          ),
        ],
      ),
      _Tool.frames => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          _palette([for (final frame in reboteFrames) _frameThumbnail(frame)]),
          if (_zone != null)
            _row([_remove()])
          else
            Text(
              _text('Tap a frame to add it.', 'Toca un marco para ponerlo.'),
              style: note,
            ),
        ],
      ),
      _Tool.objects => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          _palette([
            for (final id in _categories)
              for (final category in scenarioObjectCategories)
                if (category.id == id)
                  for (final assetId in category.assetIds)
                    if (scenarioAssetById(assetId) case final asset?
                        when asset.path != null)
                      _thumbnail(
                        ValueKey('editor-object-${asset.id}'),
                        asset.path!,
                        asset.name(_spanish),
                        () => _addObject(id, asset),
                      ),
          ]),
          _row([
            WoodPlaqueDialogButton(
              label: _text('Ground', 'Fondo'),
              icon: Icons.grass_rounded,
              onPressed: _nextGround,
            ),
            if (_object != null) ...[
              _square(
                Icons.remove_rounded,
                _text('Smaller', 'Más chico'),
                () => _resize(1 / 1.15),
              ),
              _square(
                Icons.add_rounded,
                _text('Bigger', 'Más grande'),
                () => _resize(1.15),
              ),
              _remove(),
            ],
          ]),
        ],
      ),
    };
  }

  Widget _remove() => WoodPlaqueDialogButton(
    label: _text('Remove', 'Quitar'),
    icon: Icons.delete_outline_rounded,
    onPressed: _removeSelected,
  );

  Widget _palette(List<Widget> children) => SizedBox(
    height: 48,
    child: Center(
      child: ListView.separated(
        shrinkWrap: true,
        scrollDirection: Axis.horizontal,
        itemCount: children.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) => children[index],
      ),
    ),
  );

  Widget _thumbnail(
    Key key,
    String asset,
    String tooltip,
    VoidCallback onPressed,
  ) => WoodPlaqueButton(
    key: key,
    tooltip: tooltip,
    variant: WoodPlaqueConfig.buildingMenuButton,
    onPressed: onPressed,
    child: SizedBox.square(
      dimension: 32,
      child: Image.asset(
        asset,
        cacheWidth: 96,
        filterQuality: FilterQuality.medium,
      ),
    ),
  );

  /// El marco sobre césped y a escala: los grandes se ven más grandes.
  Widget _frameThumbnail(ReboteFrame frame) {
    final scale =
        (14 + 32 * math.max(frame.width, frame.height) / 252) /
        math.max(frame.width, frame.height);
    return Tooltip(
      message:
          '${frame.round ? _text('Round', 'Redondo') : _text('Frame', 'Marco')} '
          '${frame.width.round()} × ${frame.height.round()}',
      child: GestureDetector(
        key: ValueKey('editor-frame-${frame.id}'),
        onTap: () => _addZone(frame),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: FactoryPalette.grass,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: FactoryPalette.woodShadow, width: 2),
          ),
          child: SizedBox(
            width: frame.width * scale,
            height: frame.height * scale,
            child: Image.asset(
              frame.asset,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }

  Widget _canvas(ReboteScenario scenario) => LayoutBuilder(
    builder: (context, constraints) {
      final (width, height) = ReboteScenario.sizeOf(_stage);
      final world = Size(width, height);
      final viewport = constraints.biggest;
      final fit = math.min(viewport.width / width, viewport.height / height);
      if (_camera == null || _stage != _cameraStage || viewport != _viewport) {
        final old = _camera;
        if (old != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
        }
        _camera = ScenarioCameraController()
          ..configureBounds(worldSize: world, viewportSize: viewport)
          ..value = ScenarioCameraViewport.transformForZoom(
            world,
            viewport,
            fit,
          );
        _cameraStage = _stage;
        _viewport = viewport;
      }
      Offset domain(Offset local) => local + ReboteArt.boundsOf(_stage).topLeft;
      return ClipRect(
        child: InteractiveViewer(
          transformationController: _camera,
          minScale: fit,
          maxScale: math.max(1.5, fit * 3),
          boundaryMargin: ScenarioCameraViewport.boundaryMarginForMinimumZoom(
            world,
            viewport,
            fit,
          ),
          constrained: false,
          // Con un dedo se dibuja o se arrastra; con dos se mueve y acerca.
          panEnabled: _tool != _Tool.path && !_dragging,
          child: SizedBox.fromSize(
            size: world,
            child: Listener(
              key: const ValueKey('editor-canvas'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) =>
                  _down(event.pointer, domain(event.localPosition)),
              onPointerMove: (event) => _move(domain(event.localPosition)),
              onPointerUp: (event) => _up(event.pointer),
              onPointerCancel: (event) => _up(event.pointer),
              child: CustomPaint(
                size: world,
                painter: _EditorPainter(
                  art: _art,
                  scenario: scenario,
                  stage: _stage,
                  grid: _tool == _Tool.path,
                  zone: _zone,
                  object: _object,
                  entrance: _text('ENTRANCE', 'ENTRADA'),
                  goal: _text('END', 'META'),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _EditorPainter extends CustomPainter {
  _EditorPainter({
    required this.art,
    required this.scenario,
    required this.stage,
    required this.grid,
    required this.zone,
    required this.object,
    required this.entrance,
    required this.goal,
  }) : super(repaint: art);

  final ReboteArt art;
  final ReboteScenario scenario;
  final int stage;
  final bool grid;
  final ReboteZone? zone;
  final ReboteObject? object;
  final String entrance, goal;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = ReboteArt.boundsOf(stage);
    canvas
      ..save()
      ..translate(-bounds.left, -bounds.top)
      ..clipRect(bounds);
    art.paintMap(canvas, scenario, stage, bounds);
    if (grid) {
      final line = Paint()..color = const Color(0x33000000);
      const cell = ReboteScenario.cell;
      for (var x = bounds.left; x <= bounds.right; x += cell) {
        canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), line);
      }
      for (var y = bounds.top; y <= bounds.bottom; y += cell) {
        canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), line);
      }
    }
    final glow = Paint()
      ..color = FactoryPalette.purchaseGlow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    if (zone case final zone?) {
      canvas.drawRect(ReboteArt.zoneRect(zone).inflate(3), glow);
    }
    if (object case final object?) {
      canvas.drawRect(
        art
            .objectRect(object.image, object.x, object.y, object.height)
            .inflate(2),
        glow,
      );
    }
    final path = scenario.pathAt(stage);
    if (path.isNotEmpty) {
      _label(canvas, entrance, path.first);
      _label(canvas, goal, path.last);
    }
    canvas.restore();
  }

  void _label(Canvas canvas, String text, RebotePathCell cell) {
    final (x, y) = ReboteScenario.centerOf(cell.col, cell.row);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: FactoryPalette.plaqueText,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromCenter(
      center: Offset(x, y),
      width: painter.width + 8,
      height: painter.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(4)),
      Paint()..color = FactoryPalette.woodShadow,
    );
    painter.paint(canvas, box.topLeft + const Offset(4, 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_EditorPainter old) => true;
}
