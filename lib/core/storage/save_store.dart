import 'dart:convert';
import 'dart:io';

import '../../features/factory/domain/progress.dart';

class SaveStore {
  SaveStore(this.directory);

  static const currentVersion = 28;
  final Directory directory;
  int _revision = 0;
  Future<void> _tail = Future.value();

  File _slot(int index) =>
      File('${directory.path}${Platform.pathSeparator}bounceball-$index.json');

  Future<Progress> load({Progress Function()? fallback}) async {
    await _tail;
    Progress? latest;
    var latestRevision = 0;
    var foundFile = false;
    String? lastError;
    final slots = [for (var index = 0; index < 2; index++) _slot(index)];
    for (final slot in [
      ...slots,
      for (final slot in slots) File('${slot.path}.tmp'),
    ]) {
      try {
        if (!await slot.exists()) continue;
        foundFile = true;
        final text = await slot.readAsString();
        final json = jsonDecode(text);
        if (json is! Map<String, dynamic>) continue;
        final version = json['version'];
        if (version is! int || version < 1 || version > currentVersion) {
          continue;
        }
        final revision = json['revision'];
        final data = json['progress'];
        if (revision is! int ||
            revision <= latestRevision ||
            data is! Map<String, dynamic>) {
          continue;
        }
        latest = Progress.fromJson(data, version: version);
        latestRevision = revision;
      } on FormatException catch (error) {
        lastError = error.message;
      } on FileSystemException catch (error) {
        foundFile = true;
        lastError = error.message;
      }
    }
    if (latest == null && foundFile) {
      throw FormatException(
        'No se pudo recuperar la partida guardada '
        '(${lastError ?? 'formato o versión desconocidos'})',
      );
    }
    _revision = latestRevision;
    return latest ?? fallback?.call() ?? Progress();
  }

  Future<void> save(Progress progress) {
    // Capture the state before any later purchase or collision can change it.
    final snapshot = progress.toJson();
    final next = _tail.then((_) => _write(snapshot));
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> _write(Map<String, Object> snapshot) async {
    final revision = _revision + 1;
    final target = _slot(revision % 2);
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'version': currentVersion,
        'revision': revision,
        'progress': snapshot,
      }),
      flush: true,
    );
    // The other slot still holds the last complete save if publishing fails.
    if (await target.exists()) await target.delete();
    await temporary.rename(target.path);
    _revision = revision;
  }
}
