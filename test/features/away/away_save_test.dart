import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la hora sobrevive a guardar y cargar', () {
    final progress = Progress()..lastSeenMs = 123456;
    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );
    expect(restored.lastSeenMs, 123456);
  });

  test('una partida sin hora guardada no la inventa', () {
    final json = Progress().toJson()..remove('lastSeenMs');
    final restored = Progress.fromJson(json, version: SaveStore.currentVersion);
    expect(restored.lastSeenMs, isNull);
  });
}
