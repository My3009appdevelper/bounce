import 'package:flutter/material.dart';

import 'scenario_catalog.dart';
import 'scenario_definition.dart';

class StableRandom {
  StableRandom(int seed) : _state = seed & 0xFFFFFFFF {
    if (_state == 0) _state = 0x6D2B79F5;
  }

  int _state;

  int nextUint32() {
    var value = _state;
    value ^= value << 13;
    value ^= value >> 17;
    value ^= value << 5;
    _state = value & 0xFFFFFFFF;
    return _state;
  }

  double nextDouble() => nextUint32() / 0x100000000;

  int nextInt(int max) {
    if (max <= 0) throw RangeError.range(max, 1, null, 'max');
    return nextUint32() % max;
  }

  static int hash(String value, {int seed = 0x45D9F3B}) {
    var result = seed & 0xFFFFFFFF;
    for (final unit in value.codeUnits) {
      result = ((result * 31) + unit) & 0xFFFFFFFF;
    }
    return result;
  }
}

class ScenarioGenerator {
  const ScenarioGenerator._();

  static ScenarioDefinition resolve(
    ScenarioDefinition definition, {
    int? seed,
    Size? worldSize,
  }) {
    if (!definition.variantsEnabled) return definition;

    final resolvedWorldSize = worldSize ?? definition.worldSize;
    final random = StableRandom(seed ?? definition.seed);
    final placed = <ScenarioObject>[];
    final configurationByAssetId = definition.assetConfigurations;
    for (final object in definition.objects) {
      final variants = definition.assetVariants[object.assetId];
      final variantAssetIds = variants?.assetIds ?? object.variantAssetIds;
      final positionJitter = variants?.positionJitter ?? object.positionJitter;
      if (variantAssetIds.isEmpty && positionJitter <= 0) {
        placed.add(object);
        continue;
      }

      var resolved = object;
      for (var attempt = 0; attempt < 8; attempt++) {
        final variantIds = <String>{
          object.assetId,
          ...variantAssetIds,
        }.toList(growable: false);
        final assetId = variantIds[random.nextInt(variantIds.length)];
        final configuration =
            configurationByAssetId[assetId] ??
            _defaultConfigurationFor(assetId, object);
        final positionJitterX =
            positionJitter *
            scenarioDefaultWorldSize.width /
            resolvedWorldSize.width;
        final positionJitterY =
            positionJitter *
            scenarioDefaultWorldSize.height /
            resolvedWorldSize.height;
        final x = (object.x + (random.nextDouble() * 2 - 1) * positionJitterX)
            .clamp(0.02, .98)
            .toDouble();
        final y = (object.y + (random.nextDouble() * 2 - 1) * positionJitterY)
            .clamp(0.02, .98)
            .toDouble();
        final collision = configuration.collisionAt(x, y);
        final candidate = object.copyWith(
          assetId: assetId,
          x: x,
          y: y,
          kind: configuration.kind,
          scale: configuration.scale,
          anchorX: configuration.anchorX,
          anchorY: configuration.anchorY,
          depthMode: configuration.depthMode,
          depthOffset: configuration.depthOffset,
          collision: collision,
          clearCollision: collision == null,
          blocksMovement: configuration.blocksMovement,
        );
        if (_fits(candidate, placed, resolvedWorldSize)) {
          resolved = candidate;
          break;
        }
      }
      placed.add(resolved);
    }
    return definition.copyWith(objects: placed);
  }

  static ScenarioAssetConfiguration _defaultConfigurationFor(
    String assetId,
    ScenarioObject placement,
  ) {
    final asset = scenarioAssetById(assetId);
    if (asset == null) {
      return ScenarioAssetConfiguration.fromObject(placement);
    }
    final blocksMovement = asset.blocksMovement;
    return ScenarioAssetConfiguration(
      scale: asset.objectKind == ScenarioObjectKind.building ? .8 : 1,
      kind: asset.objectKind,
      depthMode: ScenarioDepthMode.ySorted,
      collisionOffset: blocksMovement
          ? const ScenarioRect(-.02, -.06, .04, .08)
          : null,
      blocksMovement: blocksMovement,
    );
  }

  static bool _fits(
    ScenarioObject candidate,
    List<ScenarioObject> placed,
    Size worldSize,
  ) {
    if (!candidate.blocksMovement) return true;
    final collision = candidate.collisionRectIn(worldSize);
    if (collision == null) return true;
    if (collision.left < 0 ||
        collision.top < 0 ||
        collision.right > worldSize.width ||
        collision.bottom > worldSize.height) {
      return false;
    }
    for (final other in placed) {
      final otherCollision = other.collisionRectIn(worldSize);
      if (otherCollision != null &&
          other.blocksMovement &&
          collision.overlaps(otherCollision)) {
        return false;
      }
    }
    return true;
  }
}

class ScenarioValidationIssue {
  const ScenarioValidationIssue(this.messageEs, this.messageEn);

  final String messageEs;
  final String messageEn;

  String message(bool spanish) => spanish ? messageEs : messageEn;
}

class ScenarioValidator {
  const ScenarioValidator._();

  static List<ScenarioValidationIssue> validate(ScenarioDefinition definition) {
    final issues = <ScenarioValidationIssue>[];
    if (definition.id.trim().isEmpty || definition.name.trim().isEmpty) {
      issues.add(
        const ScenarioValidationIssue(
          'El escenario necesita un identificador y un nombre.',
          'The scenario needs an ID and a name.',
        ),
      );
    }
    if (!definition.worldSize.width.isFinite ||
        !definition.worldSize.height.isFinite ||
        definition.worldSize.width <= 0 ||
        definition.worldSize.height <= 0) {
      issues.add(
        const ScenarioValidationIssue(
          'El tamaño del escenario debe tener ancho y alto mayores que cero.',
          'The scenario world size must have a positive width and height.',
        ),
      );
    }
    final camera = definition.camera;
    if (!camera.minZoom.isFinite ||
        !camera.initialZoom.isFinite ||
        !camera.maxZoom.isFinite ||
        camera.minZoom < scenarioMinimumCameraZoom ||
        camera.minZoom > camera.initialZoom ||
        camera.initialZoom > camera.maxZoom ||
        camera.maxZoom > scenarioMaximumCameraZoom) {
      issues.add(
        const ScenarioValidationIssue(
          'Los límites de zoom del escenario no son válidos.',
          'The scenario zoom limits are invalid.',
        ),
      );
    }
    if (definition.groundAsset.trim().isEmpty) {
      issues.add(
        const ScenarioValidationIssue(
          'El fondo del escenario no está configurado.',
          'The scenario background is not configured.',
        ),
      );
    }
    final ids = <String>{};
    final placed = <ScenarioObject>[];
    for (final object in definition.objects) {
      if (object.id.trim().isEmpty || !ids.add(object.id)) {
        issues.add(
          const ScenarioValidationIssue(
            'Cada objeto necesita un identificador único.',
            'Each object needs a unique ID.',
          ),
        );
      }
      if (scenarioAssetById(object.assetId) == null) {
        issues.add(
          ScenarioValidationIssue(
            'No existe el recurso «${object.assetId}».',
            'The asset "${object.assetId}" is not registered.',
          ),
        );
      }
      for (final variant
          in definition.assetVariants[object.assetId]?.assetIds ??
              object.variantAssetIds) {
        if (scenarioAssetById(variant) == null) {
          issues.add(
            ScenarioValidationIssue(
              'No existe el recurso de variante «$variant».',
              'The variant asset "$variant" is not registered.',
            ),
          );
        }
      }
      if (!_normalized(object.x) || !_normalized(object.y)) {
        issues.add(
          ScenarioValidationIssue(
            '«${object.id}» queda fuera de los límites del escenario.',
            '"${object.id}" is outside the scenario bounds.',
          ),
        );
      }
      if (object.scale <= 0) {
        issues.add(
          ScenarioValidationIssue(
            '«${object.id}» tiene una escala no válida.',
            '"${object.id}" has an invalid scale.',
          ),
        );
      }
      final collision = object.collision;
      final collisionRect = object.collisionRectIn(definition.worldSize);
      if (collision != null &&
          (collision.width <= 0 ||
              collision.height <= 0 ||
              !collision.width.isFinite ||
              !collision.height.isFinite ||
              collisionRect == null ||
              !collisionRect.left.isFinite ||
              !collisionRect.top.isFinite ||
              !collisionRect.right.isFinite ||
              !collisionRect.bottom.isFinite ||
              collisionRect.left < 0 ||
              collisionRect.top < 0 ||
              collisionRect.right > definition.worldSize.width ||
              collisionRect.bottom > definition.worldSize.height)) {
        issues.add(
          ScenarioValidationIssue(
            'La colisión de «${object.id}» queda fuera del escenario.',
            'The collision area for "${object.id}" is outside the scenario.',
          ),
        );
      }
      if (collision != null &&
          object.blocksMovement &&
          !ScenarioGenerator._fits(object, placed, definition.worldSize)) {
        issues.add(
          ScenarioValidationIssue(
            'La colisión de «${object.id}» se superpone con otro objeto o una zona reservada.',
            'The collision for "${object.id}" overlaps another object or a reserved area.',
          ),
        );
      }
      placed.add(object);
    }

    return issues;
  }

  static bool _normalized(double value) =>
      value.isFinite && value >= 0 && value <= 1;
}
