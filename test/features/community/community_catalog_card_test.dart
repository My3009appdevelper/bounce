import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/shared/widgets/game_icons.dart';

import 'package:bounce_ball/shared/widgets/progress/factory_progress_bar.dart';
import 'package:bounce_ball/features/community/community_room_card.dart';
import 'package:bounce_ball/features/community/models/community_artwork.dart';
import 'package:bounce_ball/features/community/models/community_room.dart';

void main() {
  testWidgets('catalog card keeps the compact community information layout', (
    tester,
  ) async {
    final artwork = CommunityArtwork.fromJson({
      'id': 'artwork-1',
      'name': 'Sakura',
      'image_path': 'assets/images/edificio/productos/01_fruteria/arandano.webp',
      'width': 12,
      'height': 12,
      'required_pixels': 262144,
    });
    final room = CommunityRoom.forArtwork(
      artwork,
      state: {
        'id': 'room-1',
        'status': 'active',
        'target_pixels': 262144,
        'accumulated_pixels': 131072,
        'pixels_per_second': 0,
        'player_count': 3,
        'pet_count': 4,
        'max_players': 10,
        'ends_at': '2026-12-19T00:00:00Z',
        'last_calculated_at': '2026-12-12T00:00:00Z',
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CommunityCatalogRoomCard(room: room, progress: .5),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Sakura'), findsOneWidget);
    expect(find.byType(FactoryProgressBar), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.pets,
      ),
      findsOneWidget,
    );
    expect(find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.constructions,
      ), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsNothing);
    expect(find.textContaining('px'), findsNothing);
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets('pet constructions show the paw badge and working indicator', (
    tester,
  ) async {
    final room = CommunityRoom.forArtwork(
      CommunityArtwork.fromJson({
        'id': 'artwork-1',
        'name': 'Sakura',
        'image_path': 'assets/images/edificio/productos/01_fruteria/arandano.webp',
        'width': 512,
        'height': 512,
      }),
      state: {'player_count': 2, 'pet_count': 3},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CommunityCatalogRoomCard(room: room, progress: .5),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.pets,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.circle), findsNothing);
    expect(find.byWidgetPredicate(
        (w) => w is GameIcon && w.asset == GameIcon.constructions,
      ), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });
}
