import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

/// Identificador aleatorio de esta instalación del juego. Sirve para que el
/// servidor sepa qué celular es "el que juega" una cuenta. No contiene datos
/// personales y se crea la primera vez que se pide.
class DeviceIdentity {
  static String? _id;
  static Future<String>? _loading;

  static Future<String> id() async =>
      _id ??= await (_loading ??= _loadOrCreate());

  static Future<String> _loadOrCreate() async {
    final directory = await getApplicationSupportDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}device-id.txt',
    );
    try {
      if (await file.exists()) {
        final saved = (await file.readAsString()).trim();
        if (saved.length >= 8 && saved.length <= 64) return saved;
      }
    } on FileSystemException {
      // Si no se puede leer se crea uno nuevo.
    }
    final random = Random.secure();
    final created = List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(created, flush: true);
    } on FileSystemException {
      // Sin poder guardarlo vale solo hasta cerrar el juego.
    }
    return created;
  }
}
