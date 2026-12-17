import 'dart:math' as math;

import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/friends/friend_home_screen.dart';
import 'package:bounce_ball/features/friends/friends_repository.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/materials/domain/home_material.dart';
import 'package:bounce_ball/features/pets/catalog/pet_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVisit extends FriendsRepository {
  _FakeVisit(this.visit);

  final FriendVisit visit;
  var gifts = 0;

  @override
  Future<FriendHome> home(String userId) async =>
      FriendHome(username: 'Max', visit: visit);

  @override
  Future<void> leaveGift(String userId) async => gifts++;
}

Widget _app(_FakeVisit friends) => MaterialApp(
  locale: const Locale('es'),
  supportedLocales: const [Locale('es'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: FriendHomeScreen(
    friend: const FriendPlayer(userId: 'u2', username: 'Max'),
    repository: friends,
    simulation: HomeSimulation(Progress()),
    onProgressChanged: () {},
  ),
);

void main() {
  test('globitos: tres como máximo y sin repetir los recogidos', () {
    List<String> pick(FriendVisit visit) => [
      for (final pet in visitBubblePets(homePets, visit, math.Random(1)))
        pet.id,
    ];

    expect(pick(const FriendVisit(canReward: true)), hasLength(3));
    expect(pick(const FriendVisit()), isEmpty);

    final first = homePets.first.id;
    final left = pick(FriendVisit(canReward: true, collected: {first}));
    expect(left, hasLength(2));
    expect(left, isNot(contains(first)));
  });

  test('sin esa mascota el globito da 1 o 2; con nivel alto da más', () {
    final pet = homePets.first;
    final empty = HomeSimulation(Progress(), random: math.Random(1));
    for (var i = 0; i < 40; i++) {
      expect(empty.visitMaterialAmount(pet), inInclusiveRange(1, 2));
    }

    var pixels = 1;
    while (pet.levelAt(pixels) < MaterialBalance.maxLevel) {
      pixels *= 2;
    }
    final progress = Progress()..creditHomeConstruction(pet.id, pixels, pixels);
    final strong = HomeSimulation(progress, random: math.Random(1));
    // 13 a 15 del nivel tope.
    expect(strong.visitMaterialAmount(pet), inInclusiveRange(13, 15));
  });

  testWidgets('se puede dejar un solo regalo', (tester) async {
    final friends = _FakeVisit(const FriendVisit(canReward: true));
    await tester.pumpWidget(_app(friends));
    await tester.pump();

    await tester.tap(find.text('Dejar regalo'));
    await tester.pump();

    expect(friends.gifts, 1);
    expect(find.text('Dejar regalo'), findsNothing);
    expect(find.text('Regalo de hoy entregado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin visitas con premio no hay botón de regalo', (tester) async {
    await tester.pumpWidget(_app(_FakeVisit(const FriendVisit())));
    await tester.pump();

    expect(find.text('Dejar regalo'), findsNothing);
    expect(find.textContaining('Hoy ya no hay premios'), findsOneWidget);
  });
}
