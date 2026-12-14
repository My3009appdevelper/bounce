import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/community/community_artwork_construction.dart';

void main() {
  test('builds a public Storage URL with the default community bucket', () {
    expect(
      CommunityArtworkSource.publicUrlFor(
        'community-artworks/sakura.png',
        baseUrl: 'https://example.supabase.co',
      ),
      'https://example.supabase.co/storage/v1/object/public/'
      'community-artworks/sakura.png',
    );
  });

  testWidgets('renders a loaded artwork without a missing-image placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 120,
          height: 120,
          child: CommunityArtworkConstruction(
            imagePath: 'assets/images/fruits/arandano-12.webp',
            width: 12,
            height: 12,
            progress: 1,
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();

    expect(find.byType(RawImage), findsNWidgets(2));
    expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);
  });
}
