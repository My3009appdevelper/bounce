import 'dart:io';

import 'package:bounce_ball/features/friends/home_visitors.dart';
import 'package:bounce_ball/features/friends/home_visitors_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  var now = DateTime.utc(2026);
  HomeVisitorsCache cache() => HomeVisitorsCache(directory, clock: () => now);

  setUp(() {
    now = DateTime.utc(2026);
    directory = Directory.systemTemp.createTempSync('visitors');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test('sin internet siguen los que no se han ido, con lo que queda', () async {
    await cache().save('yo', [
      {'user_id': 'a', 'username': 'Luna', 'seconds_left': 300},
      {'user_id': 'b', 'username': 'Max', 'seconds_left': 900.5},
    ]);

    now = now.add(const Duration(minutes: 6));
    final rows = await cache().load('yo');

    final visitor = FriendVisitor.fromJson(rows.single);
    expect(visitor.username, 'Max');
    expect(visitor.secondsLeft, closeTo(541, 1));

    now = now.add(const Duration(minutes: 10));
    expect(await cache().load('yo'), isEmpty);
  });

  test('otra cuenta, sin copia o copia rota no muestran a nadie', () async {
    expect(await cache().load('yo'), isEmpty);

    await cache().save('yo', [
      {'user_id': 'a', 'username': 'Luna', 'seconds_left': 300},
    ]);
    expect(await cache().load('otro'), isEmpty);

    File(
      '${directory.path}${Platform.pathSeparator}home_visitors.json',
    ).writeAsStringSync('{"user_id":');
    expect(await cache().load('yo'), isEmpty);
  });
}
