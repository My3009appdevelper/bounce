import 'package:bounce_ball/features/community/community_leaderboard_dialog.dart';
import 'package:bounce_ball/features/community/models/community_member.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/features/social/social_sync.dart';
import 'package:bounce_ball/features/friends/friends_repository.dart';
import 'package:bounce_ball/features/friends/friends_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFriends extends FriendsRepository {
  _FakeFriends({this.linked = true});

  final bool linked;
  final calls = <String>[];
  var loads = 0;
  FriendsOverview overview = const FriendsOverview(
    code: 'K7PQM2XA',
    incoming: [FriendPlayer(userId: 'u1', username: 'Luna')],
    friends: [FriendPlayer(userId: 'u2', username: 'Max')],
  );

  @override
  bool get hasAccount => linked;

  @override
  Stream<Object?> get accountChanges => const Stream.empty();

  @override
  Future<FriendsOverview> load() async {
    loads++;
    return overview;
  }

  @override
  Future<void> respond(String userId, {required bool accept}) async {
    calls.add('respond $userId $accept');
  }

  @override
  Future<List<FriendGift>> claimGifts() async {
    final gifts = overview.gifts;
    overview = FriendsOverview(code: overview.code);
    return gifts;
  }

  @override
  Future<FriendRequestResult> sendRequest(String code) async {
    calls.add('send $code');
    return (accepted: false, username: 'Nube');
  }
}

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('es'),
  supportedLocales: const [Locale('es'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

late HomeSimulation _home;
var _saves = 0;

Widget _screen(
  _FakeFriends friends, {
  Future<bool> Function()? signIn,
  SocialSync? sync,
}) => _app(
  DefaultTabController(
    length: 1,
    child: Builder(
      builder: (context) => Scaffold(
        body: FriendsScreen(
          tabs: DefaultTabController.of(context),
          tabIndex: 0,
          simulation: _home,
          onProgressChanged: () => _saves++,
          repository: friends,
          sync: sync,
          signIn: signIn ?? () async => true,
        ),
      ),
    ),
  ),
);

void main() {
  setUp(() {
    _home = HomeSimulation(Progress());
    _saves = 0;
  });

  testWidgets('las listas se recargan solo cuando hay novedades', (
    tester,
  ) async {
    var summary = const SocialSummary();
    final sync = SocialSync(fetch: () async => summary);
    addTearDown(sync.dispose);
    final friends = _FakeFriends();
    await tester.pumpWidget(_screen(friends, sync: sync));
    await tester.pump();

    await sync.refresh();
    await tester.pump();
    await sync.refresh();
    await tester.pump();
    final before = friends.loads;

    await sync.refresh();
    await tester.pump();
    expect(friends.loads, before);

    summary = const SocialSummary(friendRequests: 1);
    await sync.refresh();
    await tester.pump();
    expect(friends.loads, before + 1);
  });

  testWidgets('recoger los regalos suma los materiales y guarda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final friends = _FakeFriends()
      ..overview = const FriendsOverview(
        code: 'K7PQM2XA',
        gifts: [
          FriendGift(material: 'madera', amount: 50, username: 'Luna'),
          FriendGift(material: 'madera', amount: 50, username: 'Max'),
        ],
      );
    await tester.pumpWidget(_screen(friends));
    await tester.pump();

    expect(find.text('Regalos (2)'), findsOneWidget);
    await tester.tap(find.text('Recoger'));
    await tester.pumpAndSettle();

    expect(_home.progress.diamonds, 100);
    expect(_saves, 1);
    expect(find.text('Recogiste +100 diamantes.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invitado ve el botón de Google del Perfil', (tester) async {
    var signIns = 0;
    await tester.pumpWidget(
      _screen(
        _FakeFriends(linked: false),
        signIn: () async {
          signIns++;
          return true;
        },
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Ingreso Google'));
    await tester.pump();
    expect(signIns, 1);
    expect(find.text('Abriendo Google…'), findsOneWidget);
    expect(find.byKey(const ValueKey('friend-code')), findsNothing);
  });

  testWidgets('muestra el código, las solicitudes y los amigos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final friends = _FakeFriends();

    await tester.pumpWidget(_screen(friends));
    await tester.pump();

    expect(find.text('K7PQ-M2XA'), findsOneWidget);
    expect(find.text('Luna'), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);
    expect(find.text('Tus amigos 1/50'), findsOneWidget);

    await tester.tap(find.byTooltip('Aceptar'));
    await tester.pumpAndSettle();
    expect(friends.calls, ['respond u1 true']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('agregar con código manda el código sin guion', (tester) async {
    final friends = _FakeFriends();
    await tester.pumpWidget(_screen(friends));
    await tester.pump();

    await tester.tap(find.text('Agregar con un código'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('friend-code-field')),
      'abcd-2345',
    );
    await tester.pump();
    await tester.tap(find.text('Enviar solicitud'));
    await tester.pumpAndSettle();

    expect(friends.calls, ['send ABCD2345']);
    expect(find.text('Solicitud enviada a Nube.'), findsOneWidget);
  });

  testWidgets('la clasificación permite agregar solo a quien no es amigo', (
    tester,
  ) async {
    CommunityMember member(int position, String id, String? state) =>
        CommunityMember.fromJson({
          'username': id,
          'position': position,
          'contributed_pixels': 100,
          'is_me': state == null,
          'user_id': id,
          'friend_state': state,
        });
    final added = <String?>[];

    await tester.pumpWidget(
      _app(
        CommunityLeaderboardDialog(
          leaders: [
            member(1, 'yo', null),
            member(2, 'nuevo', 'none'),
            member(3, 'amigo', 'friend'),
            member(4, 'invitado', 'unavailable'),
          ],
          onAddFriend: (member) async {
            added.add(member.userId);
            return (sent: true, message: 'Solicitud enviada.');
          },
        ),
      ),
    );

    expect(find.byTooltip('Agregar amigo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-friend-nuevo')));
    await tester.pump();

    expect(added, ['nuevo']);
    expect(find.text('Solicitud enviada.'), findsOneWidget);
    expect(find.byTooltip('Agregar amigo'), findsNothing);
    expect(find.byTooltip('Solicitud pendiente'), findsOneWidget);
  });
}
