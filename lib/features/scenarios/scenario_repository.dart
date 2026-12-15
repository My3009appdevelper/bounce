import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/config/development_profile.dart';
import 'scenario_catalog.dart';
import 'scenario_asset_configuration_repository.dart';
import 'scenario_definition.dart';
import 'scenario_generation.dart';

class ScenarioRepository {
  ScenarioRepository() {
    _ensureAssetConfigurationListener();
  }

  static final revision = ValueNotifier<int>(0);
  static final Map<String, ScenarioDefinition> _cache = {};
  static bool _assetConfigurationListenerAdded = false;

  static void _ensureAssetConfigurationListener() {
    if (_assetConfigurationListenerAdded) return;
    _assetConfigurationListenerAdded = true;
    ScenarioAssetConfigurationRepository.revision.addListener(() {
      _cache.clear();
      revision.value++;
    });
  }

  final _assetConfigurationRepository =
      ScenarioAssetConfigurationRepository.instance;

  Future<ScenarioDefinition> load(String id) async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();
    final cached = _cache[id];
    if (cached != null) return _assetConfigurationRepository.applyTo(cached);

    if (DevelopmentProfile.isLaboratory) {
      final file = await _fileFor(id);
      if (await file.exists()) {
        try {
          final scene = ScenarioDefinition.fromJson(
            jsonDecode(await file.readAsString()) as Map<String, dynamic>,
          );
          _cache[id] = scene;
          return _assetConfigurationRepository.applyTo(scene);
        } on Object catch (error) {
          debugPrint('[SCENARIO] Ignoring invalid local draft $id: $error');
        }
      }
    }

    final source = scenarioDefinitions.where((scene) => scene.id == id);
    if (source.isEmpty) throw StateError('Unknown scenario: $id');
    final scene = ScenarioDefinition.fromJson(
      jsonDecode(await rootBundle.loadString(source.first.assetPath))
          as Map<String, dynamic>,
    );
    _cache[id] = scene;
    return _assetConfigurationRepository.applyTo(scene);
  }

  Future<List<ScenarioDefinition>> loadAvailable() async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();
    final scenes = <String, ScenarioDefinition>{};
    for (final source in scenarioDefinitions) {
      scenes[source.id] = await load(source.id);
    }

    if (!DevelopmentProfile.isLaboratory) {
      return scenes.values.toList(growable: false);
    }
    final directory = await _scenarioDirectory();
    if (!await directory.exists()) return scenes.values.toList(growable: false);
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.json')) {
        continue;
      }
      try {
        final scene = ScenarioDefinition.fromJson(
          jsonDecode(await entity.readAsString()) as Map<String, dynamic>,
        );
        scenes[scene.id] = _assetConfigurationRepository.applyTo(scene);
        _cache[scene.id] = scene;
      } on Object catch (error) {
        debugPrint('[SCENARIO] Ignoring invalid saved scenario: $error');
      }
    }
    return scenes.values.toList(growable: false);
  }

  Future<void> save(ScenarioDefinition scene) async {
    await loadScenarioCatalog();
    if (!DevelopmentProfile.isLaboratory) {
      throw StateError('Scenario drafts are only available in the laboratory');
    }
    final issues = ScenarioValidator.validate(scene);
    if (issues.isNotEmpty) {
      throw FormatException(issues.first.messageEn);
    }
    final assetIssues = await validateResources(scene);
    if (assetIssues.isNotEmpty) {
      throw FormatException(assetIssues.first.messageEn);
    }
    if (!_safeId(scene.id)) throw const FormatException('Invalid scenario ID');

    final file = await _fileFor(scene.id);
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString('${encoder.convert(scene.toJson())}\n');
    _cache[scene.id] = scene;
    revision.value++;
  }

  Future<ScenarioDefinition> importJson(String source) async {
    await loadScenarioCatalog();
    await _assetConfigurationRepository.load();
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Scenario JSON must be an object');
    }
    final scene = _assetConfigurationRepository.applyTo(
      ScenarioDefinition.fromJson(decoded),
    );
    final issues = ScenarioValidator.validate(scene);
    if (issues.isNotEmpty) throw FormatException(issues.first.messageEn);
    final assetIssues = await validateResources(scene);
    if (assetIssues.isNotEmpty) {
      throw FormatException(assetIssues.first.messageEn);
    }
    return scene;
  }

  Future<List<ScenarioValidationIssue>> validateResources(
    ScenarioDefinition scene,
  ) async {
    await loadScenarioCatalog();
    final paths = <String>{scene.groundAsset};
    for (final object in scene.objects) {
      final asset = scenarioAssetById(object.assetId);
      if (asset?.path != null) paths.add(asset!.path!);
      for (final variant
          in scene.assetVariants[object.assetId]?.assetIds ??
              object.variantAssetIds) {
        final path = scenarioAssetById(variant)?.path;
        if (path != null) paths.add(path);
      }
    }

    final issues = <ScenarioValidationIssue>[];
    for (final path in paths.where((path) => path.isNotEmpty)) {
      try {
        await rootBundle.load(path);
      } on Object {
        issues.add(
          ScenarioValidationIssue(
            'No se pudo cargar el recurso «$path».',
            'Could not load asset "$path".',
          ),
        );
      }
    }
    return issues;
  }

  Future<File> _fileFor(String id) async {
    if (!_safeId(id)) throw const FormatException('Invalid scenario ID');
    return File(
      '${(await _scenarioDirectory()).path}${Platform.pathSeparator}$id.json',
    );
  }

  Future<Directory> _scenarioDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}scenarios');
  }

  bool _safeId(String id) => RegExp(r'^[a-z0-9_-]{1,64}$').hasMatch(id);
}
