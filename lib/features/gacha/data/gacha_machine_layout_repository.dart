import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/gacha_machine_layout.dart';

/// El ajuste de la máquina de gacha: el que viene con el juego y, encima, el
/// que se haya editado en este dispositivo.
class GachaMachineLayoutRepository {
  GachaMachineLayoutRepository._();

  static final instance = GachaMachineLayoutRepository._();
  static const _asset = 'assets/scenarios/gacha_machine.json';
  static const _fileName = 'gacha-machine.json';

  final layout = ValueNotifier<GachaMachineLayout>(const GachaMachineLayout());
  GachaMachineLayout _bundled = const GachaMachineLayout();
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();
  Timer? _saveTimer;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      _bundled = _parse(await rootBundle.loadString(_asset));
      layout.value = _bundled;
      final file = await _file();
      if (await file.exists()) {
        layout.value = _parse(await file.readAsString());
      }
    } on Object catch (error) {
      debugPrint('[GACHA MACHINE] Usando el ajuste base: $error');
    }
  }

  void update(GachaMachineLayout next) {
    layout.value = next;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () {
      _writes = _writes
          .then((_) async {
            final file = await _file();
            await file.writeAsString(exportJson(), flush: true);
          })
          .catchError((Object error) {
            debugPrint('[GACHA MACHINE] No se pudo guardar: $error');
          });
    });
  }

  /// Vuelve al ajuste que viene con el juego y borra el guardado, para que
  /// los cambios que se hagan al archivo se vean.
  void reset() {
    _saveTimer?.cancel();
    layout.value = _bundled;
    _writes = _writes
        .then((_) async {
          final file = await _file();
          if (await file.exists()) await file.delete();
        })
        .catchError((Object error) {
          debugPrint('[GACHA MACHINE] No se pudo restaurar: $error');
        });
  }

  String exportJson() =>
      '${const JsonEncoder.withIndent('  ').convert(layout.value.toJson())}\n';

  GachaMachineLayout _parse(String source) =>
      GachaMachineLayout.fromJson(jsonDecode(source) as Map<String, dynamic>);

  Future<File> _file() async {
    final support = await getApplicationSupportDirectory();
    return File('${support.path}${Platform.pathSeparator}$_fileName');
  }
}
