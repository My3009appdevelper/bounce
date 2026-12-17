import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bounce_ball/features/boosts/presentation/boost_signs.dart';
import 'package:bounce_ball/features/community/community_boost_panel.dart';
import 'package:bounce_ball/features/community/community_repository.dart';
import 'package:bounce_ball/features/community/community_service.dart';
import 'package:bounce_ball/features/community/models/community_boosts.dart';
import 'package:bounce_ball/features/community/models/community_room.dart';

const _curve = [
  0,
  1.0,
  1.1,
  1.2,
  1.3,
  1.4,
  1.5,
  1.6,
  1.7,
  1.8,
  1.9,
  2.1,
  2.3,
  2.5,
  2.7,
  2.9,
  3.1,
  3.3,
  3.5,
  3.7,
  3.9,
];

Map<String, dynamic> _roomJson({
  Map<String, dynamic> extra = const {},
  List<Map<String, dynamic>> boosts = const [],
  double multiplier = 1,
  Map<String, dynamic>? mine,
  bool withBoostFields = true,
}) => {
  'id': 'room-1',
  'status': 'active',
  'artwork': {
    'id': 'sakura',
    'name': 'Sakura',
    'image_path': 'japan/sakura-512.png',
    'width': 512,
    'height': 512,
    'required_pixels': 1000,
  },
  'target_pixels': 1000,
  'accumulated_pixels': 0,
  'pixels_per_second': 10,
  'ends_at': '2026-12-20T00:00:00Z',
  'last_calculated_at': '2026-12-16T00:00:00Z',
  'server_time': '2026-12-16T00:00:00Z',
  if (withBoostFields) ...{
    'boost_multiplier': multiplier,
    'boost_count': boosts.length,
    'active_boosts': boosts,
    'boost_settings': {
      'duration_minutes': 30,
      'cooldown_minutes': 20,
      'daily_limit': 12,
      'max_concurrent': 20,
      'bonus_curve': _curve,
    },
    'my_boosts':
        mine ??
        {
          'available_at': null,
          'blocked_by': null,
          'used_last_24h': 0,
          'daily_limit': 12,
          'my_total': 0,
        },
  },
  ...extra,
};

class _BoostService extends CommunityService {
  _BoostService(this.handler);

  final Future<dynamic> Function(String roomId, String requestId) handler;
  final calls = <(String, String)>[];

  @override
  Future<dynamic> activateBoost(String roomId, String requestId) {
    calls.add((roomId, requestId));
    return handler(roomId, requestId);
  }
}

void main() {
  group('CommunityBoosts', () {
    test('reads the server state of the room boosts', () {
      final room = CommunityRoom.fromJson(
        _roomJson(
          multiplier: 2.1,
          boosts: [
            {'ends_at': '2026-12-16T00:10:00Z', 'mine': true},
            {'ends_at': '2026-12-16T00:25:00Z', 'mine': false},
          ],
          mine: {
            'available_at': '2026-12-16T00:20:00Z',
            'blocked_by': 'cooldown',
            'used_last_24h': 3,
            'daily_limit': 12,
            'my_total': 5,
          },
        ),
      );

      final boosts = room.boosts!;
      expect(boosts.multiplier, 2.1);
      expect(boosts.count, 2);
      expect(boosts.nextEnd, DateTime.utc(2026, 12, 16, 0, 10));
      expect(boosts.lastEnd, DateTime.utc(2026, 12, 16, 0, 25));
      expect(boosts.myTotal, 5);
      expect(boosts.usedLast24h, 3);
      expect(boosts.block, CommunityBoostBlock.cooldown);
      expect(boosts.maxConcurrent, 20);
      expect(boosts.active.first.mine, isTrue);
      expect(boosts.active.last.mine, isFalse);
    });

    test('an older server without boosts leaves the room without them', () {
      final room = CommunityRoom.fromJson(_roomJson(withBoostFields: false));

      expect(room.boosts, isNull);
      expect(room.progressAt(DateTime.utc(2026, 12, 16, 0, 0, 10)), .1);
    });

    test('shows what the next boost would give, following the curve', () {
      CommunityBoosts withCount(int count) => CommunityRoom.fromJson(
        _roomJson(
          boosts: [
            for (var i = 0; i < count; i++)
              {'ends_at': '2026-12-16T00:30:00Z', 'mine': false},
          ],
        ),
      ).boosts!;

      expect(withCount(0).nextMultiplier, 2.0);
      expect(withCount(1).nextMultiplier, 2.1);
      expect(withCount(9).nextMultiplier, 2.9);
      expect(withCount(10).nextMultiplier, 3.1);
      expect(withCount(19).nextMultiplier, 4.9);
    });

    test('a room with the maximum number of boosts cannot take more', () {
      final boosts = CommunityRoom.fromJson(
        _roomJson(
          boosts: [
            for (var i = 0; i < 20; i++)
              {'ends_at': '2026-12-16T00:30:00Z', 'mine': false},
          ],
        ),
      ).boosts!;

      expect(boosts.isFull, isTrue);
      expect(boosts.canActivate(DateTime.utc(2026, 12, 16)), isFalse);
      expect(boosts.nextMultiplier, 4.9);
    });

    test('the cooldown counts down and then lets the player help again', () {
      final boosts = CommunityRoom.fromJson(
        _roomJson(
          mine: {
            'available_at': '2026-12-16T00:20:00Z',
            'blocked_by': 'cooldown',
            'used_last_24h': 1,
            'daily_limit': 12,
            'my_total': 1,
          },
        ),
      ).boosts!;

      expect(boosts.secondsUntilAvailable(DateTime.utc(2026, 12, 16)), 1200);
      expect(boosts.canActivate(DateTime.utc(2026, 12, 16)), isFalse);
      expect(
        boosts.secondsUntilAvailable(DateTime.utc(2026, 12, 16, 0, 20)),
        0,
      );
      expect(boosts.canActivate(DateTime.utc(2026, 12, 16, 0, 20, 1)), isTrue);
    });

    test('progress stops extrapolating when the earliest boost ends', () {
      final room = CommunityRoom.fromJson(
        _roomJson(
          multiplier: 2,
          extra: {'pixels_per_second': 20},
          boosts: [
            {'ends_at': '2026-12-16T00:00:10Z', 'mine': false},
          ],
        ),
      );

      // 10 s a 20 px/s = 200 px de 1000; después se espera la lectura nueva.
      expect(room.progressAt(DateTime.utc(2026, 12, 16, 0, 5)), .2);
    });

    test('keeps the boosts when only the heartbeat data is refreshed', () {
      final room = CommunityRoom.fromJson(
        _roomJson(
          multiplier: 2,
          boosts: [
            {'ends_at': '2026-12-16T00:30:00Z', 'mine': true},
          ],
        ),
      );

      final refreshed = room.withHeartbeat({
        'server_time': '2026-12-16T00:00:30Z',
        'player_count': 4,
      });

      expect(refreshed.boosts?.multiplier, 2);
      expect(refreshed.boosts?.count, 1);
      expect(refreshed.boosts?.active.single.mine, isTrue);
      expect(refreshed.boosts?.maxConcurrent, 20);
    });
  });

  group('CommunityRepository.activateBoost', () {
    test('sends the request id and returns the updated room', () async {
      final service = _BoostService(
        (_, _) async => _roomJson(
          multiplier: 2,
          boosts: [
            {'ends_at': '2026-12-16T00:30:00Z', 'mine': true},
          ],
        ),
      );
      final repository = CommunityRepository(service: service);

      final room = await repository.activateBoost('room-1', requestId: 'req-1');

      expect(service.calls, [('room-1', 'req-1')]);
      expect(room.boosts?.multiplier, 2);
      expect(room.boosts?.active.single.mine, isTrue);
    });

    test('request ids are unique', () {
      final ids = {
        for (var i = 0; i < 50; i++) CommunityRepository.newBoostRequestId(),
      };
      expect(ids.length, 50);
    });

    test('a server rejection becomes a definitive boost failure', () async {
      final service = _BoostService(
        (_, _) async => throw const PostgrestException(
          message: 'boost_cooldown',
          details: '2026-12-16T00:20:00+00:00',
        ),
      );
      final repository = CommunityRepository(service: service);

      await expectLater(
        repository.activateBoost('room-1', requestId: 'req-1'),
        throwsA(
          isA<CommunityBoostException>()
              .having(
                (e) => e.failure,
                'failure',
                CommunityBoostFailure.cooldown,
              )
              .having((e) => e.isDefinitive, 'definitive', isTrue)
              .having(
                (e) => e.availableAt,
                'availableAt',
                DateTime.utc(2026, 12, 16, 0, 20),
              ),
        ),
      );
    });

    test('maps every rejection reason the server can give', () {
      CommunityBoostFailure failure(String message) =>
          CommunityBoostException.fromServer(message, null).failure;

      expect(failure('boost_daily_limit'), CommunityBoostFailure.dailyLimit);
      expect(failure('boost_room_full'), CommunityBoostFailure.roomFull);
      expect(
        failure('boost_room_inactive'),
        CommunityBoostFailure.roomInactive,
      );
      expect(failure('boost_not_member'), CommunityBoostFailure.notMember);
      expect(
        failure('boost_receipt_required'),
        CommunityBoostFailure.receiptRequired,
      );
      expect(failure('algo raro'), CommunityBoostFailure.unknown);
      expect(
        CommunityBoostException.fromServer('algo raro', null).isDefinitive,
        isFalse,
      );
    });

    test('a network error is not a rejection and can be retried', () async {
      final service = _BoostService((_, _) async => throw Exception('network'));
      final repository = CommunityRepository(service: service);

      await expectLater(
        repository.activateBoost('room-1', requestId: 'req-1'),
        throwsA(isNot(isA<CommunityBoostException>())),
      );
    });

    test(
      'a database error that is not a boost rule is rethrown as is',
      () async {
        final service = _BoostService(
          (_, _) async =>
              throw const PostgrestException(message: 'permission denied'),
        );
        final repository = CommunityRepository(service: service);

        await expectLater(
          repository.activateBoost('room-1', requestId: 'req-1'),
          throwsA(isA<PostgrestException>()),
        );
      },
    );
  });

  group('CommunityBoostPanel', () {
    Widget host({
      required CommunityBoosts boosts,
      DateTime? now,
      bool spanish = false,
      bool busy = false,
      VoidCallback? onActivate,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: CommunityBoostPanel(
            boosts: boosts,
            now: now ?? DateTime.utc(2026, 12, 16),
            spanish: spanish,
            busy: busy,
            onActivate: onActivate,
          ),
        ),
      ),
    );

    CommunityBoosts parse({
      List<Map<String, dynamic>> boosts = const [],
      double multiplier = 1,
      Map<String, dynamic>? mine,
    }) => CommunityRoom.fromJson(
      _roomJson(boosts: boosts, multiplier: multiplier, mine: mine),
    ).boosts!;

    String status(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(CommunityBoostPanel.statusKey)).data!;

    testWidgets('offers the next boost and activates it when tapped', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(host(boosts: parse(), onActivate: () => taps++));

      expect(find.text('Room boost'), findsOneWidget);
      expect(find.text('×2.0'), findsOneWidget);
      expect(status(tester), '30 min');
      await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
      expect(taps, 1);
    });

    testWidgets('shows the small badge with the time left while boosted', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          boosts: parse(
            multiplier: 2.1,
            boosts: [
              {'ends_at': '2026-12-16T00:10:00Z', 'mine': false},
              {'ends_at': '2026-12-16T00:24:31Z', 'mine': true},
            ],
            mine: {
              'available_at': '2026-12-16T00:20:00Z',
              'blocked_by': 'cooldown',
              'used_last_24h': 1,
              'daily_limit': 12,
              'my_total': 1,
            },
          ),
          onActivate: () => taps++,
        ),
      );

      expect(find.byType(BoostActiveBadge), findsOneWidget);
      expect(find.byType(BoostOfferSign), findsNothing);
      expect(find.text('×2.1'), findsOneWidget);
      expect(status(tester), '24:31');
      expect(
        tester.getSize(find.byType(BoostActiveBadge)),
        const Size.square(CommunityBoostPanel.badgeDiameter),
      );
      expect(taps, 0);
    });

    testWidgets('shows the offer again when the player can help once more', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          now: DateTime.utc(2026, 12, 16, 0, 20, 1),
          boosts: parse(
            multiplier: 2.0,
            boosts: [
              {'ends_at': '2026-12-16T00:30:00Z', 'mine': true},
            ],
            mine: {
              'available_at': '2026-12-16T00:20:00Z',
              'blocked_by': 'cooldown',
              'used_last_24h': 1,
              'daily_limit': 12,
              'my_total': 1,
            },
          ),
          onActivate: () => taps++,
        ),
      );

      expect(find.byType(BoostOfferSign), findsOneWidget);
      expect(find.text('×2.1'), findsOneWidget);
      await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
      expect(taps, 1);
    });

    testWidgets('is disabled during the cooldown and says when it is ready', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          spanish: true,
          boosts: parse(
            mine: {
              'available_at': '2026-12-16T00:12:00Z',
              'blocked_by': 'cooldown',
              'used_last_24h': 1,
              'daily_limit': 12,
              'my_total': 1,
            },
          ),
          onActivate: () => taps++,
        ),
      );

      expect(status(tester), '12:00');
      await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
      expect(taps, 0);
    });

    testWidgets('becomes available again when the cooldown passes', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          now: DateTime.utc(2026, 12, 16, 0, 12, 1),
          boosts: parse(
            mine: {
              'available_at': '2026-12-16T00:12:00Z',
              'blocked_by': 'cooldown',
              'used_last_24h': 1,
              'daily_limit': 12,
              'my_total': 1,
            },
          ),
          onActivate: () => taps++,
        ),
      );

      expect(status(tester), '30 min');
      await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
      expect(taps, 1);
    });

    testWidgets('reports the daily limit', (tester) async {
      await tester.pumpWidget(
        host(
          boosts: parse(
            mine: {
              'available_at': '2026-12-16T05:00:00Z',
              'blocked_by': 'daily_limit',
              'used_last_24h': 12,
              'daily_limit': 12,
              'my_total': 4,
            },
          ),
          onActivate: () {},
        ),
      );

      expect(status(tester), '5:00:00');
      expect(
        find.byTooltip(RegExp('Daily limit reached \\(12\\)')),
        findsOneWidget,
      );
    });

    testWidgets(
      'is disabled while a request is running or without membership',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          host(boosts: parse(), busy: true, onActivate: () => taps++),
        );
        await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
        expect(taps, 0);

        await tester.pumpWidget(host(boosts: parse(), onActivate: null));
        await tester.tap(find.byKey(CommunityBoostPanel.buttonKey));
        expect(taps, 0);
      },
    );

    testWidgets('tells how many times the player has helped', (tester) async {
      await tester.pumpWidget(
        host(
          spanish: true,
          boosts: parse(
            mine: {
              'available_at': null,
              'blocked_by': null,
              'used_last_24h': 3,
              'daily_limit': 12,
              'my_total': 3,
            },
          ),
          onActivate: () {},
        ),
      );

      expect(find.byTooltip(RegExp('Has ayudado 3 veces')), findsOneWidget);
    });

    test('formats durations with hours only when needed', () {
      expect(CommunityBoostPanel.formatDuration(59), '00:59');
      expect(CommunityBoostPanel.formatDuration(1471), '24:31');
      expect(CommunityBoostPanel.formatDuration(3725), '1:02:05');
    });
  });
}
