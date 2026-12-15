import 'package:supabase_flutter/supabase_flutter.dart';

import 'player_save_snapshot.dart';

class RemotePlayerSave {
  const RemotePlayerSave({
    required this.snapshot,
    required this.revision,
    required this.updatedAt,
  });

  final PlayerSaveSnapshot snapshot;
  final int revision;
  final DateTime updatedAt;
}

class PlayerSaveWriteResult {
  const PlayerSaveWriteResult._({
    required this.saved,
    this.revision,
    this.updatedAt,
  });

  const PlayerSaveWriteResult.saved({
    required int revision,
    required DateTime updatedAt,
  }) : this._(saved: true, revision: revision, updatedAt: updatedAt);

  const PlayerSaveWriteResult.conflict() : this._(saved: false);

  final bool saved;
  final int? revision;
  final DateTime? updatedAt;
}

abstract interface class PlayerSaveBackend {
  String? get linkedUserId;

  Future<RemotePlayerSave?> loadOwnSave();

  Future<PlayerSaveWriteResult> saveOwnSnapshot(
    PlayerSaveSnapshot snapshot, {
    required int expectedRevision,
  });
}

class PlayerSaveRepository implements PlayerSaveBackend {
  PlayerSaveRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  String? get linkedUserId {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return user.id;
  }

  @override
  Future<RemotePlayerSave?> loadOwnSave() async {
    final userId = linkedUserId;
    if (userId == null) return null;

    final row = await _client
        .from('game_saves')
        .select('save_data, schema_version, revision, updated_at')
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;

    final saveData = row['save_data'];
    if (saveData is! Map) {
      throw const FormatException('Invalid cloud save data');
    }
    final schemaVersion = row['schema_version'];
    final revision = row['revision'];
    final updatedAt = row['updated_at'];
    if (schemaVersion is! int ||
        revision is! int ||
        revision < 1 ||
        updatedAt is! String) {
      throw const FormatException('Invalid cloud save metadata');
    }

    final snapshot = PlayerSaveSnapshot.fromJson(
      Map<String, dynamic>.from(saveData),
    );
    if (schemaVersion != PlayerSaveSnapshot.schemaVersion) {
      throw const FormatException('Cloud save schema version mismatch');
    }
    return RemotePlayerSave(
      snapshot: snapshot,
      revision: revision,
      updatedAt: DateTime.parse(updatedAt).toUtc(),
    );
  }

  @override
  Future<PlayerSaveWriteResult> saveOwnSnapshot(
    PlayerSaveSnapshot snapshot, {
    required int expectedRevision,
  }) async {
    final userId = linkedUserId;
    if (userId == null) {
      throw StateError('A linked player session is required for cloud saves');
    }
    if (expectedRevision < 0) {
      throw ArgumentError.value(expectedRevision, 'expectedRevision');
    }

    if (expectedRevision == 0) {
      try {
        final row = await _client
            .from('game_saves')
            .insert({
              'user_id': userId,
              'save_data': snapshot.toJson(),
              'schema_version': PlayerSaveSnapshot.schemaVersion,
              'revision': 1,
            })
            .select('revision, updated_at')
            .single();
        return PlayerSaveWriteResult.saved(
          revision: row['revision'] as int,
          updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
        );
      } on PostgrestException catch (error) {
        if (error.code == '23505') {
          return const PlayerSaveWriteResult.conflict();
        }
        rethrow;
      }
    }

    final row = await _client
        .from('game_saves')
        .update({
          'save_data': snapshot.toJson(),
          'schema_version': PlayerSaveSnapshot.schemaVersion,
          'revision': expectedRevision + 1,
        })
        .eq('user_id', userId)
        .eq('revision', expectedRevision)
        .select('revision, updated_at')
        .maybeSingle();
    if (row == null) return const PlayerSaveWriteResult.conflict();

    return PlayerSaveWriteResult.saved(
      revision: row['revision'] as int,
      updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
    );
  }
}
