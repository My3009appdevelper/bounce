import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/community/community_leaderboard_dialog.dart';
import 'package:bounce_ball/features/community/models/community_member.dart';

void main() {
  testWidgets('leaderboard dialog shows players and their scores', (
    tester,
  ) async {
    final leaders = [
      CommunityMember.fromJson({
        'username': 'Mau',
        'position': 1,
        'contributed_pixels': 845,
      }),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CommunityLeaderboardDialog(leaders: leaders),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('Player'), findsOneWidget);
    expect(find.text('Score'), findsOneWidget);
    expect(find.text('Mau'), findsOneWidget);
    expect(find.text('845'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
