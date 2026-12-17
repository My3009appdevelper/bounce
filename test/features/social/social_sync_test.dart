import 'package:bounce_ball/features/social/social_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pregunta cada 30 segundos solo con el juego abierto', (
    tester,
  ) async {
    var asked = 0;
    final sync = SocialSync(
      fetch: () async {
        asked++;
        return const SocialSummary();
      },
    );
    addTearDown(sync.dispose);

    sync.setActive(true);
    await tester.pump();
    expect(asked, 1);

    await tester.pump(SocialSync.defaultInterval);
    expect(asked, 2);

    sync.setActive(false);
    await tester.pump(const Duration(minutes: 5));
    expect(asked, 2);

    // Al volver pregunta de una vez.
    sync.setActive(true);
    await tester.pump();
    expect(asked, 3);
    sync.setActive(false);
  });

  test('sin internet conserva lo último y avisa para reintentar', () async {
    var online = true;
    var beats = 0;
    final sync = SocialSync(
      fetch: () async => online
          ? SocialSummary.fromJson({'gifts': 2, 'friend_requests': 1})
          : throw Exception('sin red'),
    )..addListener(() => beats++);

    await sync.refresh();
    online = false;
    await sync.refresh();

    expect(sync.summary.gifts, 2);
    expect(sync.summary.friendRequests, 1);
    expect(beats, 2);
  });

  test('abrir Comunidad apaga su aviso', () async {
    var seen = 0;
    final sync = SocialSync(
      fetch: () async => const SocialSummary(returnedPets: 2, gifts: 1),
      markSeen: () async => seen++,
    );
    await sync.refresh();

    await sync.markCommunitySeen();
    await sync.markCommunitySeen();

    expect(seen, 1);
    expect(sync.summary.returnedPets, 0);
    expect(sync.summary.gifts, 1);
  });
}
