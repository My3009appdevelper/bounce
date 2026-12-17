import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../factory/domain/progress.dart';
import '../../floors/game_floor_catalog.dart';
import '../../gacha/domain/floor_orbs.dart';
import '../../gacha/domain/gacha.dart';
import '../../materials/domain/home_material.dart';
import '../../shop/domain/building_shop_catalog.dart';
import 'home_object_catalog.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../factory/domain/special_ball_balance.dart';
import '../../pets/domain/pet_balance.dart';

/// Una bola de Mascotas: la súper bola de un producto ([art]) o el orbe de un
/// piso ([orb]).
class HomeSpecialBall {
  const HomeSpecialBall({
    required this.floorId,
    required this.level,
    this.art,
    this.orb,
    this.ballIds = const [],
  }) : assert((art == null) != (orb == null));

  final String floorId;
  final PixelArt? art;
  final OrbPull? orb;

  String get id => orb == null ? art!.id : 'orb:${orb!.floorId}';
  final int level;
  final List<String> ballIds;

  // Cantidad de bolas originales que representa.
  int get equivalentBalls => SpecialBallBalance.requiredBalls(level);

  // Tamaño visual.
  double get sizeMultiplier => SpecialBallBalance.sizeAt(level);

  // Velocidad de movimiento.
  double get speed => SpecialBallBalance.speedAt(level);

  // Capacidad de construcción por impacto.
  int get value => SpecialBallBalance.valueAt(level);
}

typedef HomeBallKey = ({String floorId, String artId, int level, int index});

class HomeSimulation {
  /// [objects] son las construcciones locales; por defecto, todo el catálogo.
  HomeSimulation(
    this.progress, {
    this.objects = homeUnlockableObjects,
    math.Random? random,
    this.goldChance = MaterialBalance.goldChance,
  }) : _random = random ?? math.Random() {
    progress.unlockPetsWithShards();
    for (final pet in homePets) {
      final pixels = progress.homeConstruction(pet.id);
      _construction[pet.id] = ValueNotifier<int>(pixels);
      if (pet.levelAt(pixels) >= 1) _unlocked.add(pet.id);
    }
    for (final object in objects) {
      final pixels = progress.homeObjectConstruction(object.assetId);
      _homeObjectConstruction[object.assetId] = ValueNotifier<int>(pixels);
      final pet = object.pet;
      if (pet != null && isUnlocked(pet) && pixels >= object.requiredPixels) {
        _unlockedHomeObjectAssetIds.add(object.assetId);
      }
    }
    _refreshMaterialBubbles();
  }
  final Progress progress;
  final List<HomeUnlockableObjectDefinition> objects;
  final math.Random _random;

  /// Probabilidad de que el globito de una mascota traiga oro.
  final double goldChance;

  /// Sube cada vez que alguna mascota suelta material (refresca los contadores).
  final materialsChanged = ValueNotifier<int>(0);

  /// Material listo para recoger sobre cada mascota en casa (id de mascota ->
  /// material). Es lo que dibuja Home como globitos.
  final materialBubbles = ValueNotifier<Map<String, HomeMaterial>>(const {});

  /// Si el panel de materiales está desplegado (solo de esta sesión).
  final materialsPanelOpen = ValueNotifier<bool>(true);

  /// Boost de Construcciones: multiplica los px/s con que las mascotas levantan
  /// las construcciones locales (no el nivel de la mascota).
  double constructionMultiplier = 1;

  /// Resto fraccionario de píxeles de cada mascota (los px/s no son enteros).
  final _constructionCarry = <String, double>{};
  final roster = ValueNotifier<int>(0);
  final repaint = ValueNotifier<int>(0);
  final _construction = <String, ValueNotifier<int>>{};
  final _unlocked = <String>{};
  final _homeObjectConstruction = <String, ValueNotifier<int>>{};
  final _unlockedHomeObjectAssetIds = <String>{};
  final _workingCommunityPetIds = <String>{};
  final unlockedPets = ValueNotifier<int>(0);

  /// Sube con cada boleto abierto: cambian pedazos o estrellas.
  final gachaPulls = ValueNotifier<int>(0);
  final unlockedHomeObjects = ValueNotifier<int>(0);
  late final homeLandExpansionLevel = ValueNotifier<int>(
    progress.homeLandExpansionLevel,
  );
  ValueNotifier<int> constructionFor(PetDefinition pet) =>
      _construction[pet.id]!;
  ValueNotifier<int> homeObjectConstructionFor(String assetId) =>
      _homeObjectConstruction[assetId]!;
  bool isUnlocked(PetDefinition pet) => _unlocked.contains(pet.id);
  bool isHomeObjectUnlocked(String assetId) =>
      _unlockedHomeObjectAssetIds.contains(assetId);
  Set<String> get unlockedHomeObjectAssetIds =>
      Set.unmodifiable(_unlockedHomeObjectAssetIds);

  /// Todo lo que se puede poner en Home además de lo comunitario: los objetos
  /// ya construidos y lo comprado en la Tienda.
  Set<String> get placeableAssetIds => {
    ..._unlockedHomeObjectAssetIds,
    ...progress.boughtBuildings.keys,
  };

  /// Material que llega de fuera de casa (visitas y regalos de amigos).
  void receiveMaterial(HomeMaterial material, int amount) {
    progress.addMaterial(material, amount);
    materialsChanged.value++;
  }

  /// Lo que da el globito de [pet] al visitar a un amigo: lo mismo que soltaría
  /// la mía a su nivel. Sin esa mascota, como una de nivel 1 (1 o 2).
  int visitMaterialAmount(PetDefinition pet) => _materialAmount(
    pet,
    math.max(1, pet.levelAt(progress.homeConstruction(pet.id))),
  );

  /// Lo que suelta [pet] a [level], con el extra de sus estrellas.
  int _materialAmount(PetDefinition pet, int level) =>
      (MaterialBalance.rollAmount(level, _random) * progress.petStarBonus(pet))
          .round();

  /// Abre un boleto de gacha. La mascota nueva aparece en casa de una vez.
  GachaPull? openTicket() {
    final pull = progress.openTicket(_random);
    if (pull == null) return null;
    final pet = pull.pet;
    constructionFor(pet).value = progress.homeConstruction(pet.id);
    if (progress.ownsPet(pet) && _unlocked.add(pet.id)) unlockedPets.value++;
    gachaPulls.value++;
    _refreshMaterialBubbles();
    repaint.value++;
    return pull;
  }

  /// Entrega las mascotas VIP que falten; `true` si dio alguna.
  bool grantVipPet() {
    if (!progress.unlockVipPet()) return false;
    for (final pet in homePets) {
      if (!pet.vip) continue;
      constructionFor(pet).value = progress.homeConstruction(pet.id);
      if (_unlocked.add(pet.id)) unlockedPets.value++;
    }
    _refreshMaterialBubbles();
    repaint.value++;
    return true;
  }

  /// Compra una copia en la Tienda pagando con materiales.
  bool buyBuilding(ShopBuilding building) {
    if (!progress.buyBuilding(building)) return false;
    materialsChanged.value++;
    return true;
  }

  void initializeHomeLandProgress(int level) {
    progress.initializeHomeLandProgress(level);
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
  }

  void migrateHomeLandProgress({
    required int level,
    required int purchasedExpansionCount,
  }) {
    progress.migrateHomeLandProgress(
      level: level,
      purchasedExpansionCount: purchasedExpansionCount,
    );
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
  }

  bool buyHomeLandExpansion({required int maxLevel}) {
    if (!progress.buyHomeLandExpansion(maxLevel: maxLevel)) return false;
    homeLandExpansionLevel.value = progress.homeLandExpansionLevel;
    repaint.value++;
    return true;
  }

  void setWorkingCommunityPetIds(Set<String> petIds) {
    if (_workingCommunityPetIds.length == petIds.length &&
        _workingCommunityPetIds.containsAll(petIds)) {
      return;
    }
    _workingCommunityPetIds
      ..clear()
      ..addAll(petIds);
    _refreshMaterialBubbles();
  }

  Size area = Size.zero;
  double seconds = 0;
  List<HomeSpecialBall> balls = [];
  List<HomeBallKey> keys = [];
  List<({Offset start, Offset velocity})> paths = [];

  static double corralHeight(Size size) =>
      math.min(size.height * .45, size.width * 941 / 1671 + 8);

  static Size corralFrame(Size size) {
    final width = math.max(
      0.0,
      math.min(size.width - 8, (corralHeight(size) - 8) * 1671 / 941),
    );
    return Size(width, width * 941 / 1671);
  }

  static Size corralArea(Size size) {
    final frame = corralFrame(size);
    return Size(frame.width * (1 - 420 / 1671), frame.height * (1 - 420 / 941));
  }

  static double diameterFor(int level, Size area) => math.min(
    SpecialBallBalance.diameterAt(level),
    math.min(area.width, area.height),
  );

  /// [dt] mueve las bolas especiales (que suben el nivel de las mascotas).
  /// [workSeconds] es el tiempo real que las mascotas llevan trabajando en sus
  /// camas; por defecto es [dt].
  void advance(double dt, {double? workSeconds}) {
    if (dt <= 0 || !dt.isFinite) {
      return;
    }

    final next = _collectBalls();
    final nextKeys = [
      for (final (index, ball) in next.indexed)
        (
          floorId: ball.floorId,
          artId: ball.id,
          level: ball.level,
          index: index,
        ),
    ];
    final changed =
        nextKeys.length != keys.length ||
        nextKeys.indexed.any((entry) => entry.$2 != keys[entry.$1]);
    if (changed) {
      balls = next;
      keys = nextKeys;
      paths = keys.map(pathFor).toList(growable: false);
      roster.value++;
    }
    final impactsByFloor = {
      for (final floor in gameFloorDefinitions)
        floor.id: area.isEmpty
            ? 0
            : impactValue(area, seconds, seconds + dt, floorId: floor.id),
    };
    // Una mascota en una obra comunitaria no está en Mascotas ni en Home: ni
    // ella ni su cama avanzan hasta que regrese.
    final progressingPetsByFloor = {
      for (final floor in gameFloorDefinitions)
        floor.id: [
          for (final pet in floor.pets)
            if (isUnlocked(pet) && !_workingCommunityPetIds.contains(pet.id))
              pet,
        ],
    };
    final petsInHome = {
      for (final floor in gameFloorDefinitions)
        for (final pet in floor.pets)
          if (isUnlocked(pet) && !_workingCommunityPetIds.contains(pet.id))
            pet.id,
    };

    seconds += dt;
    for (final floor in gameFloorDefinitions) {
      final value = impactsByFloor[floor.id] ?? 0;
      if (value <= 0) continue;

      // Solo suben de nivel las que se tienen; se consiguen con boletos.
      for (final pet in progressingPetsByFloor[floor.id]!) {
        progress.creditHomeConstruction(pet.id, value, pet.basePixels);
        constructionFor(pet).value = progress.homeConstruction(pet.id);
      }
    }

    _buildHomeObjects(workSeconds ?? dt, petsInHome);
    _dropMaterials(workSeconds ?? dt, petsInHome);
    repaint.value++;
  }

  /// Objetos de materiales que están colocados en alguna distribución de Home
  /// (por id de catálogo). Solo producen los que además están desbloqueados.
  final _placedMaterialObjects = <String>{};

  void setPlacedMaterialObjects(Set<String> assetIds) {
    if (_placedMaterialObjects.length == assetIds.length &&
        _placedMaterialObjects.containsAll(assetIds)) {
      return;
    }
    _placedMaterialObjects
      ..clear()
      ..addAll(assetIds);
    _refreshMaterialBubbles();
  }

  bool _objectProduces(String assetId) =>
      _placedMaterialObjects.contains(assetId) &&
      isHomeObjectUnlocked(assetId) &&
      MaterialBalance.materialOfObject(assetId) != null;

  /// Cada mascota en casa, y cada objeto de materiales colocado, prepara su
  /// material cada cierto tiempo y lo muestra en un globito. El material no
  /// entra al contador hasta que el jugador lo recoge ([collectMaterial]). Cada
  /// fuente guarda solo uno: mientras el globito siga ahí no prepara otro, así
  /// que lo que no se recoge no se acumula. Las mascotas que trabajan en
  /// Comunidad no preparan nada.
  void _dropMaterials(double seconds, Set<String> petsInHome) {
    if (seconds <= 0 || !seconds.isFinite) return;
    final objects = {
      for (final assetId in _placedMaterialObjects)
        if (_objectProduces(assetId)) assetId,
    };
    progress.removeMaterialTimersWhere(
      (id) => !petsInHome.contains(id) && !objects.contains(id),
    );

    var prepared = false;
    for (final petId in petsInHome) {
      final pet = petForId(petId);
      final rarity = MaterialBalance.rarityOf(petId);
      final material = MaterialBalance.materialOf(petId);
      if (pet == null || rarity == null || material == null) continue;
      final level = pet.levelAt(progress.homeConstruction(petId));
      prepared |= _advanceSource(
        petId,
        seconds,
        () => _random.nextDouble() < goldChance ? HomeMaterial.oro : material,
        rollSeconds: () => MaterialBalance.rollSeconds(rarity, level, _random),
        rollAmount: () => _materialAmount(pet, level),
      );
    }
    for (final assetId in objects) {
      prepared |= _advanceSource(
        assetId,
        seconds,
        () => MaterialBalance.materialOfObject(assetId)!,
        rollSeconds: () => MaterialBalance.rollObjectSeconds(_random),
        rollAmount: () => MaterialBalance.objectAmount,
      );
    }
    if (prepared) _refreshMaterialBubbles();
  }

  /// Avanza el tiempo de una fuente y, si se cumple, deja su material listo.
  /// Devuelve `true` si apareció un globito nuevo.
  bool _advanceSource(
    String sourceId,
    double seconds,
    HomeMaterial Function() material, {
    required double Function() rollSeconds,
    required int Function() rollAmount,
  }) {
    if (progress.pendingMaterial(sourceId) != null) return false;
    final remaining =
        (progress.materialTimer(sourceId) ?? rollSeconds()) - seconds;
    if (remaining > 0) {
      progress.setMaterialTimer(sourceId, remaining);
      return false;
    }
    progress.setMaterialTimer(sourceId, null);
    progress.setPendingMaterial(
      sourceId,
      PendingMaterial(material(), rollAmount()),
    );
    return true;
  }

  /// El jugador toca el globito (o la mascota): el material pasa al contador y
  /// la fuente empieza a preparar el siguiente. [sourceId] es el id de una
  /// mascota o de un objeto colocado. Devuelve `false` si no había nada que
  /// recoger.
  bool collectMaterial(String sourceId) {
    final pending = progress.pendingMaterial(sourceId);
    if (pending == null) return false;
    final pet = petForId(sourceId);
    final double nextSeconds;
    if (pet != null) {
      final rarity = MaterialBalance.rarityOf(sourceId);
      if (rarity == null || !_isInHome(pet)) return false;
      final level = pet.levelAt(progress.homeConstruction(sourceId));
      nextSeconds = MaterialBalance.rollSeconds(rarity, level, _random);
    } else {
      if (!_objectProduces(sourceId)) return false;
      nextSeconds = MaterialBalance.rollObjectSeconds(_random);
    }

    if (pending.material == HomeMaterial.oro) {
      progress.collectBubbleGold();
    } else {
      progress.addMaterial(pending.material, pending.amount);
    }
    progress.setPendingMaterial(sourceId, null);
    progress.setMaterialTimer(sourceId, nextSeconds);
    materialsChanged.value++;
    _refreshMaterialBubbles();
    return true;
  }

  /// Una mascota se ve si está en casa; un objeto, si está colocado.
  bool _bubbleVisible(String sourceId) => switch (petForId(sourceId)) {
    final pet? => _isInHome(pet),
    null => _objectProduces(sourceId),
  };

  bool _isInHome(PetDefinition pet) =>
      isUnlocked(pet) && !_workingCommunityPetIds.contains(pet.id);

  /// Globitos que se ven ahora: los de las mascotas que están en casa y los de
  /// los objetos colocados.
  void _refreshMaterialBubbles() {
    final next = <String, HomeMaterial>{
      for (final entry in progress.pendingMaterials.entries)
        if (_bubbleVisible(entry.key)) entry.key: entry.value.material,
    };
    final current = materialBubbles.value;
    if (next.length == current.length &&
        next.entries.every((entry) => current[entry.key] == entry.value)) {
      return;
    }
    materialBubbles.value = Map.unmodifiable(next);
  }

  bool _isComplete(HomeUnlockableObjectDefinition object) =>
      progress.homeObjectConstruction(object.assetId) >= object.requiredPixels;

  /// La construcción que [pet] está levantando ahora: la primera de las suyas
  /// que aún no termina, o `null` si no le queda ninguna.
  HomeUnlockableObjectDefinition? currentConstructionOf(PetDefinition pet) {
    for (final object in objects) {
      if (object.petId == pet.id && !_isComplete(object)) return object;
    }
    return null;
  }

  /// Si alguna mascota está levantando ahora una construcción local (hoy, su
  /// cama): desbloqueada, en casa y con la obra sin terminar. Decide si tiene
  /// sentido ofrecer el boost.
  bool get hasConstructionUnderway => homePets.any(
    (pet) =>
        isUnlocked(pet) &&
        !_workingCommunityPetIds.contains(pet.id) &&
        currentConstructionOf(pet) != null,
  );

  /// Las construcciones locales las levantan las mascotas, no las bolas
  /// especiales. Cada mascota desbloqueada y en casa aporta sus px/s (según su
  /// nivel) a **sus propios** objetos, uno a la vez y en orden: tener más
  /// objetos no le da más producción. Lo que sobra al terminar uno pasa al
  /// siguiente.
  void _buildHomeObjects(double seconds, Set<String> petsInHome) {
    if (seconds <= 0 || !seconds.isFinite) return;

    for (final petId in petsInHome) {
      final pet = petForId(petId);
      if (pet == null || currentConstructionOf(pet) == null) continue;

      final level = pet.levelAt(progress.homeConstruction(pet.id));
      final carried =
          (_constructionCarry[pet.id] ?? 0) +
          PetBalance.rateForLevel(level) *
              progress.petStarBonus(pet) *
              constructionMultiplier *
              seconds;
      var available = carried.floor();
      _constructionCarry[pet.id] = carried - available;

      while (available > 0) {
        final object = currentConstructionOf(pet);
        if (object == null) break;
        final missing =
            object.requiredPixels -
            progress.homeObjectConstruction(object.assetId);
        final given = math.min(available, missing);
        available -= given;

        progress.creditHomeObjectConstruction(
          object.assetId,
          given,
          object.requiredPixels,
        );
        final pixels = progress.homeObjectConstruction(object.assetId);
        _homeObjectConstruction[object.assetId]!.value = pixels;
        if (pixels >= object.requiredPixels &&
            _unlockedHomeObjectAssetIds.add(object.assetId)) {
          unlockedHomeObjects.value++;
        }
      }
    }
  }

  void dispose() {
    repaint.dispose();
    gachaPulls.dispose();
    for (final notifier in _construction.values) {
      notifier.dispose();
    }
    for (final notifier in _homeObjectConstruction.values) {
      notifier.dispose();
    }
    unlockedPets.dispose();
    unlockedHomeObjects.dispose();
    materialsChanged.dispose();
    materialsPanelOpen.dispose();
    materialBubbles.dispose();
    homeLandExpansionLevel.dispose();
    roster.dispose();
  }

  List<HomeSpecialBall> availableBalls() => _collectBalls();

  List<HomeSpecialBall> _collectBalls() {
    final result = <HomeSpecialBall>[];

    for (final gameFloor in gameFloorDefinitions) {
      final selectedArtIds = gameFloor.specialBallArtIds.toSet();
      if (selectedArtIds.isEmpty) continue;
      // Se miran todos los pisos: tras cosechar, los de arriba vuelven a
      // cerrarse pero sus bolas se quedan.
      final counts = <PixelArt, int>{
        for (final art in progress.artworks)
          if (selectedArtIds.contains(art.id))
            if (progress.specialUnitsOf(art) case final units when units > 0)
              art: units,
      };

      for (final entry in counts.entries) {
        final unitIds = [
          for (var index = 0; index < entry.value; index++)
            '${gameFloor.id}:${entry.key.id}:unit:$index',
        ];
        final levels = SpecialBallBalance.merge(unitIds.length);
        var cursor = 0;

        for (final level in levels) {
          final required = SpecialBallBalance.requiredBalls(level);
          result.add(
            HomeSpecialBall(
              floorId: gameFloor.id,
              art: entry.key,
              level: level,
              ballIds: unitIds.sublist(cursor, cursor + required),
            ),
          );
          cursor += required;
        }
      }
    }

    for (final entry in progress.floorOrbs.entries) {
      final definition = floorOrbById(entry.key);
      if (definition == null || entry.value <= 0) continue;
      final orb = OrbPull(definition: definition, copies: entry.value);
      result.add(
        HomeSpecialBall(
          floorId: entry.key,
          orb: orb,
          level: orb.tier.index + 1,
          ballIds: ['orb:${entry.key}'],
        ),
      );
    }

    return result;
  }

  List<HomeSpecialBall> ballsForFloor(String floorId) => [
    for (final ball in balls)
      if (ball.floorId == floorId) ball,
  ];

  List<HomeBallKey> keysForFloor(String floorId) => [
    for (final key in keys)
      if (key.floorId == floorId) key,
  ];

  static ({Offset start, Offset velocity}) pathFor(HomeBallKey key) {
    final random = math.Random(
      Object.hash(key.artId, key.level, key.index, 67),
    );

    final level = key.level;

    final speed = SpecialBallBalance.speedAt(level);

    return (
      start: Offset(random.nextDouble(), random.nextDouble()),
      velocity: Offset.fromDirection(random.nextDouble() * 2 * math.pi, speed),
    );
  }

  // Count every wall crossing of the same reflected trajectory used to paint.
  int impactValue(Size area, double from, double to, {String? floorId}) {
    if (to <= from) return 0;
    var total = 0;
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      if (floorId != null && key.floorId != floorId) continue;
      final diameter = diameterFor(key.level, area);
      final path = paths[i];
      int crossings(double length, double start, double velocity) {
        if (length <= 0 || velocity == 0) return 0;
        final a = start + velocity * from / length;
        final b = start + velocity * to / length;
        return velocity > 0 ? b.floor() - a.floor() : a.ceil() - b.ceil();
      }

      final hits =
          crossings(area.width - diameter, path.start.dx, path.velocity.dx) +
          crossings(area.height - diameter, path.start.dy, path.velocity.dy);
      total += hits * SpecialBallBalance.valueAt(key.level);
    }
    return total;
  }

  static double reflect(double position, double length) {
    if (length <= 0) return 0;
    final folded = position % (2 * length);
    return folded <= length ? folded : 2 * length - folded;
  }
}
