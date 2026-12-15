import 'package:flutter/material.dart';

import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';

class CommunitySquareActionButton extends StatelessWidget {
  const CommunitySquareActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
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
        child: Icon(icon, color: FactoryPalette.plaqueText),
      ),
    ),
  );
}
