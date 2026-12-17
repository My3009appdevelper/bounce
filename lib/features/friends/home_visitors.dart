import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pets/catalog/pet_catalog.dart';
import '../pets/scene/pet_roaming_actor.dart';

/// Ajustes de los visitantes de Home. Para cambiarlos basta con editar aquí y
/// volver a compilar.
abstract final class VisitorSettings {
  /// Cuántos amigos pueden estar paseando a la vez.
  static const maxVisitors = 10;

  /// Mascotas que trae cada uno.
  static const maxPets = 3;

  /// Cuánto se queda quien solo miró.
  static const stay = Duration(minutes: 5);

  /// Cuánto se queda quien recogió un globito o dejó regalo.
  static const longStay = Duration(minutes: 15);
}

/// Personajes con los que un jugador aparece en casa de sus amigos.
const visitorCharacters = [1, 2];

/// Tira de 6 cuadros cuadrados del personaje caminando.
String visitorAsset(int character) =>
    'assets/images/hogar/visitantes/visitante${_known(character)}_walk.webp';

int _known(int character) =>
    visitorCharacters.contains(character) ? character : visitorCharacters.first;

/// El personaje se mueve igual que una mascota, pero solo camina o se para.
PetDefinition visitorPet(int character) {
  final id = _known(character);
  final file = 'visitante${id}_walk';
  return PetDefinition(
    id: 'visitor_$id',
    nameEs: 'Visitante',
    nameEn: 'Visitor',
    folder: 'assets/images/hogar/visitantes',
    constructionFile: '$file.webp',
    constructionWidth: 1,
    constructionHeight: 1,
    frameIndex: 0,
    frameSize: 443,
    displaySize: 56,
    speed: 20,
    clips: {
      // El tercer cuadro es el de pie.
      PetAction.idle: PetClip(file, 1, 1, firstFrame: 2),
      PetAction.walk: PetClip(file, 6, .12),
    },
  );
}

/// Amigo que visitó mi casa y todavía no he visto pasar.
class FriendVisitor {
  const FriendVisitor({
    required this.username,
    this.userId = '',
    this.visitedAt = '',
    this.secondsLeft,
    this.character = 1,
    this.petPixels = const {},
    this.workingPetIds = const {},
  });

  FriendVisitor.fromJson(Map<String, dynamic> json)
    : username = json['username'] as String? ?? 'Player',
      userId = json['user_id'] as String? ?? '',
      visitedAt = json['visited_at'] as String? ?? '',
      secondsLeft = (json['seconds_left'] as num?)?.toDouble(),
      character = (json['character'] as num?)?.toInt() ?? 1,
      petPixels = {
        for (final entry in (json['pet_pixels'] as Map? ?? const {}).entries)
          if (entry.value is num)
            entry.key as String: (entry.value as num).toInt(),
      },
      workingPetIds = {
        for (final id in json['working_pet_ids'] as List? ?? const [])
          id as String,
      };

  final String username;
  final String userId;

  /// Distingue una visita de la siguiente.
  final String visitedAt;

  /// Cuánto le queda en casa según el servidor.
  final double? secondsLeft;
  final int character;
  final Map<String, int> petPixels;
  final Set<String> workingPetIds;

  String get key => userId.isEmpty ? username : userId;

  /// Hasta [VisitorSettings.maxPets] de sus mascotas, al azar.
  List<PetDefinition> pickPets(math.Random random) {
    final owned = [
      for (final pet in homePets)
        if (pet.levelAt(petPixels[pet.id] ?? 0) >= 1 &&
            !workingPetIds.contains(pet.id))
          pet,
    ]..shuffle(random);
    return owned.take(VisitorSettings.maxPets).toList();
  }
}

/// Mascota que acompaña a un visitante. Hace lo mismo que las de casa, pero si
/// se aleja de su dueño camina hasta alcanzarlo.
class VisitorPet {
  VisitorPet(this.actor);

  final PetRoamingActor actor;
  bool following = false;
}

/// Un visitante que está paseando por la casa con sus mascotas.
class HomeVisitor {
  HomeVisitor(
    this.key,
    this.username,
    this.actor, {
    required this.leavesAt,
    this.pets = const [],
  });

  final String key;
  final String username;
  final PetRoamingActor actor;
  final List<VisitorPet> pets;

  /// Hora a la que se va. Corre aunque no esté mirando Home.
  DateTime leavesAt;

  /// Segundos que lleva en pantalla y que le quedan.
  double age = 0;
  double secondsLeft = double.infinity;

  /// Por dónde ha pasado (sus pies): las mascotas lo siguen por ahí y así
  /// rodean los árboles igual que él.
  final List<Offset> trail = [];

  /// Aparece y se va desvaneciéndose.
  double get opacity => math
      .min(age, secondsLeft / HomeVisitors.fadeSeconds)
      .clamp(0, 1)
      .toDouble();
}

/// Los visitantes que hay ahora en Home. Avisa cuando llegan más; el
/// movimiento lo avanza la escena que los dibuja.
class HomeVisitors extends ChangeNotifier {
  HomeVisitors({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const fadeSeconds = 1.0;

  /// Distancia entre pies con la que una mascota deja lo que hace y va tras su
  /// dueño, y con la que vuelve a lo suyo.
  static const leash = 52.0;
  static const close = 26.0;

  /// Más rápido que el dueño para poder alcanzarlo.
  static const followSpeed = 34.0;
  static const _trailStep = 6.0;
  static const _trailLength = 80;

  final DateTime Function() _clock;
  final List<HomeVisitor> _visitors = [];

  List<HomeVisitor> get all => _visitors;

  /// Cuántos caben todavía.
  int get room => VisitorSettings.maxVisitors - _visitors.length;

  /// Suma a los que llegan; a los que ya están les pone su nueva hora de salida.
  void add(Iterable<FriendVisitor> visitors) {
    final now = _clock();
    _visitors.removeWhere((visitor) => !visitor.leavesAt.isAfter(now));
    var arrived = false;
    for (final visitor in visitors) {
      final seconds =
          visitor.secondsLeft ?? VisitorSettings.stay.inSeconds.toDouble();
      if (seconds <= 0) continue;
      final leavesAt = now.add(
        Duration(milliseconds: (seconds * 1000).round()),
      );
      final here = _visitors.where((other) => other.key == visitor.key);
      if (here.isNotEmpty) {
        here.first.leavesAt = leavesAt;
        continue;
      }
      if (room <= 0) continue;
      // La misma visita trae las mismas mascotas aunque se reabra la app.
      final seed = petRoamingActorSeed(
        '${visitor.key}|${visitor.visitedAt}',
        0,
      );
      final random = math.Random(seed);
      _visitors.add(
        HomeVisitor(
          visitor.key,
          visitor.username,
          PetRoamingActor(visitorPet(visitor.character), random: random),
          leavesAt: leavesAt,
          pets: [
            for (final (index, pet) in visitor.pickPets(random).indexed)
              VisitorPet(
                PetRoamingActor(
                  pet,
                  random: math.Random(
                    petRoamingActorSeed(pet.id, seed + index),
                  ),
                ),
              ),
          ],
        ),
      );
      arrived = true;
    }
    if (arrived) notifyListeners();
  }

  /// Coloca a los recién llegados en un punto libre del terreno.
  void place(
    Size world, {
    List<Rect> obstacles = const [],
    Rect? walkableBounds,
  }) {
    final occupied = [
      for (final visitor in _visitors)
        if (visitor.actor.initialized) visitor.actor.boundsIn(world),
    ];
    for (final visitor in _visitors) {
      if (visitor.actor.initialized) continue;
      occupied.add(
        visitor.actor.initializeInWorld(
          world,
          obstacles: obstacles,
          occupied: occupied,
          walkableBounds: walkableBounds,
        ),
      );
      final ownerFeet = _feet(visitor.actor, world);
      visitor.trail.add(ownerFeet);
      for (final (index, pet) in visitor.pets.indexed) {
        pet.actor.initializeInWorld(
          world,
          obstacles: obstacles,
          walkableBounds: walkableBounds,
        );
        _moveFeet(
          pet.actor,
          _spotBeside(ownerFeet, pet.actor, index, world, obstacles),
          world,
          walkableBounds,
        );
      }
    }
  }

  void update(
    double dt,
    Size world, {
    List<Rect> obstacles = const [],
    Rect? walkableBounds,
  }) {
    if (_visitors.isEmpty) return;
    place(world, obstacles: obstacles, walkableBounds: walkableBounds);
    final now = _clock();
    for (final visitor in _visitors) {
      visitor.age += dt;
      visitor.secondsLeft =
          visitor.leavesAt.difference(now).inMilliseconds / 1000;
      visitor.actor.update(
        dt,
        world,
        obstacles: obstacles,
        walkableBounds: walkableBounds,
      );
      final ownerFeet = _feet(visitor.actor, world);
      if ((ownerFeet - visitor.trail.last).distance >= _trailStep) {
        visitor.trail.add(ownerFeet);
        if (visitor.trail.length > _trailLength) visitor.trail.removeAt(0);
      }
      for (final pet in visitor.pets) {
        _updatePet(visitor, pet, dt, world, obstacles, walkableBounds);
      }
    }
    _visitors.removeWhere((visitor) => visitor.secondsLeft <= 0);
  }

  /// Toca a la mascota visitante que esté en [position]: reacciona como las de
  /// casa.
  void tap(Offset position, Size world) {
    for (final visitor in _visitors) {
      for (final pet in visitor.pets) {
        if (pet.actor.boundsIn(world).contains(position)) {
          pet.actor.tap();
          return;
        }
      }
    }
  }

  void _updatePet(
    HomeVisitor visitor,
    VisitorPet pet,
    double dt,
    Size world,
    List<Rect> obstacles,
    Rect? walkableBounds,
  ) {
    final actor = pet.actor;
    final feet = _feet(actor, world);
    final distance = (visitor.trail.last - feet).distance;
    final ownerDistance = (_feet(visitor.actor, world) - feet).distance;
    if (!pet.following && ownerDistance > leash) pet.following = true;
    if (pet.following && ownerDistance < close) {
      pet.following = false;
      // En el siguiente paso elige otra vez qué hacer.
      actor.elapsed = actor.duration;
    }
    if (!pet.following) {
      actor.update(
        dt,
        world,
        obstacles: obstacles,
        walkableBounds: walkableBounds,
      );
      return;
    }

    final radius = actor.renderSize(world) * .18;
    // El punto más reciente del dueño al que puede ir en línea recta.
    var target = _feet(visitor.actor, world);
    if (!_clear(feet, target, radius, obstacles)) {
      target = visitor.trail.reversed.firstWhere(
        (point) =>
            (point - feet).distance > 1 &&
            _clear(feet, point, radius, obstacles),
        orElse: () => visitor.trail.reduce(
          (a, b) => (a - feet).distance <= (b - feet).distance ? a : b,
        ),
      );
    }
    var way = target - feet;
    if (way.distance < .01) way = Offset(distance, 0);
    if (way.distance < .01) return;
    final step = math.min(followSpeed * dt, way.distance);
    // Si algo tapa el paso, lo bordea girando cada vez un poco más.
    for (final turn in const [0.0, .7, -.7, 1.4, -1.4, 2.2, -2.2]) {
      final direction = way.direction + turn;
      final next = feet + Offset.fromDirection(direction, step);
      if (_blocked(next, radius, obstacles)) continue;
      _moveFeet(actor, next, world, walkableBounds);
      actor
        ..directionX = math.cos(direction)
        ..directionY = math.sin(direction);
      if (actor.directionX.abs() > .05) actor.right = actor.directionX > 0;
      break;
    }
    if (actor.action != PetAction.walk) {
      actor
        ..action = PetAction.walk
        ..elapsed = 0;
    }
    actor
      ..elapsed += dt
      ..duration = double.infinity;
  }

  /// Un lugar libre junto al dueño para aparecer con él.
  Offset _spotBeside(
    Offset owner,
    PetRoamingActor pet,
    int index,
    Size world,
    List<Rect> obstacles,
  ) {
    final radius = pet.renderSize(world) * .18;
    for (var attempt = 0; attempt < 8; attempt++) {
      final spot =
          owner +
          Offset.fromDirection(
            index * 2 * math.pi / VisitorSettings.maxPets +
                attempt * math.pi / 4,
            close,
          );
      if (!_blocked(spot, radius, obstacles)) return spot;
    }
    return owner;
  }

  static Offset _feet(PetRoamingActor actor, Size world) {
    final size = actor.renderSize(world);
    return Offset(actor.x + size / 2, actor.y + size - size * .18);
  }

  static void _moveFeet(
    PetRoamingActor actor,
    Offset feet,
    Size world,
    Rect? walkableBounds,
  ) {
    final size = actor.renderSize(world);
    final area = walkableBounds?.intersect(Offset.zero & world);
    final bounds = area ?? (Offset.zero & world);
    actor
      ..x = (feet.dx - size / 2)
          .clamp(bounds.left, math.max(bounds.left, bounds.right - size))
          .toDouble()
      ..y = (feet.dy - size + size * .18)
          .clamp(bounds.top, math.max(bounds.top, bounds.bottom - size))
          .toDouble();
  }

  static bool _blocked(Offset feet, double radius, List<Rect> obstacles) =>
      obstacles.any((obstacle) => obstacle.inflate(radius).contains(feet));

  static bool _clear(
    Offset from,
    Offset to,
    double radius,
    List<Rect> obstacles,
  ) {
    final samples = math.max(1, ((to - from).distance / 4).ceil());
    for (var i = 1; i <= samples; i++) {
      if (_blocked(Offset.lerp(from, to, i / samples)!, radius, obstacles)) {
        return false;
      }
    }
    return true;
  }
}
