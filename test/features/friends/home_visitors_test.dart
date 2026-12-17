import 'package:bounce_ball/shared/widgets/game_icons.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bounce_ball/features/friends/home_visitors.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:bounce_ball/features/pets/scene/pet_roaming_actor.dart';
import 'package:bounce_ball/features/profile/presentation/character_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _world = Size(360, 640);
const _land = Rect.fromLTWH(60, 120, 240, 360);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('las dos tiras están en la app y tienen 6 cuadros cuadrados', () async {
    for (final character in visitorCharacters) {
      final data = await rootBundle.load(visitorAsset(character));
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      expect(image.height, visitorPet(character).frameSize);
      expect(image.width, image.height * 6);
      image.dispose();
      codec.dispose();
    }
  });

  test('caben los que dicen los ajustes', () {
    final visitors = HomeVisitors()
      ..add([
        for (var i = 0; i < VisitorSettings.maxVisitors + 2; i++)
          FriendVisitor(username: 'amigo $i'),
      ]);
    expect(visitors.all, hasLength(VisitorSettings.maxVisitors));
    expect(visitors.room, 0);
  });

  test('pasean dentro del terreno, solo caminan o se paran, y se van', () {
    var now = DateTime(2026);
    final visitors = HomeVisitors(clock: () => now)
      ..add(const [
        FriendVisitor(username: 'Max', character: 2, secondsLeft: 60),
      ]);
    visitors.place(_world, walkableBounds: _land);
    final visitor = visitors.all.single;
    expect(visitor.opacity, 0);

    void step() {
      now = now.add(const Duration(milliseconds: 50));
      visitors.update(.05, _world, walkableBounds: _land);
    }

    for (var time = 0.0; time < 59; time += .05) {
      step();
      final bounds = visitor.actor.boundsIn(_world);
      expect(bounds.left, greaterThanOrEqualTo(_land.left - .01));
      expect(bounds.top, greaterThanOrEqualTo(_land.top - .01));
      expect(bounds.right, lessThanOrEqualTo(_land.right + .01));
      expect(bounds.bottom, lessThanOrEqualTo(_land.bottom + .01));
      expect(visitor.actor.action, anyOf(PetAction.idle, PetAction.walk));
      if (time > 2 && time < 55) expect(visitor.opacity, 1);
    }
    for (var i = 0; i < 40; i++) {
      step();
    }

    expect(visitors.all, isEmpty);
    expect(visitors.room, VisitorSettings.maxVisitors);
  });

  test('el tiempo corre aunque no se mire y se puede alargar', () {
    var now = DateTime(2026);
    final visitors = HomeVisitors(clock: () => now);
    const max = FriendVisitor(username: 'Max', userId: 'u1', secondsLeft: 300);
    visitors.add(const [max]);

    // Recogió algo: el servidor le da más tiempo, sin duplicarlo.
    visitors.add(const [
      FriendVisitor(username: 'Max', userId: 'u1', secondsLeft: 900),
    ]);
    expect(visitors.all, hasLength(1));

    now = now.add(const Duration(minutes: 10));
    visitors.update(.05, _world);
    expect(visitors.all, hasLength(1));

    now = now.add(const Duration(minutes: 6));
    visitors.update(.05, _world);
    expect(visitors.all, isEmpty);
  });

  test('la misma visita trae las mismas mascotas al reabrir', () {
    final visitor = FriendVisitor(
      username: 'Max',
      userId: 'u1',
      visitedAt: '2026-12-16T10:00:00Z',
      petPixels: {for (final pet in homePets) pet.id: 1 << 30},
    );
    List<String> pets() => [
      for (final pet in (HomeVisitors()..add([visitor])).all.single.pets)
        pet.actor.pet.id,
    ];

    expect(pets(), pets());
  });

  test('llega con 3 de sus mascotas, sin las que no tiene o trabajan', () {
    final pixels = {for (final pet in homePets) pet.id: 1 << 30};
    final visitors = HomeVisitors()
      ..add([FriendVisitor(username: 'Max', petPixels: pixels)]);
    expect(visitors.all.single.pets, hasLength(3));

    final few = FriendVisitor(
      username: 'Luna',
      petPixels: {homePets[0].id: 1 << 30, homePets[1].id: 1 << 30},
      workingPetIds: {homePets[1].id},
    );
    expect(few.pickPets(math.Random(1)), [homePets[0]]);
  });

  test('sus mascotas no se le separan ni saltan ni cruzan objetos', () {
    const obstacles = [
      Rect.fromLTWH(150, 260, 60, 30),
      Rect.fromLTWH(90, 380, 40, 24),
      Rect.fromLTWH(220, 180, 36, 24),
    ];
    final pixels = {for (final pet in homePets) pet.id: 1 << 30};
    Offset feet(PetRoamingActor actor) {
      final size = actor.renderSize(_world);
      return Offset(actor.x + size / 2, actor.y + size * .82);
    }

    for (var trial = 0; trial < 20; trial++) {
      final visitors = HomeVisitors()
        ..add([FriendVisitor(username: 'amigo $trial', petPixels: pixels)]);
      visitors.place(_world, obstacles: obstacles, walkableBounds: _land);
      final visitor = visitors.all.single;
      var far = 0.0;
      for (var time = 0.0; time < 59; time += .05) {
        final before = [for (final pet in visitor.pets) feet(pet.actor)];
        visitors.update(
          .05,
          _world,
          obstacles: obstacles,
          walkableBounds: _land,
        );
        for (final (index, pet) in visitor.pets.indexed) {
          final now = feet(pet.actor);
          // Un paso, nunca un salto.
          expect((now - before[index]).distance, lessThan(2.5));
          far = math.max(far, (now - feet(visitor.actor)).distance);
          expect(
            obstacles.any(
              (obstacle) =>
                  obstacle.contains(now) && !obstacle.contains(before[index]),
            ),
            isFalse,
          );
        }
      }
      expect(far, lessThan(110), reason: 'visita $trial');
    }
  });

  testWidgets('en Perfil se elige el personaje', (tester) async {
    var selected = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CharacterSelector(
              selected: selected,
              spanish: true,
              onSelected: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('profile-character-2')));
    await tester.pump();

    expect(selected, 2);
    expect(find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.check,
      ), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
