import 'dart:convert';

import 'package:flutter/services.dart';

import 'scenario_definition.dart';

enum ScenarioAssetKind { image, flowerMarker, stoneMarker }

class ScenarioAssetDefinition {
  const ScenarioAssetDefinition({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.kind,
    required this.objectKind,
    required this.logicalHeight,
    required this.blocksMovement,
    this.path,
  });

  final String id;
  final String nameEs;
  final String nameEn;
  final ScenarioAssetKind kind;
  final ScenarioObjectKind objectKind;
  final double logicalHeight;
  final bool blocksMovement;
  final String? path;

  String name(bool spanish) => spanish ? nameEs : nameEn;

  factory ScenarioAssetDefinition.fromJson(Map<String, dynamic> json) =>
      ScenarioAssetDefinition(
        id: json['id'] as String,
        nameEs: json['name_es'] as String,
        nameEn: json['name_en'] as String,
        kind: switch (json['kind']) {
          'flower_marker' => ScenarioAssetKind.flowerMarker,
          'stone_marker' => ScenarioAssetKind.stoneMarker,
          _ => ScenarioAssetKind.image,
        },
        objectKind: json['object_kind'] == 'building'
            ? ScenarioObjectKind.building
            : ScenarioObjectKind.decoration,
        logicalHeight: (json['logical_height'] as num).toDouble(),
        blocksMovement:
            json['blocks_movement'] as bool? ?? json['kind'] == 'image',
        path: json['asset_path'] as String?,
      );
}

class ScenarioObjectCategory {
  const ScenarioObjectCategory({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.assetIds,
  });

  final String id;
  final String nameEs;
  final String nameEn;
  final List<String> assetIds;

  String name(bool spanish) => spanish ? nameEs : nameEn;

  factory ScenarioObjectCategory.fromJson(Map<String, dynamic> json) =>
      ScenarioObjectCategory(
        id: json['id'] as String,
        nameEs: json['name_es'] as String,
        nameEn: json['name_en'] as String,
        assetIds: [for (final id in json['asset_ids'] as List) id as String],
      );
}

class ScenarioEnvironmentDefinition {
  const ScenarioEnvironmentDefinition({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.groundAsset,
  });

  final String id;
  final String nameEs;
  final String nameEn;
  final String groundAsset;

  String name(bool spanish) => spanish ? nameEs : nameEn;

  factory ScenarioEnvironmentDefinition.fromJson(Map<String, dynamic> json) =>
      ScenarioEnvironmentDefinition(
        id: json['id'] as String,
        nameEs: json['name_es'] as String,
        nameEn: json['name_en'] as String,
        groundAsset: json['ground_asset'] as String,
      );
}

class ScenarioDefinitionSource {
  const ScenarioDefinitionSource({required this.id, required this.assetPath});

  final String id;
  final String assetPath;

  factory ScenarioDefinitionSource.fromJson(Map<String, dynamic> json) =>
      ScenarioDefinitionSource(
        id: json['id'] as String,
        assetPath: json['asset_path'] as String,
      );
}

List<ScenarioAssetDefinition> scenarioAssets = [];
List<ScenarioObjectCategory> scenarioObjectCategories = [];
List<ScenarioEnvironmentDefinition> scenarioEnvironments = [];
List<ScenarioDefinitionSource> scenarioDefinitions = [];
Future<void>? _catalogLoad;

Future<void> loadScenarioCatalog() => _catalogLoad ??= _loadScenarioCatalog();

Future<void> _loadScenarioCatalog() async {
  final json =
      jsonDecode(await rootBundle.loadString('assets/scenarios/catalog.json'))
          as Map<String, dynamic>;
  if (json['schema_version'] != 1) {
    throw const FormatException('Unsupported scenario catalog version');
  }
  scenarioAssets = [
    for (final value in json['assets'] as List)
      ScenarioAssetDefinition.fromJson(Map<String, dynamic>.from(value as Map)),
  ];
  scenarioObjectCategories = [
    for (final value in json['object_categories'] as List? ?? const [])
      ScenarioObjectCategory.fromJson(Map<String, dynamic>.from(value as Map)),
  ];
  scenarioEnvironments = [
    for (final value in json['environments'] as List? ?? const [])
      ScenarioEnvironmentDefinition.fromJson(
        Map<String, dynamic>.from(value as Map),
      ),
  ];
  scenarioDefinitions = [
    for (final value in json['scenarios'] as List)
      ScenarioDefinitionSource.fromJson(
        Map<String, dynamic>.from(value as Map),
      ),
  ];

  final assetIds = <String>{};
  for (final asset in scenarioAssets) {
    if (asset.id.trim().isEmpty ||
        !assetIds.add(asset.id) ||
        asset.logicalHeight <= 0 ||
        asset.kind == ScenarioAssetKind.image && asset.path == null) {
      throw FormatException('Invalid scenario asset: ${asset.id}');
    }
  }
  final environmentIds = <String>{};
  for (final environment in scenarioEnvironments) {
    if (environment.id.trim().isEmpty ||
        !environmentIds.add(environment.id) ||
        environment.groundAsset.trim().isEmpty) {
      throw FormatException('Invalid scenario environment: ${environment.id}');
    }
  }
  for (final category in scenarioObjectCategories) {
    if (category.assetIds.any((id) => !assetIds.contains(id))) {
      throw FormatException(
        'Object category ${category.id} references an unknown asset',
      );
    }
  }
  final scenarioIds = <String>{};
  for (final source in scenarioDefinitions) {
    if (source.id.trim().isEmpty || !scenarioIds.add(source.id)) {
      throw FormatException('Invalid scenario definition: ${source.id}');
    }
  }
}

ScenarioAssetDefinition? scenarioAssetById(String id) {
  for (final asset in scenarioAssets) {
    if (asset.id == id) return asset;
  }
  return null;
}

Color scenarioColor(String value, {Color fallback = const Color(0xFF87A85C)}) {
  final normalized = value.replaceFirst('#', '').trim();
  if (normalized.length != 6 && normalized.length != 8) return fallback;
  final parsed = int.tryParse(normalized, radix: 16);
  if (parsed == null) return fallback;
  return Color(normalized.length == 6 ? 0xFF000000 | parsed : parsed);
}
