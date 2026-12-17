import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/missions/domain/mission.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('las misiones dan seis boletos en total', () {
    expect(fruitShopMissions.where((m) => m.ticket).length, 6);
  });

  test('una partida nueva no puede reclamar ni comprar autos', () {
    final progress = Progress()..coins = BigInt.from(10).pow(30);
    final floor = progress.activeFloor;
    expect(progress.claimMission(floor), isFalse);
    expect(progress.missionLocking(floor, MarketOrderKind.truck), 4);
    expect(progress.upgradeTruckArrival(floor), isFalse);
  });

  test('reclamar la misión de autos permite comprarlos', () {
    final progress = Progress()..coins = BigInt.from(10).pow(30);
    final floor = progress.activeFloor;
    progress.missionClaims[floor.id] = 3;
    progress.currentStand.totalSold = 30;
    expect(progress.claimMission(floor), isTrue);
    expect(progress.upgradeTruckArrival(floor), isTrue);
  });

  test('se cumplen en orden', () {
    final progress = DevelopmentProfile.createLaboratoryProgress();
    final floor = progress.activeFloor;
    expect(progress.claimMission(floor), isTrue);
    expect(progress.claimMission(floor), isTrue);
    expect(progress.missionsClaimed(floor), 2);
    expect(progress.gachaTickets, 1);
  });

  test('lo ya comprado no se quita', () {
    final progress = DevelopmentProfile.createLaboratoryProgress()
      ..coins = BigInt.from(10).pow(60);
    final floor = progress.activeFloor;
    expect(progress.missionsClaimed(floor), 0);
    expect(progress.missionLocking(floor, MarketOrderKind.truck), isNull);
  });

  test('misiones y boletos sobreviven a guardar y cargar', () {
    final progress = Progress()..gachaTickets = 2;
    progress.missionClaims['fruit-shop'] = 4;
    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );
    expect(restored.gachaTickets, 2);
    expect(restored.missionClaims['fruit-shop'], 4);
  });
}
