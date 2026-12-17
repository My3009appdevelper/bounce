import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'community_artwork_scenario_map.dart';
import '../home/domain/home_territory.dart';
import 'scenario_catalog.dart';
import 'scenario_asset_configuration_repository.dart';
import 'scenario_definition.dart';
import 'scenario_generation.dart';
import 'scenario_repository.dart';

/// Stores the player's three fixed home layouts alongside the active save
/// profile, keeping laboratory and normal layouts separate.
class HomeLayoutRepository {
  HomeLayoutRepository(this.profileDirectory);

  static const layoutCount = 3;
  static const _layoutIds = ['home_layout_1', 'home_layout_2', 'home_layout_3'];
  static const _camera = ScenarioCameraSettings(
    minZoom: .5,
    initialZoom: 1,
    maxZoom: 1.5,
  );

  final Directory profileDirectory;
  final _scenarioRepository = ScenarioRepository();
  final _assetConfigurationRepository =
      ScenarioAssetConfigurationRepository.instance;

  static String layoutId(int index) {
    if (index < 0 || index >= layoutCount) {
      throw RangeError.index(index, _layoutIds);
    }
    return _layoutIds[index];
  }

  static String layoutName(String id, {required bool spanish}) {
    final index = _layoutIds.indexOf(id);
    if (index < 0) throw ArgumentError.value(id, 'id');
    return spanish ? 'Distribución ${index + 1}' : 'Layout ${index + 1}';
  }

  static Set<String> constructionAssetIds(Set<String> unlockedArtworkIds) => {
    for (final entry
        in CommunityArtworkScenarioMap.constructionAssetIdsByArtworkId.entries)
      if (unlockedArtworkIds.contains(entry.key)) entry.value,
  };

  Future<String> loadSelectedLayoutId() async {
    final file = await _selectionFile();
    if (!await file.exists()) return _layoutIds.first;
    final savedId = (await file.readAsString()).trim();
    return _layoutIds.contains(savedId) ? savedId : _layoutIds.first;
  }

  Future<void> saveSelectedLayoutId(String id) async {
    if (!_layoutIds.contains(id)) {
      throw ArgumentError.value(id, 'id');
    }
    final file = await _selectionFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(id);
  }

  /// Borra las distribuciones de Home de este dispositivo y la selección. Se usa
  /// al reiniciar la partida y al cerrar sesión, para que el siguiente jugador no
  /// herede el acomodo anterior.
  Future<void> clearLocalLayouts() async {
    final directory = Directory(
      '${profileDirectory.path}${Platform.pathSeparator}home-layouts',
    );
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  /// Exports the three fixed Home layouts as one player-save section.
  ///
  /// The global object-physics configuration stays outside the layouts, as it
  /// does in the local scenario format.
  Future<Map<String, dynamic>> exportCloudState() async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();

    final layouts = <Map<String, dynamic>>[];
    for (var index = 0; index < layoutCount; index++) {
      final id = _layoutIds[index];
      final file = await _fileFor(id);
      ScenarioDefinition scene;
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map<String, dynamic>) {
          throw FormatException('Invalid saved Home layout: $id');
        }
        scene = ScenarioDefinition.fromJson(decoded);
      } else {
        scene = _emptyLayout(index);
      }

      layouts.add(
        scene
            .copyWith(
              id: id,
              name: 'Home ${index + 1}',
              worldSize: homeLayoutWorldSize,
              camera: _camera,
              variantsEnabled: false,
              objects: [
                for (final object in scene.objects)
                  object.copyWith(variantAssetIds: const [], positionJitter: 0),
              ],
              assetVariants: const {},
            )
            .toJson(),
      );
    }

    return {'selected_id': await loadSelectedLayoutId(), 'layouts': layouts};
  }

  /// Ids de los objetos que hay colocados en las distribuciones guardadas de
  /// Home (las tres). Los archivos ilegibles se ignoran.
  Future<Set<String>> placedAssetIds() async {
    final ids = <String>{};
    for (final id in _layoutIds) {
      final file = await _fileFor(id);
      if (!await file.exists()) continue;
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        for (final object in ScenarioDefinition.fromJson(decoded).objects) {
          ids.add(object.assetId);
        }
      } on Object {
        continue;
      }
    }
    return ids;
  }

  /// Reports whether this profile has Home edits beyond its empty defaults.
  /// This lets cloud restore distinguish a new device from a local layout
  /// that has not yet been uploaded.
  Future<bool> hasMeaningfulSavedState() async {
    if (await loadSelectedLayoutId() != _layoutIds.first) return true;
    final defaultGround = scenarioEnvironments.first.groundAsset;
    for (var index = 0; index < layoutCount; index++) {
      final file = await _fileFor(_layoutIds[index]);
      if (!await file.exists()) continue;
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map<String, dynamic>) return true;
        final scene = ScenarioDefinition.fromJson(decoded);
        if (scene.objects.isNotEmpty || scene.groundAsset != defaultGround) {
          return true;
        }
      } on Object {
        // Preserve an unreadable local file by treating it as local state.
        return true;
      }
    }
    return false;
  }

  /// Restores validated Home layouts from a player snapshot.
  ///
  /// All layouts are validated and staged before replacing any saved file.
  Future<void> restoreCloudState(
    Map<String, dynamic> rawState, {
    required Set<String> unlockedArtworkIds,
    Set<String> unlockedLocalObjectAssetIds = const {},
  }) async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();

    final selectedId = rawState['selected_id'];
    final rawLayouts = rawState['layouts'];
    if (selectedId is! String ||
        !_layoutIds.contains(selectedId) ||
        rawLayouts is! List ||
        rawLayouts.length != layoutCount) {
      throw const FormatException('Invalid cloud Home layouts');
    }

    final allowedAssetIds = {
      ...constructionAssetIds(unlockedArtworkIds),
      ...unlockedLocalObjectAssetIds,
    };
    final files = <File, String>{};
    for (var index = 0; index < layoutCount; index++) {
      final expectedId = _layoutIds[index];
      final rawLayout = rawLayouts[index];
      if (rawLayout is! Map) {
        throw const FormatException('Invalid cloud Home layout');
      }
      final scene = ScenarioDefinition.fromJson(
        Map<String, dynamic>.from(rawLayout),
      );
      if (scene.id != expectedId) {
        throw const FormatException('Cloud Home layout order is invalid');
      }
      final normalized = _normalize(
        scene,
        index: index,
        allowedAssetIds: allowedAssetIds,
      );
      final issues = ScenarioValidator.validate(normalized);
      if (issues.isNotEmpty) throw FormatException(issues.first.messageEn);
      final resourceIssues = await _scenarioRepository.validateResources(
        normalized,
      );
      if (resourceIssues.isNotEmpty) {
        throw FormatException(resourceIssues.first.messageEn);
      }
      const encoder = JsonEncoder.withIndent('  ');
      files[await _fileFor(expectedId)] =
          '${encoder.convert(normalized.toJson())}\n';
    }
    files[await _selectionFile()] = selectedId;
    await _replaceFilesAtomically(files);
  }

  Future<List<ScenarioDefinition>> loadLayouts({
    required Set<String> unlockedArtworkIds,
    Set<String> unlockedLocalObjectAssetIds = const {},
  }) async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();
    final allowedAssetIds = {
      ...constructionAssetIds(unlockedArtworkIds),
      ...unlockedLocalObjectAssetIds,
    };
    return [
      for (var index = 0; index < layoutCount; index++)
        await _loadLayout(index, allowedAssetIds),
    ];
  }

  Future<ScenarioDefinition> _loadLayout(
    int index,
    Set<String> allowedAssetIds,
  ) async {
    final id = _layoutIds[index];
    final file = await _fileFor(id);
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          return _normalize(
            ScenarioDefinition.fromJson(decoded),
            index: index,
            allowedAssetIds: allowedAssetIds,
          );
        }
      } on Object catch (error) {
        debugPrint('[HOME][LAYOUT] Ignoring invalid saved layout $id: $error');
      }
    }
    return _emptyLayout(index);
  }

  ScenarioDefinition _emptyLayout(int index) =>
      _assetConfigurationRepository.applyTo(
        ScenarioDefinition(
          id: _layoutIds[index],
          name: 'Home ${index + 1}',
          backgroundColor: '#87A85C',
          groundAsset: scenarioEnvironments.first.groundAsset,
          seed: index + 1,
          objects: const [],
          worldSize: homeLayoutWorldSize,
          camera: _camera,
        ),
      );

  static ScenarioDefinition _normalize(
    ScenarioDefinition scene, {
    required int index,
    required Set<String> allowedAssetIds,
  }) {
    final groundAsset =
        scenarioEnvironments.any(
          (environment) => environment.groundAsset == scene.groundAsset,
        )
        ? scene.groundAsset
        : scenarioEnvironments.first.groundAsset;
    return ScenarioAssetConfigurationRepository.instance.applyTo(
      scene.copyWith(
        id: _layoutIds[index],
        name: 'Home ${index + 1}',
        groundAsset: groundAsset,
        worldSize: homeLayoutWorldSize,
        camera: _camera,
        variantsEnabled: false,
        objects: [
          for (final object in scene.objects)
            if (allowedAssetIds.contains(object.assetId))
              object.copyWith(variantAssetIds: const [], positionJitter: 0),
        ],
        assetVariants: const {},
      ),
    );
  }

  /// Distribución de otro jugador, lista para dibujar (solo mirar). Se quitan
  /// los objetos que esta versión del juego no conoce. No toca archivos.
  static Future<ScenarioDefinition> visitLayout(
    Map<String, dynamic> raw,
  ) async {
    await loadScenarioCatalog();
    await ScenarioAssetConfigurationRepository.instance.load();
    final scene = ScenarioDefinition.fromJson(raw);
    final index = _layoutIds.indexOf(scene.id);
    return _normalize(
      scene,
      index: index < 0 ? 0 : index,
      allowedAssetIds: {
        for (final object in scene.objects)
          if (scenarioAssetById(object.assetId) != null) object.assetId,
      },
    );
  }

  Future<void> save(
    ScenarioDefinition scene, {
    required Set<String> unlockedArtworkIds,
    Set<String> unlockedLocalObjectAssetIds = const {},
    int homeLandExpansionLevel = HomeTerritory.maxExpansionLevel,
  }) async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();
    if (!_layoutIds.contains(scene.id)) {
      throw StateError('Only the three fixed home layouts can be saved');
    }
    final allowedAssetIds = {
      ...constructionAssetIds(unlockedArtworkIds),
      ...unlockedLocalObjectAssetIds,
    };
    if (scene.objects.any(
      (object) => !allowedAssetIds.contains(object.assetId),
    )) {
      throw StateError('A home layout contains a construction that is locked');
    }

    final normalized = _normalize(
      scene,
      index: _layoutIds.indexOf(scene.id),
      allowedAssetIds: allowedAssetIds,
    );
    if (normalized.objects.any(
      (object) => !HomeTerritory.containsObject(
        object,
        normalized.worldSize,
        homeLandExpansionLevel,
      ),
    )) {
      throw const HomeTerritoryViolation();
    }
    final issues = ScenarioValidator.validate(normalized);
    if (issues.isNotEmpty) throw FormatException(issues.first.messageEn);
    final resourceIssues = await _scenarioRepository.validateResources(
      normalized,
    );
    if (resourceIssues.isNotEmpty) {
      throw FormatException(resourceIssues.first.messageEn);
    }

    final file = await _fileFor(normalized.id);
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString('${encoder.convert(normalized.toJson())}\n');
  }

  Future<File> _fileFor(String id) async => File(
    '${profileDirectory.path}${Platform.pathSeparator}home-layouts'
    '${Platform.pathSeparator}$id.json',
  );

  Future<File> _selectionFile() async => File(
    '${profileDirectory.path}${Platform.pathSeparator}home-layouts'
    '${Platform.pathSeparator}selected-layout.txt',
  );

  Future<void> _replaceFilesAtomically(Map<File, String> contents) async {
    final staged = <File, File>{};
    final backups = <File, File>{};
    final committed = <File>{};
    try {
      for (final entry in contents.entries) {
        await entry.key.parent.create(recursive: true);
        final temporary = File('${entry.key.path}.cloud-sync.tmp');
        if (await temporary.exists()) await temporary.delete();
        await temporary.writeAsString(entry.value, flush: true);
        staged[entry.key] = temporary;
      }

      for (final target in contents.keys) {
        final backup = File('${target.path}.cloud-sync.bak');
        if (await backup.exists()) await backup.delete();
        if (await target.exists()) {
          await target.rename(backup.path);
          backups[target] = backup;
        }
      }

      for (final entry in staged.entries) {
        await entry.value.rename(entry.key.path);
        committed.add(entry.key);
      }
      for (final backup in backups.values) {
        if (await backup.exists()) await backup.delete();
      }
    } on Object {
      for (final target in committed) {
        if (await target.exists()) await target.delete();
      }
      for (final entry in backups.entries) {
        if (await entry.value.exists()) {
          if (await entry.key.exists()) await entry.key.delete();
          await entry.value.rename(entry.key.path);
        }
      }
      rethrow;
    } finally {
      for (final temporary in staged.values) {
        if (await temporary.exists()) await temporary.delete();
      }
      for (final backup in backups.values) {
        if (await backup.exists()) await backup.delete();
      }
    }
  }
}
