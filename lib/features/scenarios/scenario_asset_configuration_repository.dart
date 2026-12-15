import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'scenario_catalog.dart';
import 'scenario_definition.dart';

/// Local, game-wide settings for the physical behavior of each scenario asset.
/// Scene-specific graphic variants are stored separately on ScenarioDefinition.
class ScenarioAssetConfigurationRepository {
  ScenarioAssetConfigurationRepository._();

  static final instance = ScenarioAssetConfigurationRepository._();
  static final revision = ValueNotifier<int>(0);
  static const _schemaVersion = 1;
  static const _fileName = 'scenario-asset-configurations.json';

  final Map<String, ScenarioAssetConfiguration> _configurations = {};
  Future<void>? _loading;
  Future<void> _writeTail = Future<void>.value();
  Timer? _saveTimer;
  bool _savePending = false;
  Directory? _supportDirectory;

  Map<String, ScenarioAssetConfiguration> get configurations =>
      Map.unmodifiable(_configurations);

  Future<void> load() => _loading ??= _load();

  ScenarioAssetConfiguration configurationFor(String assetId) =>
      _configurations[assetId] ??
      _defaultConfigurationFor(scenarioAssetById(assetId));

  ScenarioDefinition applyTo(ScenarioDefinition scene) {
    final configurations = <String, ScenarioAssetConfiguration>{
      ..._configurations,
    };
    final objects = [
      for (final object in scene.objects)
        _applyConfiguration(
          object,
          configurations[object.assetId] ??
              _defaultConfigurationFor(scenarioAssetById(object.assetId)),
          scene.assetVariants[object.assetId],
        ),
    ];
    return scene.copyWith(
      objects: objects,
      assetConfigurations: configurations,
    );
  }

  void setConfiguration(
    String assetId,
    ScenarioAssetConfiguration configuration,
  ) {
    _configurations[assetId] = configuration;
    revision.value++;
    _scheduleSave();
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_savePending) {
      _savePending = false;
      await _enqueueSave();
    }
    await _writeTail;
  }

  String exportJson(String assetId) {
    final encoder = const JsonEncoder.withIndent('  ');
    return encoder.convert({
      'schema_version': _schemaVersion,
      'asset_id': assetId,
      'configuration': configurationFor(assetId).toJson(),
    });
  }

  Future<ScenarioAssetConfiguration> importJson(
    String source, {
    required String targetAssetId,
  }) async {
    await load();
    await loadScenarioCatalog();
    if (scenarioAssetById(targetAssetId) == null) {
      throw const FormatException('El objeto seleccionado no existe.');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['schema_version'] != _schemaVersion ||
        decoded['configuration'] is! Map) {
      throw const FormatException(
        'El JSON no contiene una configuración válida.',
      );
    }
    final configuration = ScenarioAssetConfiguration.fromJson(
      decoded['configuration'],
    );
    _validateConfiguration(configuration);
    return configuration;
  }

  static ScenarioObject _applyConfiguration(
    ScenarioObject object,
    ScenarioAssetConfiguration configuration,
    ScenarioVariantConfiguration? variants,
  ) {
    final collision = configuration.collisionAt(object.x, object.y);
    return object.copyWith(
      kind: configuration.kind,
      scale: configuration.scale,
      anchorX: configuration.anchorX,
      anchorY: configuration.anchorY,
      depthMode: configuration.depthMode,
      depthOffset: configuration.depthOffset,
      collision: collision,
      clearCollision: collision == null,
      blocksMovement: configuration.blocksMovement,
      variantAssetIds: variants?.assetIds ?? object.variantAssetIds,
      positionJitter: variants?.positionJitter ?? object.positionJitter,
    );
  }

  Future<void> _load() async {
    await loadScenarioCatalog();
    final support = await getApplicationSupportDirectory();
    _supportDirectory = support;
    final defaults = await _loadBundledDefaults();
    _configurations
      ..clear()
      ..addAll(defaults);
    for (final asset in scenarioAssets) {
      _configurations.putIfAbsent(
        asset.id,
        () => _defaultConfigurationFor(asset),
      );
    }

    final file = _configurationFile(support);
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic> &&
            decoded['schema_version'] == _schemaVersion &&
            decoded['configurations'] is Map) {
          final saved = decoded['configurations'] as Map;
          for (final entry in saved.entries) {
            if (entry.key is String && scenarioAssetById(entry.key) != null) {
              _configurations[entry.key as String] =
                  ScenarioAssetConfiguration.fromJson(entry.value);
            }
          }
        }
      } on Object catch (error) {
        debugPrint(
          '[SCENARIO][ASSET CONFIG] Ignoring invalid local file: $error',
        );
      }
      return;
    }

    final legacyConfigurations = await _loadLegacyLocalConfigurations(support);
    if (legacyConfigurations.isNotEmpty) {
      _configurations.addAll(legacyConfigurations);
      await _enqueueSave();
    }
  }

  Future<Map<String, ScenarioAssetConfiguration>> _loadBundledDefaults() async {
    final decoded = jsonDecode(
      await rootBundle.loadString(
        'assets/scenarios/object_configurations.json',
      ),
    );
    if (decoded is! Map<String, dynamic> ||
        decoded['schema_version'] != _schemaVersion ||
        decoded['configurations'] is! Map) {
      throw const FormatException('Invalid bundled object configurations');
    }
    final saved = decoded['configurations'] as Map;
    return {
      for (final entry in saved.entries)
        if (entry.key is String && scenarioAssetById(entry.key) != null)
          entry.key as String: ScenarioAssetConfiguration.fromJson(entry.value),
    };
  }

  Future<Map<String, ScenarioAssetConfiguration>>
  _loadLegacyLocalConfigurations(Directory support) async {
    final files = <File>[];
    final directories = <Directory>[
      Directory('${support.path}${Platform.pathSeparator}scenarios'),
      Directory('${support.path}${Platform.pathSeparator}home-layouts'),
    ];
    final profiles = Directory(
      '${support.path}${Platform.pathSeparator}profiles',
    );
    if (await profiles.exists()) {
      await for (final entity in profiles.list(followLinks: false)) {
        if (entity is Directory) {
          directories.add(
            Directory('${entity.path}${Platform.pathSeparator}home-layouts'),
          );
          directories.add(
            Directory('${entity.path}${Platform.pathSeparator}scenarios'),
          );
        }
      }
    }
    for (final directory in directories) {
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
          files.add(entity);
        }
      }
    }
    final modified = <(File, DateTime)>[];
    for (final file in files) {
      try {
        modified.add((file, await file.lastModified()));
      } on FileSystemException {
        // The file may be replaced while local drafts are being saved.
      }
    }
    modified.sort((a, b) => a.$2.compareTo(b.$2));

    final configurations = <String, ScenarioAssetConfiguration>{};
    for (final (file, _) in modified) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        final saved = decoded['asset_configurations'];
        final savedIds = <String>{};
        if (saved is Map) {
          for (final entry in saved.entries) {
            if (entry.key is! String || scenarioAssetById(entry.key) == null) {
              continue;
            }
            configurations[entry.key as String] =
                ScenarioAssetConfiguration.fromJson(entry.value);
            savedIds.add(entry.key as String);
          }
        }
        for (final value in decoded['objects'] as List? ?? const []) {
          if (value is! Map) continue;
          final objectJson = Map<String, dynamic>.from(value);
          final containsLegacyObjectConfiguration = const {
            'kind',
            'scale',
            'anchor',
            'depth',
            'depth_offset',
            'collision',
            'blocks_movement',
          }.any(objectJson.containsKey);
          if (!containsLegacyObjectConfiguration) continue;
          final object = ScenarioObject.fromJson(value);
          if (savedIds.contains(object.assetId) ||
              scenarioAssetById(object.assetId) == null) {
            continue;
          }
          configurations[object.assetId] =
              ScenarioAssetConfiguration.fromObject(object);
          savedIds.add(object.assetId);
        }
      } on Object catch (error) {
        debugPrint(
          '[SCENARIO][ASSET CONFIG] Ignoring legacy config ${file.path}: $error',
        );
      }
    }
    return configurations;
  }

  static ScenarioAssetConfiguration _defaultConfigurationFor(
    ScenarioAssetDefinition? asset,
  ) {
    if (asset == null) return const ScenarioAssetConfiguration();
    final blocksMovement = asset.blocksMovement;
    return ScenarioAssetConfiguration(
      kind: asset.objectKind,
      scale: asset.objectKind == ScenarioObjectKind.building ? .8 : 1,
      collisionOffset: blocksMovement
          ? const ScenarioRect(-.02, -.06, .04, .08)
          : null,
      blocksMovement: blocksMovement,
    );
  }

  void _validateConfiguration(ScenarioAssetConfiguration configuration) {
    if (!configuration.scale.isFinite ||
        configuration.scale <= 0 ||
        !configuration.anchorX.isFinite ||
        configuration.anchorX < 0 ||
        configuration.anchorX > 1 ||
        !configuration.anchorY.isFinite ||
        configuration.anchorY < 0 ||
        configuration.anchorY > 1 ||
        !configuration.depthOffset.isFinite) {
      throw const FormatException('La configuración del objeto no es válida.');
    }
    final collision = configuration.collisionOffset;
    if (collision != null &&
        (!collision.x.isFinite ||
            !collision.y.isFinite ||
            !collision.width.isFinite ||
            !collision.height.isFinite ||
            collision.width <= 0 ||
            collision.height <= 0)) {
      throw const FormatException('El área de colisión no es válida.');
    }
  }

  void _scheduleSave() {
    _savePending = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () {
      _savePending = false;
      unawaited(
        _enqueueSave().catchError((Object error) {
          debugPrint('[SCENARIO][ASSET CONFIG] Could not save: $error');
        }),
      );
    });
  }

  Future<void> _enqueueSave() {
    final snapshot = {
      'schema_version': _schemaVersion,
      'configurations': {
        for (final entry in _configurations.entries)
          entry.key: entry.value.toJson(),
      },
    };
    final next = _writeTail.then((_) async {
      final support =
          _supportDirectory ?? await getApplicationSupportDirectory();
      final file = _configurationFile(support);
      await file.parent.create(recursive: true);
      const encoder = JsonEncoder.withIndent('  ');
      await file.writeAsString('${encoder.convert(snapshot)}\n', flush: true);
    });
    _writeTail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  File _configurationFile(Directory support) =>
      File('${support.path}${Platform.pathSeparator}$_fileName');
}
