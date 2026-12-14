import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bounce_ball/features/community/community_square_action_button.dart';

void main() {
  testWidgets('community action button is a 48px wood square with a tooltip', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CommunitySquareActionButton(
              icon: Icons.pets_rounded,
              tooltip: 'Mis Mascotas',
              onPressed: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    final button = find.byType(CommunitySquareActionButton);
    expect(tester.getSize(button), const Size(48, 48));
    expect(find.byTooltip('Mis Mascotas'), findsOneWidget);
    expect(find.text('Mis Mascotas'), findsNothing);

    await tester.tap(button);
    expect(tapped, isTrue);
  });
}
