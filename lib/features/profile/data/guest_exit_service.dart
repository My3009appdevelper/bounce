import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/services/supabase_service.dart';

/// Clave de salida de un invitado. Se guarda en el celular mientras todavía es
/// invitado; el servidor solo conoce su huella (hash).
class GuestExitRecord {
  const GuestExitRecord({
    required this.guestUserId,
    required this.key,
    this.cloudChosen = false,
  });

  final String guestUserId;
  final String key;

  /// true cuando el celular ya se quedó con la nube y falta marcar al invitado.
  final bool cloudChosen;

  GuestExitRecord withCloudChosen() =>
      GuestExitRecord(guestUserId: guestUserId, key: key, cloudChosen: true);

  Map<String, dynamic> toJson() => {
    'guest_user_id': guestUserId,
    'key': key,
    'cloud_chosen': cloudChosen,
  };

  static GuestExitRecord? fromJson(Object? decoded) {
    if (decoded is! Map) return null;
    final guestUserId = decoded['guest_user_id'];
    final key = decoded['key'];
    if (guestUserId is! String || guestUserId.isEmpty) return null;
    if (key is! String || key.isEmpty) return null;
    return GuestExitRecord(
      guestUserId: guestUserId,
      key: key,
      cloudChosen: decoded['cloud_chosen'] == true,
    );
  }
}

abstract interface class GuestExitStore {
  Future<GuestExitRecord?> load();

  Future<void> save(GuestExitRecord record);

  Future<void> clear();
}

class FileGuestExitStore implements GuestExitStore {
  FileGuestExitStore(Directory profileDirectory)
    : _file = File(
        '${profileDirectory.path}${Platform.pathSeparator}guest-exit.json',
      );

  final File _file;

  @override
  Future<GuestExitRecord?> load() async {
    if (!await _file.exists()) return null;
    try {
      return GuestExitRecord.fromJson(jsonDecode(await _file.readAsString()));
    } on Object catch (error) {
      debugPrint('[GUEST_EXIT] Could not read local record: $error');
      return null;
    }
  }

  @override
  Future<void> save(GuestExitRecord record) async {
    await _file.parent.create(recursive: true);
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode(record.toJson()), flush: true);
    if (await _file.exists()) await _file.delete();
    await temporary.rename(_file.path);
  }

  @override
  Future<void> clear() async {
    if (await _file.exists()) await _file.delete();
  }
}

abstract interface class GuestExitRemote {
  /// Solo la cuenta de invitado puede pedir su clave.
  Future<String> issueKey();

  /// Marca al invitado como desactivado y regresa sus mascotas. Devuelve null
  /// si la clave ya no sirve (se usó o venció).
  Future<int?> finish(String key);
}

class SupabaseGuestExitRemote implements GuestExitRemote {
  const SupabaseGuestExitRemote();

  @override
  Future<String> issueKey() async {
    final raw = await SupabaseService.client.rpc('issue_guest_exit_key');
    if (raw is! String || raw.isEmpty) {
      throw const FormatException('Invalid guest exit key');
    }
    return raw;
  }

  @override
  Future<int?> finish(String key) async {
    final raw = await SupabaseService.client.rpc(
      'finish_guest_exit',
      params: {'p_key': key},
    );
    if (raw == null) return null;
    if (raw is! int) throw const FormatException('Invalid guest exit response');
    return raw;
  }
}

/// Marca al invitado como desactivado solo cuando el celular se queda con la
/// nube. Con "Guardado local" no se marca.
class GuestExitService {
  GuestExitService({
    required GuestExitRemote remote,
    required GuestExitStore store,
  }) : _remote = remote,
       _store = store;

  final GuestExitRemote _remote;
  final GuestExitStore _store;

  /// Se llama antes de entrar a una cuenta que ya existe, mientras el celular
  /// todavía es el invitado. No cambia las mascotas.
  Future<void> prepareBeforeSwitch(String guestUserId) async {
    // Solo puede haber una clave: la del cambio que empieza ahora.
    await _store.clear();
    final key = await _remote.issueKey();
    await _store.save(GuestExitRecord(guestUserId: guestUserId, key: key));
  }

  /// Se llama cuando el celular ya tiene la partida de la nube. Si no hay
  /// internet, la marca queda pendiente y [retryPending] la intenta después.
  Future<void> markCloudChosen(String currentUserId) async {
    final record = await _store.load();
    if (record == null) return;
    if (record.guestUserId == currentUserId) {
      await _store.clear();
      return;
    }
    final chosen = record.withCloudChosen();
    await _store.save(chosen);
    await _finish(chosen);
  }

  /// Se llama en cada sincronización. Solo reintenta una marca de nube que
  /// quedó pendiente. Una clave sin elegir nube se queda guardada: al abrir
  /// Google el celular sigue siendo el invitado, así que no se borra aquí.
  Future<void> retryPending(String currentUserId) async {
    final record = await _store.load();
    if (record == null || !record.cloudChosen) return;
    if (record.guestUserId == currentUserId) {
      await _store.clear();
      return;
    }
    await _finish(record);
  }

  /// El celular se quedó con sus datos locales: el invitado no se marca.
  Future<void> discard() async {
    try {
      await _store.clear();
    } on Object catch (error) {
      debugPrint('[GUEST_EXIT] Could not clear local record: $error');
    }
  }

  Future<void> _finish(GuestExitRecord record) async {
    try {
      await _remote.finish(record.key);
    } on Object catch (error) {
      // Sin internet u otro error: la marca se queda guardada para reintentar.
      debugPrint('[GUEST_EXIT] Pending, will retry: $error');
      return;
    }
    await _store.clear();
  }
}
