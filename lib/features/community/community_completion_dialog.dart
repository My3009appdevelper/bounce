import 'package:flutter/material.dart';

import '../../shared/widgets/dialogs/completion_celebration.dart';
import 'community_artwork_construction.dart';
import 'models/community_room.dart';

abstract final class CommunityCompletionDialog {
  static Future<void> show(
    BuildContext context, {
    required CommunityRoom room,
  }) => CompletionCelebration.show(
    context,
    name: room.artwork.name,
    image: image(room),
  );

  static Widget image(CommunityRoom room) => ClipOval(
    child: CommunityArtworkConstruction(
      imagePath: room.artwork.imagePath,
      width: room.artwork.width,
      height: room.artwork.height,
      progress: 1,
    ),
  );
}
