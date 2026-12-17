import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bounce_ball/features/community/community_artwork_construction.dart';

void main() {
  testWidgets('renders a loaded artwork without a missing-image placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 120,
          height: 120,
          child: CommunityArtworkConstruction(
            imagePath: 'assets/images/edificio/productos/01_fruteria/arandano.webp',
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
