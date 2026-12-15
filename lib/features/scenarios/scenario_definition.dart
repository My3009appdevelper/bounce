import 'package:flutter/material.dart';

const scenarioSchemaVersion = 2;
const scenarioDefaultWorldSize = Size(720, 1280);
const scenarioHomeWorldSize = Size(360, 640);
const homeLayoutWorldSize = Size(2560, 2560);
const scenarioMinimumCameraZoom = .5;
const scenarioInitialCameraZoom = 1.0;
const scenarioMaximumCameraZoom = 1.5;

enum ScenarioObjectKind { decoration, building }

enum ScenarioDepthMode { ySorted, behind, inFront }

class ScenarioRect {
  const ScenarioRect(this.x, this.y, this.width, this.height);

  final double x;
  final double y;
  final double width;
  final double height;

  Rect toRect(Size size) => Rect.fromLTWH(
    x * size.width,
    y * size.height,
    width * size.width,
    height * size.height,
  );

  factory ScenarioRect.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Expected a rectangle');
    return ScenarioRect(
      _double(value['x']),
      _double(value['y']),
      _double(value['width']),
      _double(value['height']),
    );
  }

  Map<String, double> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };
}

class ScenarioObject {
  const ScenarioObject({
    required this.id,
    required this.assetId,
    required this.x,
    required this.y,
    this.scale = 1,
    this.anchorX = .5,
    this.anchorY = 1,
    this.kind = ScenarioObjectKind.decoration,
    this.depthMode = ScenarioDepthMode.ySorted,
    this.depthOffset = 0,
    this.collision,
    this.blocksMovement = true,
    this.variantAssetIds = const [],
    this.positionJitter = 0,
  });

  final String id;
  final String assetId;
  final double x;
  final double y;
  final double scale;
  final double anchorX;
  final double anchorY;
  final ScenarioObjectKind kind;
  final ScenarioDepthMode depthMode;
  final double depthOffset;
  final ScenarioRect? collision;
  final bool blocksMovement;
  final List<String> variantAssetIds;
  final double positionJitter;

  /// Returns this object's collision area in world units.
  ///
  /// Object positions stay relative to the world, while collision size and
  /// offsets stay in the original scenario design units. Changing world_size
  /// therefore moves the object with its placement but does not resize its
  /// hitbox.
  Rect? collisionRectIn(Size worldSize) {
    final area = collision;
    if (area == null) return null;
    return Rect.fromLTWH(
      x * worldSize.width + (area.x - x) * scenarioDefaultWorldSize.width,
      y * worldSize.height + (area.y - y) * scenarioDefaultWorldSize.height,
      area.width * scenarioDefaultWorldSize.width,
      area.height * scenarioDefaultWorldSize.height,
    );
  }

  double sortYIn(Size worldSize) =>
      y * worldSize.height + depthOffset * scenarioDefaultWorldSize.height;

  ScenarioObject copyWith({
    String? id,
    String? assetId,
    double? x,
    double? y,
    double? scale,
    double? anchorX,
    double? anchorY,
    ScenarioObjectKind? kind,
    ScenarioDepthMode? depthMode,
    double? depthOffset,
    ScenarioRect? collision,
    bool clearCollision = false,
    bool? blocksMovement,
    List<String>? variantAssetIds,
    double? positionJitter,
  }) => ScenarioObject(
    id: id ?? this.id,
    assetId: assetId ?? this.assetId,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    anchorX: anchorX ?? this.anchorX,
    anchorY: anchorY ?? this.anchorY,
    kind: kind ?? this.kind,
    depthMode: depthMode ?? this.depthMode,
    depthOffset: depthOffset ?? this.depthOffset,
    collision: clearCollision ? null : collision ?? this.collision,
    blocksMovement: blocksMovement ?? this.blocksMovement,
    variantAssetIds: variantAssetIds ?? this.variantAssetIds,
    positionJitter: positionJitter ?? this.positionJitter,
  );

  factory ScenarioObject.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Expected a scene object');
    final json = Map<String, dynamic>.from(value);
    return ScenarioObject(
      id: _string(json['id']),
      assetId: _string(json['asset_id']),
      x: _double(json['x']),
      y: _double(json['y']),
      scale: _double(json['scale'], fallback: 1),
      anchorX: _double((json['anchor'] as Map?)?['x'], fallback: .5),
      anchorY: _double((json['anchor'] as Map?)?['y'], fallback: 1),
      kind: switch (json['kind']) {
        'building' => ScenarioObjectKind.building,
        _ => ScenarioObjectKind.decoration,
      },
      depthMode: switch (json['depth']) {
        'behind' => ScenarioDepthMode.behind,
        'front' => ScenarioDepthMode.inFront,
        _ => ScenarioDepthMode.ySorted,
      },
      depthOffset: _double(json['depth_offset']),
      collision: json['collision'] == null
          ? null
          : ScenarioRect.fromJson(json['collision']),
      blocksMovement: json['blocks_movement'] != false,
      variantAssetIds: [
        for (final id in (json['variants'] as List? ?? const []))
          if (id is String) id,
      ],
      positionJitter: _double(json['position_jitter']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'asset_id': assetId,
    'x': x,
    'y': y,
  };
}

/// Configuration shared by every placed instance of one asset.
///
/// Collision coordinates are stored as offsets from the object's anchor so
/// this configuration remains valid when an instance is moved or removed.
class ScenarioAssetConfiguration {
  const ScenarioAssetConfiguration({
    this.kind = ScenarioObjectKind.decoration,
    this.scale = 1,
    this.anchorX = .5,
    this.anchorY = 1,
    this.depthMode = ScenarioDepthMode.ySorted,
    this.depthOffset = 0,
    this.collisionOffset,
    this.blocksMovement = true,
  });

  final ScenarioObjectKind kind;
  final double scale;
  final double anchorX;
  final double anchorY;
  final ScenarioDepthMode depthMode;
  final double depthOffset;
  final ScenarioRect? collisionOffset;
  final bool blocksMovement;

  factory ScenarioAssetConfiguration.fromObject(ScenarioObject object) =>
      ScenarioAssetConfiguration(
        kind: object.kind,
        scale: object.scale,
        anchorX: object.anchorX,
        anchorY: object.anchorY,
        depthMode: object.depthMode,
        depthOffset: object.depthOffset,
        collisionOffset: object.collision == null
            ? null
            : ScenarioRect(
                object.collision!.x - object.x,
                object.collision!.y - object.y,
                object.collision!.width,
                object.collision!.height,
              ),
        blocksMovement: object.blocksMovement,
      );

  ScenarioRect? collisionAt(double x, double y) {
    final offset = collisionOffset;
    if (offset == null) return null;
    return ScenarioRect(
      x + offset.x,
      y + offset.y,
      offset.width,
      offset.height,
    );
  }

  factory ScenarioAssetConfiguration.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Expected an asset configuration');
    }
    final json = Map<String, dynamic>.from(value);
    return ScenarioAssetConfiguration(
      kind: switch (json['kind']) {
        'building' => ScenarioObjectKind.building,
        _ => ScenarioObjectKind.decoration,
      },
      scale: _double(json['scale'], fallback: 1),
      anchorX: _double((json['anchor'] as Map?)?['x'], fallback: .5),
      anchorY: _double((json['anchor'] as Map?)?['y'], fallback: 1),
      depthMode: switch (json['depth']) {
        'behind' => ScenarioDepthMode.behind,
        'front' => ScenarioDepthMode.inFront,
        _ => ScenarioDepthMode.ySorted,
      },
      depthOffset: _double(json['depth_offset']),
      collisionOffset: json['collision_offset'] == null
          ? null
          : ScenarioRect.fromJson(json['collision_offset']),
      blocksMovement: json['blocks_movement'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'scale': scale,
    'anchor': {'x': anchorX, 'y': anchorY},
    'depth': switch (depthMode) {
      ScenarioDepthMode.ySorted => 'y',
      ScenarioDepthMode.behind => 'behind',
      ScenarioDepthMode.inFront => 'front',
    },
    'depth_offset': depthOffset,
    if (collisionOffset != null) 'collision_offset': collisionOffset!.toJson(),
    'blocks_movement': blocksMovement,
  };
}

/// Per-scene visual alternatives and placement variation for one asset.
class ScenarioVariantConfiguration {
  const ScenarioVariantConfiguration({
    this.assetIds = const [],
    this.positionJitter = 0,
  });

  final List<String> assetIds;
  final double positionJitter;

  factory ScenarioVariantConfiguration.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Expected a scene variant configuration');
    }
    final json = Map<String, dynamic>.from(value);
    return ScenarioVariantConfiguration(
      assetIds: [
        for (final id in (json['assets'] as List? ?? const []))
          if (id is String) id,
      ],
      positionJitter: _double(json['position_jitter']),
    );
  }

  Map<String, dynamic> toJson() => {
    if (assetIds.isNotEmpty) 'assets': assetIds,
    'position_jitter': positionJitter,
  };
}

class ScenarioCameraSettings {
  const ScenarioCameraSettings({
    this.minZoom = scenarioMinimumCameraZoom,
    this.initialZoom = scenarioInitialCameraZoom,
    this.maxZoom = scenarioMaximumCameraZoom,
  });

  final double minZoom;
  final double initialZoom;
  final double maxZoom;

  factory ScenarioCameraSettings.fromJson(Object? value) {
    if (value == null) return const ScenarioCameraSettings();
    if (value is! Map) {
      throw const FormatException('Expected scenario camera settings');
    }
    final json = Map<String, dynamic>.from(value);
    final rawMinZoom = _double(
      json['min_zoom'],
      fallback: scenarioMinimumCameraZoom,
    );
    final minZoom =
        (rawMinZoom.isFinite ? rawMinZoom : scenarioMinimumCameraZoom)
            .clamp(scenarioMinimumCameraZoom, scenarioMaximumCameraZoom)
            .toDouble();
    final rawMaxZoom = _double(
      json['max_zoom'],
      fallback: scenarioMaximumCameraZoom,
    );
    final maxZoom =
        (rawMaxZoom.isFinite ? rawMaxZoom : scenarioMaximumCameraZoom)
            .clamp(minZoom, scenarioMaximumCameraZoom)
            .toDouble();
    final rawInitialZoom = _double(
      json['initial_zoom'],
      fallback: scenarioInitialCameraZoom,
    );
    final initialZoom =
        (rawInitialZoom.isFinite ? rawInitialZoom : scenarioInitialCameraZoom)
            .clamp(minZoom, maxZoom)
            .toDouble();
    final settings = ScenarioCameraSettings(
      minZoom: minZoom,
      initialZoom: initialZoom,
      maxZoom: maxZoom,
    );
    if (!settings.minZoom.isFinite ||
        !settings.initialZoom.isFinite ||
        !settings.maxZoom.isFinite ||
        settings.minZoom <= 0 ||
        settings.minZoom > settings.initialZoom ||
        settings.initialZoom > settings.maxZoom) {
      throw const FormatException('Invalid scenario camera zoom limits');
    }
    return settings;
  }

  Map<String, double> toJson() => {
    'min_zoom': minZoom,
    'initial_zoom': initialZoom,
    'max_zoom': maxZoom,
  };
}

class ScenarioDefinition {
  const ScenarioDefinition({
    required this.id,
    required this.name,
    required this.backgroundColor,
    required this.groundAsset,
    required this.seed,
    required this.objects,
    this.worldSize = scenarioDefaultWorldSize,
    this.camera = const ScenarioCameraSettings(),
    this.assetConfigurations = const {},
    this.assetVariants = const {},
    this.schemaVersion = scenarioSchemaVersion,
    this.variantsEnabled = false,
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String backgroundColor;
  final String groundAsset;
  final int seed;
  final List<ScenarioObject> objects;
  final Size worldSize;
  final ScenarioCameraSettings camera;

  /// Global configuration attached at runtime; deliberately omitted from
  /// scenario JSON because object physics is shared by every scene.
  final Map<String, ScenarioAssetConfiguration> assetConfigurations;

  /// Visual variants stay with the scene because they can differ by scene.
  final Map<String, ScenarioVariantConfiguration> assetVariants;
  final bool variantsEnabled;

  ScenarioDefinition copyWith({
    String? id,
    String? name,
    String? backgroundColor,
    String? groundAsset,
    int? seed,
    List<ScenarioObject>? objects,
    Size? worldSize,
    ScenarioCameraSettings? camera,
    Map<String, ScenarioAssetConfiguration>? assetConfigurations,
    Map<String, ScenarioVariantConfiguration>? assetVariants,
    bool? variantsEnabled,
  }) => ScenarioDefinition(
    schemaVersion: scenarioSchemaVersion,
    id: id ?? this.id,
    name: name ?? this.name,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    groundAsset: groundAsset ?? this.groundAsset,
    seed: seed ?? this.seed,
    objects: objects ?? this.objects,
    worldSize: worldSize ?? this.worldSize,
    camera: camera ?? this.camera,
    assetConfigurations: assetConfigurations ?? this.assetConfigurations,
    assetVariants: assetVariants ?? this.assetVariants,
    variantsEnabled: variantsEnabled ?? this.variantsEnabled,
  );

  factory ScenarioDefinition.fromJson(Map<String, dynamic> json) {
    final version = (json['schema_version'] as num?)?.toInt() ?? 0;
    if (version != 1 && version != scenarioSchemaVersion) {
      throw FormatException('Unsupported scenario schema version: $version');
    }
    final rawObjects = [
      for (final value in (json['objects'] as List? ?? const []))
        ScenarioObject.fromJson(value),
    ];
    final legacyAssetConfigurations = <String, ScenarioAssetConfiguration>{};
    final assetVariants = <String, ScenarioVariantConfiguration>{};
    final savedVariants = json['asset_variants'];
    if (savedVariants is Map) {
      for (final entry in savedVariants.entries) {
        if (entry.key is String) {
          assetVariants[entry.key as String] =
              ScenarioVariantConfiguration.fromJson(entry.value);
        }
      }
    }
    // Read the former scene-level configuration shape for existing files,
    // keeping only the settings that remain scene-specific.
    final savedConfigurations = json['asset_configurations'];
    if (savedConfigurations is Map) {
      for (final entry in savedConfigurations.entries) {
        if (entry.key is String) {
          legacyAssetConfigurations[entry.key as String] =
              ScenarioAssetConfiguration.fromJson(entry.value);
        }
      }
    }
    if (savedVariants is! Map && savedConfigurations is Map) {
      for (final entry in savedConfigurations.entries) {
        if (entry.key is! String || entry.value is! Map) continue;
        final configuration = Map<String, dynamic>.from(entry.value as Map);
        assetVariants[entry.key as String] = ScenarioVariantConfiguration(
          assetIds: [
            for (final id in (configuration['variants'] as List? ?? const []))
              if (id is String) id,
          ],
          positionJitter: _double(configuration['position_jitter']),
        );
      }
    }
    for (final object in rawObjects) {
      if (object.variantAssetIds.isEmpty && object.positionJitter <= 0) {
        continue;
      }
      assetVariants.putIfAbsent(
        object.assetId,
        () => ScenarioVariantConfiguration(
          assetIds: object.variantAssetIds,
          positionJitter: object.positionJitter,
        ),
      );
    }
    final objects = [
      for (final object in rawObjects)
        object.copyWith(
          variantAssetIds: assetVariants[object.assetId]?.assetIds ?? const [],
          positionJitter: assetVariants[object.assetId]?.positionJitter ?? 0,
        ),
    ];
    return ScenarioDefinition(
      schemaVersion: scenarioSchemaVersion,
      id: _string(json['id']),
      name: _string(json['name']),
      backgroundColor: _string(json['background_color'], fallback: '#87A85C'),
      groundAsset: _string(json['ground_asset']),
      seed: (json['seed'] as num?)?.toInt() ?? 1,
      variantsEnabled: json['variants_enabled'] == true,
      objects: objects,
      worldSize: _parseWorldSize(json['world_size']),
      camera: ScenarioCameraSettings.fromJson(json['camera']),
      assetConfigurations: legacyAssetConfigurations,
      assetVariants: assetVariants,
    );
  }

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'id': id,
    'name': name,
    'background_color': backgroundColor,
    'ground_asset': groundAsset,
    'seed': seed,
    'world_size': {'width': worldSize.width, 'height': worldSize.height},
    'camera': camera.toJson(),
    'variants_enabled': variantsEnabled,
    'objects': [for (final object in objects) object.toJson()],
    if (assetVariants.isNotEmpty)
      'asset_variants': {
        for (final entry in assetVariants.entries)
          entry.key: entry.value.toJson(),
      },
  };
}

Size _parseWorldSize(Object? value) {
  if (value == null) return scenarioDefaultWorldSize;
  if (value is! Map) {
    throw const FormatException('Expected scenario world size');
  }
  final json = Map<String, dynamic>.from(value);
  final width = json['width'];
  final height = json['height'];
  if (width is! num || height is! num) {
    throw const FormatException('Scenario world size needs width and height');
  }
  final size = Size(width.toDouble(), height.toDouble());
  if (!size.width.isFinite ||
      !size.height.isFinite ||
      size.width <= 0 ||
      size.height <= 0) {
    throw const FormatException('Invalid scenario world size');
  }
  return size;
}

String _string(Object? value, {String fallback = ''}) =>
    value is String ? value : fallback;

double _double(Object? value, {double fallback = 0}) =>
    value is num ? value.toDouble() : fallback;
