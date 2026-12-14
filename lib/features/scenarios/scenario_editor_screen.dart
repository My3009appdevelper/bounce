import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_dropdown.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import 'package:flutter/services.dart';

import 'scenario_catalog.dart';
import 'scenario_camera_viewport.dart';
import 'scenario_definition.dart';
import 'scenario_generation.dart';
import 'scenario_ground_backdrop.dart';
import 'scenario_repository.dart';
import 'scenario_scene_view.dart';

class ScenarioEditorScreen extends StatefulWidget {
  const ScenarioEditorScreen({super.key});

  @override
  State<ScenarioEditorScreen> createState() => _ScenarioEditorScreenState();
}

class _ScenarioEditorScreenState extends State<ScenarioEditorScreen> {
  final _repository = ScenarioRepository();
  List<ScenarioDefinition> _scenarios = [];
  ScenarioDefinition? _scene;
  String? _selectedObjectId;
  bool _showGuides = true;
  bool _loading = true;
  Object? _loadError;
  StateSetter? _dialogSetState;
  final _cameraController = ScenarioCameraController();
  String? _cameraSceneId;
  Size? _cameraWorldSize;
  Size? _cameraViewportSize;
  Size? _cameraAppliedViewportSize;
  ScenarioCameraSettings? _cameraSettings;
  bool _cameraInitialized = false;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  ScenarioDefinition? get _current => _scene;
  ScenarioObject? get _selectedObject {
    final id = _selectedObjectId;
    if (id == null) return null;
    for (final object in _current?.objects ?? const <ScenarioObject>[]) {
      if (object.id == id) return object;
    }
    return null;
  }

  void _updateEditorState(VoidCallback update) {
    if (!mounted) return;
    setState(update);
    _dialogSetState?.call(() {});
  }

  @override
  void initState() {
    super.initState();
    _loadScenarios();
  }

  @override
  void dispose() {
    _cameraController.dispose();
    super.dispose();
  }

  Future<void> _loadScenarios() async {
    try {
      final scenes = await _repository.loadAvailable();
      if (!mounted) return;
      _updateEditorState(() {
        _scenarios = scenes;
        _scene = scenes.isEmpty ? null : scenes.first;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      _updateEditorState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  void _scheduleCameraReset(ScenarioDefinition scene, Size viewportSize) {
    final sameCamera =
        _cameraSceneId == scene.id &&
        _cameraWorldSize == scene.worldSize &&
        _cameraSettings?.minZoom == scene.camera.minZoom &&
        _cameraSettings?.initialZoom == scene.camera.initialZoom &&
        _cameraSettings?.maxZoom == scene.camera.maxZoom;
    if (sameCamera && _cameraViewportSize == viewportSize) {
      return;
    }
    final preserveView = _cameraInitialized && sameCamera;
    _cameraSceneId = scene.id;
    _cameraWorldSize = scene.worldSize;
    _cameraViewportSize = viewportSize;
    _cameraSettings = scene.camera;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _cameraSceneId != scene.id ||
          _cameraWorldSize != scene.worldSize ||
          _cameraViewportSize != viewportSize ||
          _cameraSettings?.minZoom != scene.camera.minZoom ||
          _cameraSettings?.initialZoom != scene.camera.initialZoom ||
          _cameraSettings?.maxZoom != scene.camera.maxZoom) {
        return;
      }
      _cameraController.configureBounds(
        worldSize: scene.worldSize,
        viewportSize: viewportSize,
      );
      final previousViewportSize = _cameraAppliedViewportSize;
      _cameraController.value = preserveView && previousViewportSize != null
          ? ScenarioCameraViewport.preserveViewportCenter(
              _cameraController,
              previousViewportSize,
              viewportSize,
              scene.worldSize,
            )
          : ScenarioCameraViewport.transformForZoom(
              scene.worldSize,
              viewportSize,
              scene.camera.initialZoom,
            );
      _cameraAppliedViewportSize = viewportSize;
      _cameraInitialized = true;
    });
  }

  void _replaceScene(ScenarioDefinition next) {
    _updateEditorState(() {
      _scene = next;
      _scenarios = [
        for (final scene in _scenarios)
          if (scene.id != next.id) scene,
        next,
      ];
    });
  }

  void _updateObject(
    String id,
    ScenarioObject Function(ScenarioObject) update,
  ) {
    final scene = _current;
    if (scene == null) return;
    _replaceScene(
      scene.copyWith(
        objects: [
          for (final object in scene.objects)
            if (object.id == id) update(object) else object,
        ],
      ),
    );
  }

  void _updateAssetConfiguration(
    ScenarioObject source,
    ScenarioObject Function(ScenarioObject) update,
  ) {
    final scene = _current;
    if (scene == null) return;
    final configured = update(source);
    final configuredCollision = configured.collision;
    _replaceScene(
      scene.copyWith(
        assetConfigurations: {
          ...scene.assetConfigurations,
          source.assetId: ScenarioAssetConfiguration.fromObject(configured),
        },
        objects: [
          for (final object in scene.objects)
            if (object.assetId != source.assetId)
              object
            else
              object.copyWith(
                scale: configured.scale,
                anchorX: configured.anchorX,
                anchorY: configured.anchorY,
                depthMode: configured.depthMode,
                depthOffset: configured.depthOffset,
                collision: configuredCollision == null
                    ? null
                    : ScenarioRect(
                        object.x + configuredCollision.x - configured.x,
                        object.y + configuredCollision.y - configured.y,
                        configuredCollision.width,
                        configuredCollision.height,
                      ),
                clearCollision: configuredCollision == null,
                blocksMovement: configured.blocksMovement,
                variantAssetIds: configured.variantAssetIds,
                positionJitter: configured.positionJitter,
              ),
        ],
      ),
    );
  }

  ScenarioObject? _firstObjectForAsset(
    ScenarioDefinition scene,
    String assetId,
  ) {
    for (final object in scene.objects) {
      if (object.assetId == assetId) return object;
    }
    return null;
  }

  void _addObject(ScenarioAssetDefinition asset) {
    final scene = _current;
    if (scene == null) return;
    var index = 1;
    var id = '${asset.id}_$index';
    while (scene.objects.any((object) => object.id == id)) {
      id = '${asset.id}_${++index}';
    }
    final template = _firstObjectForAsset(scene, asset.id);
    final configuration =
        scene.assetConfigurations[asset.id] ??
        (template == null
            ? null
            : ScenarioAssetConfiguration.fromObject(template));
    const x = .5;
    const y = .72;
    final blocks = configuration?.blocksMovement ?? asset.blocksMovement;
    final collision = configuration == null
        ? (blocks ? const ScenarioRect(.48, .66, .04, .08) : null)
        : configuration.collisionAt(x, y);
    final object = ScenarioObject(
      id: id,
      assetId: asset.id,
      x: x,
      y: y,
      scale:
          configuration?.scale ??
          (asset.objectKind == ScenarioObjectKind.building ? .8 : 1),
      anchorX: configuration?.anchorX ?? .5,
      anchorY: configuration?.anchorY ?? 1,
      kind: configuration?.kind ?? asset.objectKind,
      depthMode: configuration?.depthMode ?? ScenarioDepthMode.ySorted,
      depthOffset: configuration?.depthOffset ?? 0,
      collision: collision,
      blocksMovement: blocks,
      variantAssetIds: configuration?.variantAssetIds ?? const [],
      positionJitter: configuration?.positionJitter ?? 0,
    );
    _replaceScene(
      scene.copyWith(
        objects: [...scene.objects, object],
        assetConfigurations: {
          ...scene.assetConfigurations,
          asset.id: ScenarioAssetConfiguration.fromObject(object),
        },
      ),
    );
    _updateEditorState(() => _selectedObjectId = id);
  }

  void _duplicateSelectedObject() {
    final scene = _current;
    final object = _selectedObject;
    if (scene == null || object == null) return;
    var suffix = 2;
    var id = '${object.id}_copy';
    while (scene.objects.any((item) => item.id == id)) {
      id = '${object.id}_copy${suffix++}';
    }
    final x = (object.x + .06).clamp(.02, .98).toDouble();
    final y = (object.y + .025).clamp(.02, .98).toDouble();
    final dx = x - object.x;
    final dy = y - object.y;
    final copy = object.copyWith(
      id: id,
      x: x,
      y: y,
      collision: object.collision == null
          ? null
          : ScenarioRect(
              object.collision!.x + dx,
              object.collision!.y + dy,
              object.collision!.width,
              object.collision!.height,
            ),
    );
    _replaceScene(scene.copyWith(objects: [...scene.objects, copy]));
    _updateEditorState(() => _selectedObjectId = id);
  }

  void _deleteSelectedObject() {
    final scene = _current;
    final selectedId = _selectedObjectId;
    if (scene == null || selectedId == null) return;
    _replaceScene(
      scene.copyWith(
        objects: scene.objects
            .where((object) => object.id != selectedId)
            .toList(growable: false),
      ),
    );
    _updateEditorState(() => _selectedObjectId = null);
  }

  Widget _dialogScrollbar(ScrollController controller, Widget child) =>
      Scrollbar(
        controller: controller,
        thumbVisibility: true,
        trackVisibility: true,
        interactive: true,
        scrollbarOrientation: ScrollbarOrientation.right,
        thickness: 6,
        radius: const Radius.circular(8),
        child: child,
      );

  Future<void> _openConstructorDialog() async {
    if (_current == null) return;
    final screenSize = MediaQuery.sizeOf(context);
    final dialogHeight = math.min(760.0, screenSize.height - 48).toDouble();
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => BounceDialog(
          maxWidth: 720,
          maxHeight: dialogHeight,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: math.min(720.0, screenSize.width - 32).toDouble(),
            height: dialogHeight,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: WoodPlaqueTitle(
                          size: WoodPlaqueSize.large,
                          child: Text(
                            _spanish ? 'Constructor' : 'Builder',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      WoodPlaqueButton(
                        tooltip: _spanish ? 'Cerrar' : 'Close',
                        onPressed: () => Navigator.pop(dialogContext),
                        size: WoodPlaqueSize.medium,
                        square: true,
                        child: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _dialogScrollbar(
                    scrollController,
                    ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      children: [
                        for (final category in scenarioObjectCategories)
                          _objectCategorySection(category, dialogContext),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      scrollController.dispose();
    }
  }

  Widget _objectCategorySection(
    ScenarioObjectCategory category,
    BuildContext dialogContext,
  ) {
    final assets = category.assetIds
        .map(scenarioAssetById)
        .whereType<ScenarioAssetDefinition>()
        .toList(growable: false);
    if (assets.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.name(_spanish),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final group in _constructorAssetGroups(category, assets)) ...[
            Text(
              _spanish ? group.nameEs : group.nameEn,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: WoodPlaqueSize.medium.squareSide,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: group.assets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final asset = group.assets[index];
                  return WoodPlaqueButton(
                    tooltip: asset.name(_spanish),
                    onPressed: () {
                      _addObject(asset);
                      Navigator.pop(dialogContext);
                    },
                    size: WoodPlaqueSize.medium,
                    square: true,
                    child: _assetThumbnail(asset),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  List<({String nameEs, String nameEn, List<ScenarioAssetDefinition> assets})>
  _constructorAssetGroups(
    ScenarioObjectCategory category,
    List<ScenarioAssetDefinition> assets,
  ) {
    List<ScenarioAssetDefinition> withPrefix(String prefix) => assets
        .where(
          (asset) => asset.id == prefix || asset.id.startsWith('${prefix}_'),
        )
        .toList(growable: false);

    List<({String nameEs, String nameEn, String prefix})> groups;
    switch (category.id) {
      case 'trees':
        groups = [
          (nameEs: 'Sakura', nameEn: 'Sakura', prefix: 'sakura'),
          (nameEs: 'Pinos', nameEn: 'Pines', prefix: 'pine_tree'),
          (nameEs: 'Sauces', nameEn: 'Willows', prefix: 'weeping_willow'),
          (nameEs: 'Manzanos', nameEn: 'Apple trees', prefix: 'apple_tree'),
          (nameEs: 'Abedules', nameEn: 'Birch trees', prefix: 'birch_tree'),
          (nameEs: 'Robles', nameEn: 'Oak trees', prefix: 'oak_tree'),
        ];
      case 'lanterns':
        groups = [
          (nameEs: 'Pequeños', nameEn: 'Small', prefix: 'lantern_small'),
          (nameEs: 'Medianos', nameEn: 'Medium', prefix: 'lantern_medium'),
        ];
      case 'rocks':
        groups = [
          (nameEs: 'Pequeñas', nameEn: 'Small', prefix: 'rock_small'),
          (nameEs: 'Medianas', nameEn: 'Medium', prefix: 'rock_medium'),
        ];
      default:
        return [
          (
            nameEs: category.name(true),
            nameEn: category.name(false),
            assets: assets,
          ),
        ];
    }

    return [
      for (final group in groups)
        if (withPrefix(group.prefix).isNotEmpty)
          (
            nameEs: group.nameEs,
            nameEn: group.nameEn,
            assets: withPrefix(group.prefix),
          ),
    ];
  }

  void _onCanvasTap(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final object = _hitObject(position, scene);
    _updateEditorState(() => _selectedObjectId = object?.id);
  }

  void _onCanvasLongPress(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final object = _hitObject(position, scene);
    if (object == null) return;
    _updateEditorState(() => _selectedObjectId = object.id);
    _openAssetSettingsDialog(object.assetId);
  }

  void _onCanvasDrag(Offset position) {
    final scene = _current;
    if (scene == null) return;
    final x = (position.dx / scene.worldSize.width).clamp(0.01, .99).toDouble();
    final y = (position.dy / scene.worldSize.height)
        .clamp(0.01, .99)
        .toDouble();
    final selectedObjectId = _selectedObjectId;
    if (selectedObjectId == null) return;
    _updateObject(selectedObjectId, (object) {
      final dx = x - object.x;
      final dy = y - object.y;
      final collision = object.collision;
      return object.copyWith(
        x: x,
        y: y,
        collision: collision == null
            ? null
            : ScenarioRect(
                collision.x + dx,
                collision.y + dy,
                collision.width,
                collision.height,
              ),
      );
    });
  }

  ScenarioObject? _hitObject(Offset point, ScenarioDefinition scene) {
    for (final object in scene.objects.reversed) {
      final asset = scenarioAssetById(object.assetId);
      if (asset == null) continue;
      final height = asset.logicalHeight * object.scale;
      final width = height;
      final rect = Rect.fromLTWH(
        object.x * scene.worldSize.width - width * object.anchorX,
        object.y * scene.worldSize.height - height * object.anchorY,
        width,
        height,
      );
      if (rect.inflate(6).contains(point)) return object;
    }
    return null;
  }

  Future<void> _save() async {
    final scene = _current;
    if (scene == null) return;
    final issues = [
      ...ScenarioValidator.validate(scene),
      ...await _repository.validateResources(scene),
    ];
    if (issues.isNotEmpty) {
      _showMessage(issues.first.message(_spanish));
      return;
    }
    try {
      await _repository.save(scene);
      if (!mounted) return;
      _showMessage(
        _spanish ? 'Escenario guardado localmente.' : 'Scenario saved locally.',
      );
    } catch (error) {
      _showMessage(
        '${_spanish ? 'No se pudo guardar' : 'Could not save'}: $error',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _duplicateScenario() async {
    final scene = _current;
    if (scene == null) return;
    var suffix = 2;
    var id = '${scene.id}_copy';
    while (_scenarios.any((candidate) => candidate.id == id)) {
      id = '${scene.id}_copy${suffix++}';
    }
    _replaceScene(
      scene.copyWith(
        id: id,
        name: '${scene.name} ${_spanish ? 'copia' : 'copy'}',
      ),
    );
    await _save();
  }

  void _newScenario() {
    final scene = _current;
    if (scene == null) return;
    var suffix = 1;
    var id = 'sakura_escenario_nuevo';
    while (_scenarios.any((candidate) => candidate.id == id)) {
      id = 'sakura_escenario_nuevo_${suffix++}';
    }
    _replaceScene(
      scene.copyWith(
        id: id,
        name: _spanish ? 'Nuevo escenario Sakura' : 'New Sakura scenario',
        objects: const [],
        variantsEnabled: false,
      ),
    );
    _updateEditorState(() => _selectedObjectId = null);
  }

  Future<void> _export() async {
    final scene = _current;
    if (scene == null) return;
    const encoder = JsonEncoder.withIndent('  ');
    final contents = encoder.convert(scene.toJson());
    await showDialog<void>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: WoodPlaqueTitle(
          size: WoodPlaqueSize.large,
          child: Text(
            _spanish ? 'Exportar escenario JSON' : 'Export scenario JSON',
            textAlign: TextAlign.center,
          ),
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
              if (context.mounted) Navigator.pop(context);
              _showMessage(_spanish ? 'JSON copiado.' : 'JSON copied.');
            },
            icon: Icons.copy,
            label: _spanish ? 'Copiar' : 'Copy',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context),
            label: _spanish ? 'Cerrar' : 'Close',
          ),
        ],
      ),
    );
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (context) => BounceAlertDialog(
        title: WoodPlaqueTitle(
          size: WoodPlaqueSize.large,
          child: Text(
            _spanish ? 'Importar escenario' : 'Import scenario',
            textAlign: TextAlign.center,
          ),
        ),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: controller,
            minLines: 8,
            maxLines: 16,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: _spanish
                  ? 'Pega aquí la definición JSON'
                  : 'Paste the JSON definition here',
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          WoodPlaqueDialogButton(
            onPressed: () async {
              final data = await Clipboard.getData('text/plain');
              controller.text = data?.text ?? '';
            },
            icon: Icons.content_paste,
            label: _spanish ? 'Pegar' : 'Paste',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context),
            label: _spanish ? 'Cancelar' : 'Cancel',
          ),
          WoodPlaqueDialogButton(
            onPressed: () => Navigator.pop(context, controller.text),
            label: _spanish ? 'Importar' : 'Import',
          ),
        ],
      ),
    );
    controller.dispose();
    if (input == null) return;
    try {
      final scene = await _repository.importJson(input);
      _replaceScene(scene);
      _showMessage(
        _spanish
            ? 'Definición importada; guarda para conservarla.'
            : 'Definition imported; save to keep it.',
      );
    } catch (error) {
      _showMessage('${_spanish ? 'JSON no válido' : 'Invalid JSON'}: $error');
    }
  }

  Future<void> _openSceneSettingsDialog() async {
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _dialogSetState = setDialogState;
            final scene = _current;
            if (scene == null) return const SizedBox.shrink();
            final screenSize = MediaQuery.sizeOf(context);
            return BounceDialog(
              maxWidth: 720,
              maxHeight: screenSize.height - 48,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: math.min(820.0, screenSize.height - 48).toDouble(),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: WoodPlaqueTitle(
                              size: WoodPlaqueSize.large,
                              child: Text(
                                _spanish
                                    ? 'Configuración del escenario'
                                    : 'Scenario settings',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ),
                          WoodPlaqueButton(
                            tooltip: _spanish ? 'Cerrar' : 'Close',
                            onPressed: () => Navigator.pop(dialogContext),
                            size: WoodPlaqueSize.medium,
                            square: true,
                            child: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _editorToolbar(),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _spanish
                              ? 'Ajusta el nombre, terreno y comportamiento general del escenario.'
                              : 'Adjust the scenario name, terrain and general behavior.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: _dialogScrollbar(
                        scrollController,
                        _controlsPane(scene, scrollController),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = null;
      scrollController.dispose();
    }
  }

  Future<void> _openAssetSettingsDialog(String assetId) async {
    final scrollController = ScrollController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            _dialogSetState = setDialogState;
            final scene = _current;
            final object = scene == null
                ? null
                : _firstObjectForAsset(scene, assetId);
            if (scene == null || object == null) {
              return const SizedBox.shrink();
            }
            final asset = scenarioAssetById(assetId);
            final screenSize = MediaQuery.sizeOf(context);
            final dialogHeight = math
                .min(820.0, screenSize.height - 48)
                .toDouble();
            final previewHeight = math
                .min(400.0, math.max(280.0, dialogHeight * .48))
                .toDouble();
            return BounceDialog(
              maxWidth: 720,
              maxHeight: dialogHeight,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              padding: EdgeInsets.zero,
              child: SizedBox(
                width: math.min(720.0, screenSize.width - 32).toDouble(),
                height: dialogHeight,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: Text(
                        asset?.name(_spanish) ?? assetId,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SizedBox(
                        height: previewHeight,
                        width: double.infinity,
                        child: _assetScenePreview(scene, object),
                      ),
                    ),
                    const Divider(height: 20),
                    Expanded(
                      child: _dialogScrollbar(
                        scrollController,
                        ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                          children: _assetConfigurationControls(scene, object),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
                        child: WoodPlaqueDialogButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          label: _spanish ? 'Cerrar' : 'Close',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _dialogSetState = null;
      scrollController.dispose();
    }
  }

  Widget _assetScenePreview(ScenarioDefinition scene, ScenarioObject object) {
    final offsetX = .5 - object.x;
    final offsetY = .5 - object.y;
    final collision = object.collision;
    final previewObject = object.copyWith(
      x: .5,
      y: .5,
      collision: collision == null
          ? null
          : ScenarioRect(
              collision.x + offsetX,
              collision.y + offsetY,
              collision.width,
              collision.height,
            ),
    );
    final previewScene = scene.copyWith(objects: [previewObject]);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ScenarioSceneView(
        key: ValueKey('asset-preview:${scene.id}:${object.id}'),
        definition: previewScene,
        pets: const [],
        totalPetCount: 0,
        maxRenderedPets: 0,
        active: false,
        showEditorGuides: true,
        selectedObjectId: previewObject.id,
        simulate: false,
        useVariants: false,
        fillViewport: true,
        previewObjectId: previewObject.id,
        previewZoom: 3,
      ),
    );
  }

  Widget _editorToolbar() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      _woodSquareButton(
        tooltip: _spanish ? 'Duplicar escenario' : 'Duplicate scenario',
        onPressed: _duplicateScenario,
        icon: Icons.copy_all_outlined,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Importar JSON' : 'Import JSON',
        onPressed: _import,
        icon: Icons.file_open_outlined,
      ),
      _woodSquareButton(
        tooltip: _spanish ? 'Exportar escenario JSON' : 'Export scenario JSON',
        onPressed: _export,
        icon: Icons.ios_share_rounded,
      ),
      _woodSquareButton(
        tooltip: _spanish
            ? (_showGuides ? 'Ocultar guías' : 'Mostrar guías')
            : (_showGuides ? 'Hide guides' : 'Show guides'),
        onPressed: () => _updateEditorState(() => _showGuides = !_showGuides),
        icon: Icons.grid_4x4_rounded,
        iconColor: _showGuides ? Theme.of(context).colorScheme.primary : null,
      ),
    ],
  );

  Widget _woodSquareButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    Color? iconColor,
  }) => SizedBox.square(
    dimension: WoodPlaqueSize.medium.squareSide,
    child: WoodPlaqueButton(
      tooltip: tooltip,
      onPressed: onPressed,
      size: WoodPlaqueSize.medium,
      square: true,
      child: Icon(icon, color: iconColor ?? factoryPlaqueText, size: 22),
    ),
  );

  Widget _scenarioSelector(ScenarioDefinition? scene) {
    final currentId =
        scene != null && _scenarios.any((item) => item.id == scene.id)
        ? scene.id
        : null;
    return WoodPlaqueDropdown<String>(
      value: currentId,
      hint: _spanish ? 'Escenario' : 'Scenario',
      enabled: !_loading,
      options: [
        for (final item in _scenarios)
          WoodPlaqueDropdownOption<String>(value: item.id, label: item.name),
      ],
      onChanged: (id) {
        for (final candidate in _scenarios) {
          if (candidate.id == id) _replaceScene(candidate);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scene = _current;
    return FactoryGrass(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: factoryPlaqueText,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          leadingWidth: 56,
          leading: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: WoodPlaqueButton(
              tooltip: _spanish ? 'Regresar' : 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              size: WoodPlaqueSize.medium,
              square: true,
              child: const Icon(Icons.arrow_back_rounded),
            ),
          ),
          titleSpacing: 0,
          title: scene == null
              ? Text(_spanish ? 'Editor de escenarios' : 'Scenario editor')
              : _scenarioSelector(scene),
          actions: [
            _woodSquareButton(
              tooltip: _spanish ? 'Constructor' : 'Builder',
              onPressed: scene == null ? null : _openConstructorDialog,
              icon: Icons.construction_rounded,
            ),
            _woodSquareButton(
              tooltip: _spanish
                  ? 'Guardar en el dispositivo'
                  : 'Save on device',
              onPressed: scene == null ? null : _save,
              icon: Icons.save_outlined,
            ),
            _woodSquareButton(
              tooltip: _spanish
                  ? 'Configuración del escenario'
                  : 'Scenario settings',
              onPressed: scene == null ? null : _openSceneSettingsDialog,
              icon: Icons.settings_rounded,
            ),
            _woodSquareButton(
              tooltip: _spanish ? 'Crear escenario' : 'Create scenario',
              onPressed: _loading || scene == null ? null : _newScenario,
              icon: Icons.add_rounded,
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? Center(child: Text('$_loadError'))
            : scene == null
            ? Center(
                child: Text(
                  _spanish
                      ? 'No hay escenarios disponibles.'
                      : 'No scenarios available.',
                ),
              )
            : _previewPane(scene),
      ),
    );
  }

  Widget _previewPane(ScenarioDefinition scene) => LayoutBuilder(
    builder: (context, constraints) {
      final viewportSize = constraints.biggest;
      if (!viewportSize.width.isFinite ||
          !viewportSize.height.isFinite ||
          viewportSize.isEmpty) {
        return const SizedBox.expand();
      }
      _scheduleCameraReset(scene, viewportSize);
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ScenarioGroundBackdrop(
              assetPath: scene.groundAsset,
              backgroundColor: scenarioColor(scene.backgroundColor),
              camera: _cameraController,
            ),
          ),
          InteractiveViewer(
            key: ValueKey('scenario-editor-camera-${scene.id}'),
            transformationController: _cameraController,
            minScale: scene.camera.minZoom,
            maxScale: scene.camera.maxZoom,
            boundaryMargin: ScenarioCameraViewport.boundaryMarginForMinimumZoom(
              scene.worldSize,
              viewportSize,
              scene.camera.minZoom,
            ),
            panEnabled: _selectedObjectId == null,
            scaleEnabled: true,
            constrained: false,
            clipBehavior: Clip.hardEdge,
            onInteractionUpdate: (details) {
              if (_selectedObjectId != null && details.pointerCount == 1) {
                _onCanvasDrag(
                  _cameraController.toScene(details.localFocalPoint),
                );
              }
            },
            child: SizedBox(
              width: scene.worldSize.width,
              height: scene.worldSize.height,
              child: ScenarioSceneView(
                key: ValueKey('${scene.id}:${scene.seed}'),
                definition: scene,
                pets: const [],
                totalPetCount: 0,
                maxRenderedPets: 0,
                active: true,
                simulate: false,
                useVariants: true,
                showEditorGuides: _showGuides,
                selectedObjectId: _selectedObjectId,
                onDuplicateSelected: _duplicateSelectedObject,
                onDeleteSelected: _deleteSelectedObject,
                onCanvasTap: _onCanvasTap,
                onCanvasLongPress: _onCanvasLongPress,
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _environmentSelector(ScenarioDefinition scene) {
    if (scenarioEnvironments.isEmpty) {
      return Text(
        _spanish
            ? 'No hay entornos disponibles.'
            : 'No environments available.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _spanish ? 'Entorno' : 'Environment',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: WoodPlaqueSize.mega.squareSide + 28,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: scenarioEnvironments.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final environment = scenarioEnvironments[index];
              final selected = environment.groundAsset == scene.groundAsset;
              return SizedBox(
                width: WoodPlaqueSize.mega.squareSide,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    WoodPlaqueButton(
                      tooltip:
                          '${environment.name(_spanish)} · ${environment.groundAsset.split('/').last}',
                      onPressed: () => _replaceScene(
                        scene.copyWith(groundAsset: environment.groundAsset),
                      ),
                      size: WoodPlaqueSize.mega,
                      square: true,
                      child: SizedBox.square(
                        dimension: 132,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Image.asset(
                                environment.groundAsset,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.none,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                            if (selected)
                              const Positioned(
                                top: 2,
                                right: 2,
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      environment.name(_spanish),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _controlsPane(
    ScenarioDefinition scene,
    ScrollController scrollController,
  ) => ListView(
    controller: scrollController,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    children: [
      TextFormField(
        key: ValueKey('scenario-name-${scene.id}'),
        initialValue: scene.name,
        decoration: InputDecoration(
          labelText: _spanish ? 'Nombre del escenario' : 'Scenario name',
          prefixIcon: const Icon(Icons.landscape_outlined),
        ),
        onChanged: (name) => _replaceScene(scene.copyWith(name: name)),
      ),
      const SizedBox(height: 10),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.tag_rounded),
        title: Text(_spanish ? 'Identificador' : 'ID'),
        subtitle: SelectableText(scene.id),
      ),
      const Divider(height: 28),
      Text(
        _spanish ? 'Mundo y cámara' : 'World and camera',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: Text(
          _spanish
              ? 'Define el tamaño del terreno y el rango de zoom de esta escena.'
              : 'Set this scene’s terrain size and zoom range.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      Row(
        children: [
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-world-width'),
              label: _spanish ? 'Ancho del mundo' : 'World width',
              value: scene.worldSize.width,
              min: 1,
              max: 10000,
              integer: true,
              onChanged: (width) => _replaceScene(
                scene.copyWith(worldSize: Size(width, scene.worldSize.height)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-world-height'),
              label: _spanish ? 'Alto del mundo' : 'World height',
              value: scene.worldSize.height,
              min: 1,
              max: 10000,
              integer: true,
              onChanged: (height) => _replaceScene(
                scene.copyWith(worldSize: Size(scene.worldSize.width, height)),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-min-zoom'),
              label: _spanish ? 'Zoom mínimo' : 'Minimum zoom',
              value: scene.camera.minZoom,
              min: scenarioMinimumCameraZoom,
              max: scene.camera.initialZoom,
              onChanged: (minZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: minZoom,
                    initialZoom: scene.camera.initialZoom,
                    maxZoom: scene.camera.maxZoom,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-initial-zoom'),
              label: _spanish ? 'Zoom inicial' : 'Initial zoom',
              value: scene.camera.initialZoom,
              min: scene.camera.minZoom,
              max: scene.camera.maxZoom,
              onChanged: (initialZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: scene.camera.minZoom,
                    initialZoom: initialZoom,
                    maxZoom: scene.camera.maxZoom,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _EditableSceneNumber(
              key: const ValueKey('scene-camera-max-zoom'),
              label: _spanish ? 'Zoom máximo' : 'Maximum zoom',
              value: scene.camera.maxZoom,
              min: scene.camera.initialZoom,
              max: scenarioMaximumCameraZoom,
              onChanged: (maxZoom) => _replaceScene(
                scene.copyWith(
                  camera: ScenarioCameraSettings(
                    minZoom: scene.camera.minZoom,
                    initialZoom: scene.camera.initialZoom,
                    maxZoom: maxZoom,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const Divider(height: 28),
      _environmentSelector(scene),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          _spanish
              ? 'Variar sprites y posiciones'
              : 'Vary sprites and positions',
        ),
        subtitle: Text(
          _spanish
              ? 'Usa las variantes y el pequeño desplazamiento configurado en cada objeto.'
              : 'Use each object’s configured variants and small position shifts.',
        ),
        value: scene.variantsEnabled,
        onChanged: (enabled) =>
            _replaceScene(scene.copyWith(variantsEnabled: enabled)),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(_spanish ? 'Semilla base' : 'Base seed'),
        subtitle: Text(
          _spanish
              ? 'Se conserva en el escenario; cada visita a la construcción usa una semilla temporal.'
              : 'Saved with the scene; each visit to the construction uses a temporary seed.',
        ),
        trailing: Text(
          '${scene.seed}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    ],
  );

  List<Widget> _assetConfigurationControls(
    ScenarioDefinition scene,
    ScenarioObject selected,
  ) {
    void update(ScenarioObject Function(ScenarioObject) change) =>
        _updateAssetConfiguration(selected, change);

    final collision = selected.collision;
    final collisionXRange = collision == null
        ? (min: 0.0, max: 0.0)
        : _collisionOffsetRange(
            scene,
            selected.assetId,
            horizontal: true,
            extent: collision.width,
          );
    final collisionYRange = collision == null
        ? (min: 0.0, max: 0.0)
        : _collisionOffsetRange(
            scene,
            selected.assetId,
            horizontal: false,
            extent: collision.height,
          );
    final depthOffsetMin = math
        .max(
          -.2,
          -selected.y *
              scene.worldSize.height /
              scenarioDefaultWorldSize.height,
        )
        .toDouble();
    final depthOffsetMax = math
        .min(
          .2,
          (1 - selected.y) *
              scene.worldSize.height /
              scenarioDefaultWorldSize.height,
        )
        .toDouble();
    final buildableAssetIds = <String>{};
    for (final category in scenarioObjectCategories) {
      final assets = category.assetIds
          .map(scenarioAssetById)
          .whereType<ScenarioAssetDefinition>()
          .toList(growable: false);
      for (final group in _constructorAssetGroups(category, assets)) {
        buildableAssetIds.addAll(group.assets.map((asset) => asset.id));
      }
    }
    final variantPlaqueSide = WoodPlaqueSize.medium.squareSide;

    return [
      Text(
        _spanish ? 'Apariencia y posición' : 'Appearance and placement',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _slider(
              label: _spanish ? 'Tamaño del recurso' : 'Asset size',
              value: selected.scale.clamp(.3, 1.5).toDouble(),
              min: .3,
              max: 1.5,
              onChanged: (value) =>
                  update((object) => object.copyWith(scale: value)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: DropdownButtonFormField<ScenarioDepthMode>(
              initialValue: selected.depthMode,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _spanish ? 'Orden visual' : 'Layer order',
              ),
              items: [
                DropdownMenuItem(
                  value: ScenarioDepthMode.ySorted,
                  child: Text(
                    _spanish ? 'Automático por altura' : 'Automatic by height',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: ScenarioDepthMode.behind,
                  child: Text(
                    _spanish ? 'Detrás' : 'Behind',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: ScenarioDepthMode.inFront,
                  child: Text(
                    _spanish ? 'Delante' : 'In front',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  update((object) => object.copyWith(depthMode: value));
                }
              },
            ),
          ),
        ],
      ),
      if (selected.depthMode == ScenarioDepthMode.ySorted) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Text(
            _spanish
                ? 'El punto azul define la altura de orden visual del recurso.'
                : 'The blue point defines the resource’s visual sorting height.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        _slider(
          label: _spanish
              ? 'Ajuste vertical del punto de orden'
              : 'Depth point vertical adjustment',
          value: selected.depthOffset
              .clamp(depthOffsetMin, depthOffsetMax)
              .toDouble(),
          min: depthOffsetMin,
          max: depthOffsetMax,
          onChanged: (value) =>
              update((object) => object.copyWith(depthOffset: value)),
        ),
      ],
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _slider(
              label: _spanish
                  ? 'Punto de apoyo horizontal'
                  : 'Horizontal anchor',
              value: selected.anchorX.clamp(0, 1).toDouble(),
              min: 0,
              max: 1,
              onChanged: (value) =>
                  update((object) => object.copyWith(anchorX: value)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _slider(
              label: _spanish ? 'Punto de apoyo vertical' : 'Vertical anchor',
              value: selected.anchorY.clamp(0, 1).toDouble(),
              min: 0,
              max: 1,
              onChanged: (value) =>
                  update((object) => object.copyWith(anchorY: value)),
            ),
          ),
        ],
      ),
      const Divider(height: 28),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(_spanish ? 'Colisión' : 'Collision'),
        subtitle: Text(
          _spanish
              ? 'Actívala para bloquear el paso y evitar que los recursos se superpongan.'
              : 'Turn on to block passage and keep resources from overlapping.',
        ),
        value: selected.blocksMovement && collision != null,
        onChanged: (enabled) => update(
          (object) => enabled
              ? object.copyWith(
                  blocksMovement: true,
                  collision:
                      object.collision ??
                      ScenarioRect(object.x - .025, object.y - .08, .05, .08),
                )
              : object.copyWith(blocksMovement: false),
        ),
      ),
      if (collision != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            _spanish
                ? 'Ajusta el área invisible que bloquea el paso.'
                : 'Adjust the invisible area that blocks movement.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _slider(
                label: _spanish ? 'Ancho del área' : 'Area width',
                value: collision.width.clamp(.01, .25).toDouble(),
                min: .01,
                max: .25,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.collision!.y,
                      value,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _slider(
                label: _spanish ? 'Alto del área' : 'Area height',
                value: collision.height.clamp(.01, .25).toDouble(),
                min: .01,
                max: .25,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.collision!.y,
                      object.collision!.width,
                      value,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _slider(
                label: _spanish ? 'Mover horizontal' : 'Move horizontally',
                value: (collision.x - selected.x)
                    .clamp(collisionXRange.min, collisionXRange.max)
                    .toDouble(),
                min: collisionXRange.min,
                max: collisionXRange.max,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.x + value,
                      object.collision!.y,
                      object.collision!.width,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _slider(
                label: _spanish ? 'Mover vertical' : 'Move vertically',
                value: (collision.y - selected.y)
                    .clamp(collisionYRange.min, collisionYRange.max)
                    .toDouble(),
                min: collisionYRange.min,
                max: collisionYRange.max,
                onChanged: (value) => update(
                  (object) => object.copyWith(
                    collision: ScenarioRect(
                      object.collision!.x,
                      object.y + value,
                      object.collision!.width,
                      object.collision!.height,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      if (buildableAssetIds.isNotEmpty) ...[
        const Divider(height: 28),
        Text(
          _spanish ? 'Variantes gráficas' : 'Graphic variants',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            _spanish
                ? 'Cada variante usa la configuración propia de su recurso.'
                : 'Each variant uses its own resource configuration.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.start,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final assetId in buildableAssetIds)
              if (assetId != selected.assetId)
                Builder(
                  builder: (context) {
                    final variant = scenarioAssetById(assetId)!;
                    final isSelected = selected.variantAssetIds.contains(
                      assetId,
                    );
                    return SizedBox.square(
                      dimension: variantPlaqueSide,
                      child: Semantics(
                        selected: isSelected,
                        child: WoodPlaqueButton(
                          size: WoodPlaqueSize.medium,
                          square: true,
                          tooltip: variant.name(_spanish),
                          onPressed: () {
                            final variants = [...selected.variantAssetIds];
                            if (isSelected) {
                              variants.remove(assetId);
                            } else {
                              variants.add(assetId);
                            }
                            update(
                              (object) =>
                                  object.copyWith(variantAssetIds: variants),
                            );
                          },
                          child: SizedBox(
                            width: variantPlaqueSide,
                            height: variantPlaqueSide,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                _assetThumbnail(variant),
                                if (isSelected)
                                  const Positioned(
                                    right: 0,
                                    top: 0,
                                    child: Icon(
                                      Icons.check_circle,
                                      size: 15,
                                      color: Color(0xFF47D17B),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          ],
        ),
        _slider(
          label: _spanish ? 'Variación de posición' : 'Position variation',
          value: selected.positionJitter.clamp(0, .08).toDouble(),
          min: 0,
          max: .08,
          onChanged: (value) =>
              update((object) => object.copyWith(positionJitter: value)),
        ),
      ],
    ];
  }

  ({double min, double max}) _collisionOffsetRange(
    ScenarioDefinition scene,
    String assetId, {
    required bool horizontal,
    required double extent,
  }) {
    final designExtent = horizontal
        ? scenarioDefaultWorldSize.width
        : scenarioDefaultWorldSize.height;
    final worldExtent = horizontal
        ? scene.worldSize.width
        : scene.worldSize.height;
    var minimum = double.negativeInfinity;
    var maximum = double.infinity;
    for (final object in scene.objects.where(
      (item) => item.assetId == assetId,
    )) {
      final position = horizontal ? object.x : object.y;
      final positionInWorld = position * worldExtent;
      minimum = math.max(minimum, -positionInWorld / designExtent).toDouble();
      maximum = math
          .min(
            maximum,
            (worldExtent - positionInWorld - extent * designExtent) /
                designExtent,
          )
          .toDouble();
    }
    if (minimum > maximum) return (min: 0, max: 0);
    return (min: minimum, max: maximum);
  }

  Widget _assetThumbnail(ScenarioAssetDefinition asset) {
    if (asset.path case final path?) {
      return Image.asset(
        path,
        width: 48,
        height: 48,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (context, error, stackTrace) =>
            const Icon(Icons.broken_image_outlined),
      );
    }

    final fallbackIcon = switch (asset.kind) {
      ScenarioAssetKind.flowerMarker => Icons.local_florist_outlined,
      ScenarioAssetKind.stoneMarker => Icons.landscape_outlined,
      _ =>
        asset.objectKind == ScenarioObjectKind.building
            ? Icons.home_work_outlined
            : Icons.park_outlined,
    };
    return SizedBox(width: 48, height: 48, child: Icon(fallbackIcon));
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) => Column(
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
            spanish: _spanish,
            onChanged: onChanged,
          ),
        ],
      ),
      Slider(
        value: value.clamp(min, max).toDouble(),
        min: min,
        max: max,
        onChanged: onChanged,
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

class _EditableSceneNumber extends StatefulWidget {
  const _EditableSceneNumber({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.integer = false,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool integer;
  final ValueChanged<double> onChanged;

  @override
  State<_EditableSceneNumber> createState() => _EditableSceneNumberState();
}

class _EditableSceneNumberState extends State<_EditableSceneNumber> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  double? _pendingValue;

  String _format(double value) =>
      widget.integer ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _EditableSceneNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (_pendingValue == widget.value) _pendingValue = null;
      if (!_focusNode.hasFocus) _controller.text = _format(widget.value);
    }
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    final isInteger =
        !widget.integer || parsed != null && parsed == parsed.roundToDouble();
    final isValid =
        parsed != null &&
        parsed.isFinite &&
        parsed >= widget.min &&
        parsed <= widget.max &&
        isInteger;
    if (!isValid) {
      _pendingValue = null;
      _controller.text = _format(widget.value);
      return;
    }

    final nextValue = widget.integer ? parsed.roundToDouble() : parsed;
    _controller.text = _format(nextValue);
    if (nextValue == widget.value || nextValue == _pendingValue) return;
    _pendingValue = nextValue;
    widget.onChanged(nextValue);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focusNode,
    textAlign: TextAlign.center,
    textInputAction: TextInputAction.done,
    keyboardType: TextInputType.numberWithOptions(decimal: !widget.integer),
    inputFormatters: [
      if (widget.integer)
        FilteringTextInputFormatter.digitsOnly
      else
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
    ],
    style: Theme.of(context).textTheme.bodyMedium,
    decoration: InputDecoration(
      labelText: widget.label,
      isDense: true,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    ),
    onEditingComplete: () {
      _commit();
      _focusNode.unfocus();
    },
  );
}
