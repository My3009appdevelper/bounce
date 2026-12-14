import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/community/community_repository.dart';
import 'package:bounce_ball/features/community/community_service.dart';
import 'package:bounce_ball/features/community/models/community_artwork.dart';
import 'package:bounce_ball/features/community/models/community_room.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';

class _CatalogService extends CommunityService {
  _CatalogService(this.response);

  final dynamic response;

  @override
  Future<dynamic> artworks() async => response;
}

void main() {
  test(
    'an artwork without a room starts at zero without aggregating rooms',
    () {
      final artwork = CommunityArtwork.fromJson({
        'id': 'artwork-1',
        'name': 'Sakura',
        'image_path': 'japan/sakura-512.png',
        'width': 512,
        'height': 512,
        'required_pixels': 262144,
      });

      final room = CommunityRoom.forArtwork(artwork);

      expect(room.hasRoom, isFalse);
      expect(room.progressAt(DateTime.utc(2026, 12, 12)), 0);
      expect(room.playerCount, 0);
      expect(room.petCount, 0);
      expect(room.openSlots, 100);
    },
  );

  test('a catalog candidate exposes only its own room capacity', () {
    final artwork = CommunityArtwork.fromJson({
      'id': 'artwork-1',
      'name': 'Sakura',
      'image_path': 'japan/sakura-512.png',
      'width': 512,
      'height': 512,
    });

    final room = CommunityRoom.forArtwork(
      artwork,
      state: {
        'id': 'room-1',
        'status': 'active',
        'target_pixels': 262144,
        'accumulated_pixels': 131072,
        'pixels_per_second': 0,
        'player_count': 99,
        'max_players': 100,
        'ends_at': '2026-12-19T00:00:00Z',
        'last_calculated_at': '2026-12-12T00:00:00Z',
      },
    );

    expect(room.hasRoom, isTrue);
    expect(room.openSlots, 1);
    expect(room.isJoinable, isTrue);
    expect(room.progressAt(DateTime.utc(2026, 12, 12)), 0.5);
  });

  test('a heartbeat acknowledgement preserves the room snapshot', () {
    final artwork = CommunityArtwork.fromJson({
      'id': 'artwork-1',
      'name': 'Sakura',
      'image_path': 'japan/sakura-512.png',
      'width': 512,
      'height': 512,
    });
    final room = CommunityRoom.forArtwork(
      artwork,
      state: {
        'id': 'room-1',
        'status': 'active',
        'target_pixels': 262144,
        'accumulated_pixels': 100,
        'pixels_per_second': 2,
        'player_count': 1,
        'pet_count': 2,
        'ends_at': '2026-12-19T00:00:00Z',
        'last_calculated_at': '2026-12-12T00:00:00Z',
      },
    );

    final updated = room.withHeartbeat({
      'active': true,
      'player_count': 2,
      'available_slots': 98,
      'max_players': 100,
      'server_time': '2026-12-12T00:00:30Z',
    });

    expect(updated.id, 'room-1');
    expect(updated.accumulated, 100);
    expect(updated.rate, 2);
    expect(updated.playerCount, 2);
    expect(updated.openSlots, 98);
  });

  test('pet settings and expiry survive a partial heartbeat', () {
    final room = CommunityRoom.forArtwork(
      CommunityArtwork.fromJson({
        'id': 'artwork-1',
        'name': 'Sakura',
        'image_path': '',
        'width': 512,
        'height': 512,
      }),
      state: {
        'id': 'room-1',
        'status': 'active',
        'target_pixels': 1000,
        'accumulated_pixels': 100,
        'pixels_per_second': 3,
        'pet_count': 2,
        'my_pet_count': 1,
        'active_pets': [
          {'pet_id': 'hamster_white', 'quantity': 2},
        ],
        'pet_settings': {
          'base_pixels_per_second': .5,
          'max_level_bonus': 10,
          'levels_for_half_bonus': 39,
          'max_hours': 24,
        },
        'next_return_at': '2026-12-12T00:00:20Z',
        'ends_at': '2026-12-19T00:00:00Z',
        'last_calculated_at': '2026-12-12T00:00:00Z',
      },
    ).withHeartbeat({'server_time': '2026-12-12T00:00:15Z'});

    expect(room.petCount, 2);
    expect(room.myPetCount, 1);
    expect(room.activePets, {'hamster_white': 2});
    expect(room.progressAt(DateTime.utc(2026, 12, 12, 0, 0, 25)), .16);
    expect(room.petSettings!.rateForLevel(1), .5);
    expect(room.petSettings!.rateForLevel(2), .75);
    expect(room.petSettings!.rateForLevel(10), 2.375);
    expect(room.petSettings!.rateForLevel(40), 5.5);
    expect(room.petSettings!.rateForLevel(0), 0);
    expect(room.petSettings!.maxHours, 24);
  });

  test('cached community pet assignments survive save migration', () {
    final progress = Progress()
      ..communityPetStateUserId = 'player-1'
      ..communityPetAssignments = [
        {
          'id': 'assignment-1',
          'room_id': 'room-1',
          'pet_id': 'hamster_white',
          'level': 10,
          'pixels_per_second': 2.375,
          'return_at': '2026-12-13T00:00:00.000Z',
        },
      ];

    final restored = Progress.fromJson(progress.toJson(), version: 26);

    expect(restored.communityPetStateUserId, 'player-1');
    expect(restored.communityPetAssignments, progress.communityPetAssignments);
  });

  test(
    'a pet artwork without a candidate keeps its capacity and badge',
    () async {
      final repository = CommunityRepository(
        service: _CatalogService([
          {
            'artwork': {
              'id': 'artwork-1',
              'name': 'Sakura',
              'image_path': '',
              'width': 512,
              'height': 512,
            },
            'room': null,
            'room_id': null,
            'player_count': 0,
            'pet_count': 0,
            'max_players': 10,
            'available_slots': 10,
            'server_time': '2026-12-12T00:00:00Z',
          },
        ]),
      );

      final room = (await repository.catalog()).single;
      expect(room.hasRoom, isFalse);
      expect(room.petCount, 0);
      expect(room.openSlots, 10);
      expect(room.progressAt(room.serverTime), 0);
    },
  );

  test('the catalog keeps one candidate room per artwork', () async {
    final artwork = {
      'id': 'artwork-1',
      'name': 'Sakura',
      'image_path': 'japan/sakura-512.png',
      'width': 512,
      'height': 512,
    };
    final roomState = {
      'id': 'room-1',
      'status': 'active',
      'target_pixels': 262144,
      'accumulated_pixels': 10,
      'pixels_per_second': 0,
      'player_count': 12,
      'ends_at': '2026-12-19T00:00:00Z',
      'last_calculated_at': '2026-12-12T00:00:00Z',
    };

    final repository = CommunityRepository(
      service: _CatalogService([
        {'artwork': artwork, 'room': roomState},
        {
          'artwork': artwork,
          'room': {...roomState, 'id': 'room-2'},
        },
      ]),
    );

    final catalog = await repository.catalog();

    expect(catalog, hasLength(1));
    expect(catalog.single.artwork.id, 'artwork-1');
    expect(catalog.single.id, 'room-1');
    expect(catalog.single.playerCount, 12);
  });

  test('multiple community reservations survive the save migration', () {
    final progress = Progress()
      ..communityReservations.addAll([
        {
          'room_id': 'room-1',
          'request_id': 'request-1',
          'balls': [
            {
              'fruit_id': 'blueberry',
              'level': 1,
              'quantity': 1,
              'ball_ids': ['blueberry:unit:0'],
            },
          ],
        },
        {
          'room_id': 'room-2',
          'request_id': 'request-2',
          'balls': [
            {
              'fruit_id': 'cherry',
              'level': 2,
              'quantity': 1,
              'ball_ids': ['cherry:unit:0', 'cherry:unit:1'],
            },
          ],
        },
      ])
      ..unlockCommunityArtwork('artwork-1');

    final restored = Progress.fromJson(progress.toJson(), version: 26);

    expect(restored.communityReservations, hasLength(2));
    expect(restored.communityReservations[1]['room_id'], 'room-2');
    expect(restored.isCommunityArtworkUnlocked('artwork-1'), isTrue);
  });

  test('the old single reservation format is still readable', () {
    final restored = Progress.fromJson({
      ...Progress().toJson(),
      'communityReservation': {
        'room_id': 'legacy-room',
        'request_id': 'legacy-request',
        'balls': <Map<String, dynamic>>[],
      },
    }, version: 26);

    expect(restored.communityReservations, hasLength(1));
    expect(restored.communityReservations.single['room_id'], 'legacy-room');
  });
}
