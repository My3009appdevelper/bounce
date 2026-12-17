import 'package:flutter/material.dart';

import '../../shared/widgets/game_icons.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';

class CommunitySquareActionButton extends StatelessWidget {
  const CommunitySquareActionButton({
    super.key,
    this.icon,
    this.image,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData? icon;

  /// Ícono del juego, en lugar de [icon].
  final String? image;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: Tooltip(
      message: tooltip,
      child: WoodPlaqueButton(
        onPressed: onPressed,
        size: WoodPlaqueSize.medium,
        variant: WoodPlaqueConfig.communityActionButton,
        child: switch (image) {
          final image? => Opacity(
            opacity: onPressed == null ? .45 : 1,
            child: GameIcon(image, size: 32),
          ),
          null => Icon(icon, color: FactoryPalette.plaqueText),
        },
      ),
    ),
  );
}
