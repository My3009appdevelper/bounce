import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'player_save_repository.dart';
import 'player_save_snapshot.dart';

enum PlayerSaveCloudStatus { idle, syncing, synced, offline, conflict, error }

enum PlayerSaveSyncAction {
  skipped,
  noLocalOrCloudSave,
  synchronized,
  restoreCloud,
  conflict,
}

class PlayerSaveSyncResult {
  const PlayerSaveSyncResult(
    this.action, {
    this.remoteSave,
    this.knownAccount = false,
  });

  final PlayerSaveSyncAction action;
  final RemotePlayerSave? remoteSave;

  /// En un conflicto: este dispositivo ya había sincronizado esta cuenta antes,
  /// así que ambos lados son versiones de la misma partida. Si es false (por
  /// ejemplo, un invitado frente a una cuenta existente) decide el jugador.
  final bool knownAccount;
}

class PlayerSaveSyncMetadata {
  const PlayerSaveSyncMetadata({
    required this.userId,
    required this.cloudRevision,
    required this.snapshotFingerprint,
  });

  final String userId;
  final int cloudRevision;
  final String snapshotFingerprint;

  Map<String, Object> toJson() => {
    'version': 1,
    'user_id': userId,
    'cloud_revision': cloudRevision,
    'snapshot_fingerprint': snapshotFingerprint,
  };

  static PlayerSaveSyncMetadata? fromJson(Object? value) {
    if (value is! Map) return null;
    final json = Map<String, dynamic>.from(value);
    final userId = json['user_id'];
    final revision = json['cloud_revision'];
    final fingerprint = json['snapshot_fingerprint'];
    if (json['version'] != 1 ||
        userId is! String ||
        userId.isEmpty ||
        revision is! int ||
        revision < 1 ||
        fingerprint is! String ||
        fingerprint.isEmpty) {
      return null;
    }
    return PlayerSaveSyncMetadata(
      userId: userId,
      cloudRevision: revision,
      snapshotFingerprint: fingerprint,
    );
  }
}

abstract interface class PlayerSaveSyncMetadataRepository {
  Future<PlayerSaveSyncMetadata?> load();

  Future<void> save(PlayerSaveSyncMetadata metadata);
}

class FilePlayerSaveSyncMetadataRepository
    implements PlayerSaveSyncMetadataRepository {
  FilePlayerSaveSyncMetadataRepository(Directory profileDirectory)
    : _file = File(
        '${profileDirectory.path}${Platform.pathSeparator}'
        'player-save-sync.json',
      );

  final File _file;

  @override
  Future<PlayerSaveSyncMetadata?> load() async {
    if (!await _file.exists()) return null;
    try {
      final decoded = jsonDecode(await _file.readAsString());
      final metadata = PlayerSaveSyncMetadata.fromJson(decoded);
      if (metadata == null) {
        debugPrint('[SAVE SYNC] Ignoring invalid local sync metadata');
      }
      return metadata;
    } on Object catch (error) {
      debugPrint('[SAVE SYNC] Could not read local sync metadata: $error');
      return null;
    }
  }

  Future<void> clear() async {
    if (await _file.exists()) await _file.delete();
  }

  @override
  Future<void> save(PlayerSaveSyncMetadata metadata) async {
    await _file.parent.create(recursive: true);
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode(metadata.toJson()), flush: true);
    if (await _file.exists()) await _file.delete();
    await temporary.rename(_file.path);
  }
}

class PlayerSaveSyncCoordinator {
  PlayerSaveSyncCoordinator({
    required PlayerSaveBackend backend,
    required PlayerSaveSyncMetadataRepository metadataRepository,
  }) : _backend = backend,
       _metadataRepository = metadataRepository;

  final PlayerSaveBackend _backend;
  final PlayerSaveSyncMetadataRepository _metadataRepository;

  String? get linkedUserId => _backend.linkedUserId;

  Future<PlayerSaveSyncResult> synchronize({
    required PlayerSaveSnapshot localSnapshot,
    required bool hasLocalState,
  }) async {
    final userId = _backend.linkedUserId;
    if (userId == null) {
      return const PlayerSaveSyncResult(PlayerSaveSyncAction.skipped);
    }

    final localFingerprint = fingerprint(localSnapshot);
    for (var attempt = 0; attempt < 2; attempt++) {
      final remoteSave = await _backend.loadOwnSave();
      final metadata = await _metadataRepository.load();

      if (remoteSave == null) {
        if (!hasLocalState) {
          return const PlayerSaveSyncResult(
            PlayerSaveSyncAction.noLocalOrCloudSave,
          );
        }
        final write = await _backend.saveOwnSnapshot(
          localSnapshot,
          expectedRevision: 0,
        );
        if (write.saved) {
          await _recordSync(userId, write.revision!, localFingerprint);
          return const PlayerSaveSyncResult(PlayerSaveSyncAction.synchronized);
        }
        continue;
      }

      // Si este dispositivo no había sincronizado esta cuenta, se pregunta aunque
      // esté vacío: al entrar con una cuenta existente el jugador decide.
      if (!hasLocalState && metadata?.userId == userId) {
        return PlayerSaveSyncResult(
          PlayerSaveSyncAction.restoreCloud,
          remoteSave: remoteSave,
        );
      }

      final remoteFingerprint = fingerprint(remoteSave.snapshot);
      if (localFingerprint == remoteFingerprint) {
        await _recordSync(userId, remoteSave.revision, localFingerprint);
        return const PlayerSaveSyncResult(PlayerSaveSyncAction.synchronized);
      }

      if (metadata?.userId == userId) {
        final localMatchesLastSync =
            localFingerprint == metadata!.snapshotFingerprint;
        final cloudMatchesLastSync =
            remoteFingerprint == metadata.snapshotFingerprint;

        if (cloudMatchesLastSync && !localMatchesLastSync) {
          final write = await _backend.saveOwnSnapshot(
            localSnapshot,
            expectedRevision: remoteSave.revision,
          );
          if (write.saved) {
            await _recordSync(userId, write.revision!, localFingerprint);
            return const PlayerSaveSyncResult(
              PlayerSaveSyncAction.synchronized,
            );
          }
          continue;
        }

        if (localMatchesLastSync && !cloudMatchesLastSync) {
          return PlayerSaveSyncResult(
            PlayerSaveSyncAction.restoreCloud,
            remoteSave: remoteSave,
          );
        }
      }

      return PlayerSaveSyncResult(
        PlayerSaveSyncAction.conflict,
        remoteSave: remoteSave,
        knownAccount: metadata?.userId == userId,
      );
    }

    final latest = await _backend.loadOwnSave();
    final latestMetadata = await _metadataRepository.load();
    return PlayerSaveSyncResult(
      latest == null
          ? PlayerSaveSyncAction.noLocalOrCloudSave
          : PlayerSaveSyncAction.conflict,
      remoteSave: latest,
      knownAccount: latestMetadata?.userId == userId,
    );
  }

  Future<PlayerSaveSyncResult> keepLocalSave({
    required PlayerSaveSnapshot localSnapshot,
    required int expectedCloudRevision,
  }) async {
    final userId = _backend.linkedUserId;
    if (userId == null) {
      return const PlayerSaveSyncResult(PlayerSaveSyncAction.skipped);
    }
    final write = await _backend.saveOwnSnapshot(
      localSnapshot,
      expectedRevision: expectedCloudRevision,
    );
    if (write.saved) {
      await _recordSync(userId, write.revision!, fingerprint(localSnapshot));
      return const PlayerSaveSyncResult(PlayerSaveSyncAction.synchronized);
    }
    final latest = await _backend.loadOwnSave();
    return PlayerSaveSyncResult(
      latest == null
          ? PlayerSaveSyncAction.noLocalOrCloudSave
          : PlayerSaveSyncAction.conflict,
      remoteSave: latest,
    );
  }

  Future<void> markCloudSaveRestored(RemotePlayerSave remoteSave) async {
    final userId = _backend.linkedUserId;
    if (userId == null) return;
    await _recordSync(
      userId,
      remoteSave.revision,
      fingerprint(remoteSave.snapshot),
    );
  }

  Future<void> _recordSync(
    String userId,
    int cloudRevision,
    String snapshotFingerprint,
  ) => _metadataRepository.save(
    PlayerSaveSyncMetadata(
      userId: userId,
      cloudRevision: cloudRevision,
      snapshotFingerprint: snapshotFingerprint,
    ),
  );

  static String fingerprint(PlayerSaveSnapshot snapshot) {
    final data = snapshot.toJson();
    final progress = Map<String, dynamic>.from(data['progress'] as Map);
    progress.remove('community_unlocks');
    // Que pase el tiempo no es un cambio de partida.
    progress.remove('last_seen_ms');
    if (progress['home_land_expansion_level'] == 0) {
      progress.remove('home_land_expansion_level');
    }
    data['progress'] = progress;
    final canonicalJson = jsonEncode(_canonicalize(data));
    return sha256.convert(utf8.encode(canonicalJson)).toString();
  }

  static Object? _canonicalize(Object? value) {
    if (value is Map) {
      final entries = value.entries.toList()
        ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
      return {
        for (final entry in entries)
          entry.key.toString(): _canonicalize(entry.value),
      };
    }
    if (value is List) return value.map(_canonicalize).toList();
    return value;
  }
}
