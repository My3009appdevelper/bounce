import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

/// Copia en el teléfono de quién está en mi casa y a qué hora se va, para que
/// sigan ahí al abrir sin internet. Guarda las filas tal como llegan del
/// servidor.
class HomeVisitorsCache {
  HomeVisitorsCache(Directory directory, {DateTime Function()? clock})
    : _file = File(
        '${directory.path}${Platform.pathSeparator}home_visitors.json',
      ),
      _clock = clock ?? DateTime.now;

  final File _file;
  final DateTime Function() _clock;

  Future<void> save(String userId, List<Map<String, dynamic>> rows) async {
    final now = _clock();
    try {
      await _file.writeAsString(
        jsonEncode({
          'user_id': userId,
          'visitors': [
            for (final row in rows)
              {
                ...row,
                'leaves_at': now
                    .add(
                      Duration(
                        seconds: (row['seconds_left'] as num? ?? 0).round(),
                      ),
                    )
                    .toUtc()
                    .toIso8601String(),
              },
          ],
        }),
      );
    } on FileSystemException catch (error) {
      // Sin copia solo se pierde el ver las visitas sin internet.
      debugPrint('[HOME][VISITORS_CACHE] $error');
    }
  }

  /// Los de [userId] que aún no se han ido, con lo que les queda ahora.
  Future<List<Map<String, dynamic>>> load(String userId) async {
    try {
      final data =
          jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      if (data['user_id'] != userId) return const [];
      final now = _clock();
      return [
        for (final row in (data['visitors'] as List).cast<Map>())
          if (DateTime.parse(row['leaves_at'] as String).difference(now)
              case final left when left > Duration.zero)
            {
              ...Map<String, dynamic>.from(row),
              'seconds_left': left.inMilliseconds / 1000,
            },
      ];
    } catch (error) {
      // Aún no hay copia, o quedó a medias.
      debugPrint('[HOME][VISITORS_CACHE] $error');
      return const [];
    }
  }
}
