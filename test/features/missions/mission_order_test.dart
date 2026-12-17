import 'dart:math' as math;

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:bounce_ball/features/missions/presentation/mission_board.dart';
import 'package:flutter_test/flutter_test.dart';

List<(MissionGoal, int, String)> _list(List<Mission> missions) => [
  for (final m in missions)
    (
      m.goal,
      m.target,
      m.ticket
          ? 'boleto'
          : m.gold > 0
          ? '${m.gold} oro'
          : m.diamonds > 0
          ? '${m.diamonds} diamantes'
          : m.building ?? 'autos',
    ),
];

void main() {
  test('la Frutería sigue el orden acordado', () {
    expect(_list(fruitShopMissions), const [
      (MissionGoal.balls, 5, '25 oro'),
      (MissionGoal.fruits, 1, 'boleto'),
      (MissionGoal.pets, 1, '100 oro'),
      (MissionGoal.sold, 30, 'autos'),
      (MissionGoal.fruits, 3, 'boleto'),
      (MissionGoal.sold, 300, '5000 oro'),
      (MissionGoal.balls, 200, 'boleto'),
      (MissionGoal.pets, 3, '10 diamantes'),
      (MissionGoal.fruits, 6, 'cerca_ramas'),
      (MissionGoal.fruits, 9, 'boleto'),
      (MissionGoal.sold, 800, '10 diamantes'),
      (MissionGoal.fruits, 12, 'boleto'),
      (MissionGoal.sold, 1500, '10 diamantes'),
      (MissionGoal.fruits, 15, 'boleto'),
    ]);
  });

  test('la Granja es igual, con una sola misión de 5 mascotas', () {
    expect(_list(farmMissions), const [
      (MissionGoal.fruits, 1, 'boleto'),
      (MissionGoal.sold, 3, '10 diamantes'),
      (MissionGoal.fruits, 3, '10 diamantes'),
      (MissionGoal.sold, 15, '10 diamantes'),
      (MissionGoal.fruitBalls, 25, '100 oro'),
      (MissionGoal.pets, 5, 'boleto'),
      (MissionGoal.fruits, 6, '10 diamantes'),
      (MissionGoal.fruits, 9, 'boleto'),
      (MissionGoal.sold, 100, '10 diamantes'),
      (MissionGoal.fruits, 12, 'boleto'),
      (MissionGoal.sold, 200, '10 diamantes'),
      (MissionGoal.fruits, 15, 'boleto'),
    ]);
    final progress = Progress()..harvests = 1;
    expect(progress.missionsAt(progress.catalog.floors[1]), farmMissions);
  });

  test('el oro de una misión es fijo, cueste lo que cueste la bola', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    final coins = progress.coins;

    expect(progress.claimMission(floor), isTrue);

    expect(formatCoins(progress.coins - coins), '25');
  });

  test('completar 6 frutas regala la valla para Home', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    progress.missionClaims[floor.id] = 8;
    final diamonds = progress.diamonds;

    expect(progress.claimMission(floor), isTrue);

    expect(progress.boughtBuildings['cerca_ramas'], 1);
    expect(progress.diamonds, diamonds);
  });

  test('vender 800 da 10 diamantes', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    progress.missionClaims[floor.id] = 10;
    final diamonds = progress.diamonds;

    expect(progress.claimMission(floor), isTrue);

    expect(progress.diamonds, diamonds + 10);
  });

  test('la mascota se consigue abriendo un boleto', () {
    final progress = Progress()..gachaTickets = 1;
    final floor = progress.activeFloor;
    progress.missionClaims[floor.id] = 2;
    expect(progress.claimMission(floor), isFalse);

    progress.openTicket(math.Random(1));

    expect(progress.claimMission(floor), isTrue);
  });

  test('los primeros tres boletos dan tres mascotas diferentes', () {
    for (var seed = 0; seed < 50; seed++) {
      final progress = Progress()..gachaTickets = 3;
      final random = math.Random(seed);
      final pets = {
        for (var i = 0; i < 3; i++) progress.openTicket(random)!.pet.id,
      };
      expect(pets, hasLength(3), reason: 'semilla $seed');
    }
  });

  test('una mascota repetida no cuenta como diferente', () {
    final progress = Progress()..gachaTickets = 1;
    progress.openTicket(math.Random(1));
    const mission = Mission(MissionGoal.pets, 3);
    expect(progress.missionValue(progress.activeFloor, mission), 1);
  });

  test('las bolas se cuentan en una sola fruta, no sumadas', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    final balls = [
      for (final stand in progress.fruitStands)
        if (progress.catalog.floorOf(stand.art) == floor) stand.ballCount,
    ];
    expect(balls.length, greaterThan(1));
    expect(
      progress.missionValue(floor, const Mission(MissionGoal.fruitBalls, 25)),
      balls.reduce(math.max),
    );
  });

  test('las misiones nuevas se entienden al leerlas', () {
    final progress = Progress();
    final fruits = progress.catalog.floors.first;
    final farm = progress.catalog.floors[1];
    String text(Mission m, [bool onFarm = false]) =>
        missionText(m, onFarm ? farm : fruits, true);

    expect(text(const Mission(MissionGoal.pets, 1)), 'Consigue 1 mascota');
    expect(
      text(const Mission(MissionGoal.pets, 3)),
      'Consigue 3 mascotas diferentes',
    );
    expect(
      text(const Mission(MissionGoal.fruitBalls, 25)),
      'Junta 25 bolas en una fruta',
    );
    expect(
      text(const Mission(MissionGoal.fruitBalls, 25), true),
      'Junta 25 bolas en un producto',
    );
  });
}
