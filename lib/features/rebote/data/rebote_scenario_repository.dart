import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../domain/rebote_scenario.dart';

/// El escenario de Rebote. El juego trae uno en sus recursos; en desarrollo,
/// el Editor Defense guarda el suyo en el teléfono y ese manda.
class ReboteScenarioRepository {
  ReboteScenarioRepository({this.directory, this.drafts = kDebugMode});

  /// Dónde se guarda el borrador; sin darlo, en los datos de la app.
  final Directory? directory;
  final bool drafts;

  static const asset = 'assets/scenarios/rebote/escenario.json';

  Future<ReboteScenario> load() async {
    if (drafts) {
      try {
        final file = await _draft();
        if (await file.exists()) return _decode(await file.readAsString());
      } catch (error) {
        debugPrint('[REBOTE][SCENARIO] Borrador ignorado: $error');
      }
    }
    return bundled();
  }

  /// El que viene con el juego.
  Future<ReboteScenario> bundled() async {
    try {
      return _decode(await rootBundle.loadString(asset));
    } catch (error) {
      debugPrint('[REBOTE][SCENARIO] $asset: $error');
      return ReboteScenario.classic();
    }
  }

  Future<void> saveDraft(ReboteScenario scenario) async {
    final file = await _draft();
    await file.parent.create(recursive: true);
    await file.writeAsString(encode(scenario));
  }

  Future<void> discardDraft() async {
    final file = await _draft();
    if (await file.exists()) await file.delete();
  }

  static String encode(ReboteScenario scenario) =>
      jsonEncode(scenario.toJson());

  ReboteScenario _decode(String source) =>
      ReboteScenario.fromJson(jsonDecode(source) as Map<String, dynamic>);

  Future<File> _draft() async {
    final root = directory ?? await getApplicationSupportDirectory();
    final separator = Platform.pathSeparator;
    // Los borradores de mapas anteriores (`escenario.json`, `serpiente.json`
    // y `zigzag.json`) se quedan guardados, pero ya no se leen.
    return File('${root.path}${separator}rebote${separator}casa.json');
  }
}
