import 'package:bounce_ball/shared/widgets/game_icons.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/missions/presentation/mission_board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _emblem(Progress progress, int floorIndex) {
  final floor = progress.catalog.floors[floorIndex];
  return MaterialApp(
    locale: const Locale('en'),
    home: Scaffold(
      body: Center(
        child: MissionRewardEmblem(
          progress: progress,
          floor: floor,
          mission: progress.currentMission(floor),
          onTap: () {},
        ),
      ),
    ),
  );
}

void _completeFloor(Progress progress, int floorIndex) {
  final floor = progress.catalog.floors[floorIndex];
  progress.missionClaims[floor.id] = progress.missionsAt(floor).length;
}

bool _showsBasket(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .any(
      (image) =>
          image.image is AssetImage &&
          (image.image as AssetImage).assetName == harvestEmblemAsset,
    );

void main() {
  testWidgets('con el piso completo el círculo sigue ahí', (tester) async {
    // Frutería completa en el último piso: toca cosechar.
    final progress = Progress();
    _completeFloor(progress, 0);
    await tester.pumpWidget(_emblem(progress, 0));
    final size = tester.getSize(find.byType(MissionRewardEmblem));
    expect(size, const Size(56, 56));
    expect(find.text('Ready!'), findsOneWidget);
    expect(_showsBasket(tester), isTrue);

    // Con un piso arriba, el de abajo solo queda marcado como hecho.
    final later = Progress()..harvests = 1;
    _completeFloor(later, 0);
    await tester.pumpWidget(_emblem(later, 0));
    expect(tester.getSize(find.byType(MissionRewardEmblem)), size);
    expect(find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.check,
      ), findsOneWidget);
    expect(_showsBasket(tester), isFalse);
  });
}
