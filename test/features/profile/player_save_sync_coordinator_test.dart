import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/profile/data/player_save_repository.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/profile/data/player_save_sync_coordinator.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _MemoryPlayerSaveBackend backend;
  late _MemoryMetadataRepository metadata;
  late PlayerSaveSyncCoordinator coordinator;

  setUp(() {
    backend = _MemoryPlayerSaveBackend();
    metadata = _MemoryMetadataRepository();
    coordinator = PlayerSaveSyncCoordinator(
      backend: backend,
      metadataRepository: metadata,
    );
  });

  test('does not treat the initial default save as player progress', () {
    expect(_snapshot(0).hasMeaningfulProgress, isFalse);
    expect(
      _snapshot(0, homeLandExpansionLevel: 0).hasMeaningfulProgress,
      isFalse,
    );
    expect(
      _snapshot(
        0,
        communityUnlocks: const {'remote-community-unlock'},
      ).hasMeaningfulProgress,
      isFalse,
    );
    expect(
      PlayerSaveSyncCoordinator.fingerprint(_snapshot(0)),
      PlayerSaveSyncCoordinator.fingerprint(
        _snapshot(0, communityUnlocks: const {'remote-community-unlock'}),
      ),
    );
    expect(_snapshot(100).hasMeaningfulProgress, isTrue);
  });

  test(
    'uploads the local save the first time a linked account syncs',
    () async {
      final local = _snapshot(100);

      final result = await coordinator.synchronize(
        localSnapshot: local,
        hasLocalState: true,
      );

      expect(result.action, PlayerSaveSyncAction.synchronized);
      expect(backend.save?.revision, 1);
      expect(
        PlayerSaveSyncCoordinator.fingerprint(backend.save!.snapshot),
        PlayerSaveSyncCoordinator.fingerprint(local),
      );
    },
  );

  test(
    'asks before restoring cloud progress on a device that never synced this account',
    () async {
      backend.forceRemoteSave(_snapshot(250));

      final result = await coordinator.synchronize(
        localSnapshot: _snapshot(0),
        hasLocalState: false,
      );

      expect(result.action, PlayerSaveSyncAction.conflict);
      expect(
        result.remoteSave?.snapshot.toJson()['progress']['coins_tenths'],
        '250',
      );
    },
  );

  test(
    'restores cloud progress on a device that already synced this account',
    () async {
      await coordinator.synchronize(
        localSnapshot: _snapshot(250),
        hasLocalState: true,
      );

      final result = await coordinator.synchronize(
        localSnapshot: _snapshot(0),
        hasLocalState: false,
      );

      expect(result.action, PlayerSaveSyncAction.restoreCloud);
      expect(
        result.remoteSave?.snapshot.toJson()['progress']['coins_tenths'],
        '250',
      );
    },
  );

  test('uploads local-only changes using the last cloud revision', () async {
    final original = _snapshot(100);
    await coordinator.synchronize(localSnapshot: original, hasLocalState: true);

    final changed = _snapshot(180);
    final result = await coordinator.synchronize(
      localSnapshot: changed,
      hasLocalState: true,
    );

    expect(result.action, PlayerSaveSyncAction.synchronized);
    expect(backend.save?.revision, 2);
    expect(backend.save?.snapshot.toJson()['progress']['coins_tenths'], '180');
  });

  test('Home land progress round-trips through a cloud save snapshot', () {
    final snapshot = _snapshot(
      100,
      homeLandExpansionLevel: 3,
      homeLandExpansionPurchaseCount: 1,
    );

    expect(snapshot.toJson()['progress']['home_land_expansion_level'], 3);
    expect(
      snapshot.toJson()['progress']['home_land_expansion_purchase_count'],
      1,
    );
    final restored = snapshot.restoreProgress();
    expect(restored.homeLandExpansionLevel, 3);
    expect(restored.homeLandExpansionPurchaseCount, 1);
  });

  test('restores cloud-only changes after the last successful sync', () async {
    final original = _snapshot(100);
    await coordinator.synchronize(localSnapshot: original, hasLocalState: true);
    backend.forceRemoteSave(_snapshot(200));

    final result = await coordinator.synchronize(
      localSnapshot: original,
      hasLocalState: true,
    );

    expect(result.action, PlayerSaveSyncAction.restoreCloud);
    expect(result.remoteSave?.revision, 2);
  });

  test('reports a conflict when both local and cloud changed', () async {
    await coordinator.synchronize(
      localSnapshot: _snapshot(100),
      hasLocalState: true,
    );
    backend.forceRemoteSave(_snapshot(200));

    final result = await coordinator.synchronize(
      localSnapshot: _snapshot(300),
      hasLocalState: true,
    );

    expect(result.action, PlayerSaveSyncAction.conflict);
    expect(result.remoteSave?.revision, 2);
  });
}

PlayerSaveSnapshot _snapshot(
  int coins, {
  int? homeLandExpansionLevel,
  int? homeLandExpansionPurchaseCount,
  Set<String> communityUnlocks = const {},
}) {
  final progress = Progress()
    ..coins = BigInt.from(coins)
    ..earned = BigInt.from(coins);
  progress.communityUnlockedArtworkIds.addAll(communityUnlocks);
  if (homeLandExpansionLevel case final level?) {
    progress.initializeHomeLandProgress(level);
    if (homeLandExpansionPurchaseCount case final count?) {
      progress.migrateHomeLandProgress(
        level: level,
        purchasedExpansionCount: count,
      );
    }
  }
  return PlayerSaveSnapshot.capture(
    progress: progress,
    homeState: {
      'selected_id': 'home_layout_1',
      'layouts': [
        for (var index = 0; index < 3; index++)
          ScenarioDefinition(
            id: 'home_layout_${index + 1}',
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
}

class _MemoryPlayerSaveBackend implements PlayerSaveBackend {
  @override
  String? linkedUserId = 'linked-player';

  RemotePlayerSave? save;

  @override
  Future<RemotePlayerSave?> loadOwnSave() async => save;

  @override
  Future<PlayerSaveWriteResult> saveOwnSnapshot(
    PlayerSaveSnapshot snapshot, {
    required int expectedRevision,
  }) async {
    if ((save?.revision ?? 0) != expectedRevision) {
      return const PlayerSaveWriteResult.conflict();
    }
    final revision = expectedRevision + 1;
    final updatedAt = DateTime.utc(2026, 12, 15, 12, 0, revision);
    save = RemotePlayerSave(
      snapshot: snapshot,
      revision: revision,
      updatedAt: updatedAt,
    );
    return PlayerSaveWriteResult.saved(
      revision: revision,
      updatedAt: updatedAt,
    );
  }

  void forceRemoteSave(PlayerSaveSnapshot snapshot) {
    final revision = (save?.revision ?? 0) + 1;
    save = RemotePlayerSave(
      snapshot: snapshot,
      revision: revision,
      updatedAt: DateTime.utc(2026, 12, 15, 12, 0, revision),
    );
  }
}

class _MemoryMetadataRepository implements PlayerSaveSyncMetadataRepository {
  PlayerSaveSyncMetadata? metadata;

  @override
  Future<PlayerSaveSyncMetadata?> load() async => metadata;

  @override
  Future<void> save(PlayerSaveSyncMetadata metadata) async {
    this.metadata = metadata;
  }
}
