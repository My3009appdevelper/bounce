import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/profile/data/player_save_sync_coordinator.dart';
import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter_test/flutter_test.dart';

PlayerSaveSnapshot _snapshot(int seen) => PlayerSaveSnapshot.capture(
  progress: Progress()..lastSeenMs = seen,
  homeState: {
    'selected_id': HomeLayoutRepository.layoutId(0),
    'layouts': [
      for (var index = 0; index < HomeLayoutRepository.layoutCount; index++)
        ScenarioDefinition(
          id: HomeLayoutRepository.layoutId(index),
          name: 'Home ${index + 1}',
          backgroundColor: '#87A85C',
          groundAsset: 'assets/images/grass.webp',
          seed: index + 1,
          objects: const [],
          worldSize: homeLayoutWorldSize,
        ).toJson(),
    ],
  },
);

void main() {
  test('la nube guarda y devuelve last_seen_ms', () {
    final snapshot = _snapshot(5000);
    expect((snapshot.toJson()['progress'] as Map)['last_seen_ms'], 5000);
    expect(snapshot.restoreProgress().lastSeenMs, 5000);
  });

  test('solo haber abierto el juego no cuenta como progreso', () {
    expect(_snapshot(5000).hasMeaningfulProgress, isFalse);
  });

  test('cambiar solo la hora no cambia la huella', () {
    expect(
      PlayerSaveSyncCoordinator.fingerprint(_snapshot(5000)),
      PlayerSaveSyncCoordinator.fingerprint(_snapshot(9000)),
    );
  });
}
