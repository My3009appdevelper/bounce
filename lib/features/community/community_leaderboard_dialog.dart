import 'package:flutter/material.dart';

import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import '../factory/domain/progress.dart';
import 'models/community_member.dart';

/// Reusable ranking rows shared by the construction and completion views.
class CommunityLeaderboardTable extends StatelessWidget {
  const CommunityLeaderboardTable({
    super.key,
    required this.leaders,
    this.highlightCurrentPlayer = false,
  });

  final List<CommunityMember> leaders;
  final bool highlightCurrentPlayer;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    String text(String english, String spanishText) =>
        spanish ? spanishText : english;
    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
    );

    if (leaders.isEmpty) {
      return Center(
        child: Text(
          text('No contributions shown yet', 'Aún no hay puntuaciones.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: FactoryPalette.plaqueText),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(text('Player', 'Jugador'), style: labelStyle),
              ),
              Text(text('Score', 'Puntuación'), style: labelStyle),
            ],
          ),
        ),
        const Divider(color: FactoryPalette.plaqueMuted),
        Expanded(
          child: ListView.separated(
            itemCount: leaders.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: FactoryPalette.plaqueMuted),
            itemBuilder: (context, index) {
              final member = leaders[index];
              return ListTile(
                dense: true,
                tileColor: highlightCurrentPlayer && member.isMe
                    ? FactoryPalette.purchaseGlow.withValues(alpha: .12)
                    : null,
                leading: SizedBox(
                  width: 28,
                  child: Text(
                    '${member.position}.',
                    style: const TextStyle(color: FactoryPalette.plaqueText),
                  ),
                ),
                title: Text(
                  member.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: FactoryPalette.plaqueText),
                ),
                trailing: Text(
                  formatWholeNumber(member.contribution.round()),
                  style: const TextStyle(
                    color: FactoryPalette.plaqueText,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class CommunityLeaderboardDialog extends StatelessWidget {
  const CommunityLeaderboardDialog({super.key, required this.leaders});

  final List<CommunityMember> leaders;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    String text(String english, String spanishText) =>
        spanish ? spanishText : english;

    return BounceAlertDialog(
      title: WoodPlaqueTitle(
        size: WoodPlaqueSize.large,
        child: Text(
          text('Leaderboard', 'Clasificación'),
          textAlign: TextAlign.center,
        ),
      ),
      content: SizedBox(
        width: 360,
        height: leaders.isEmpty ? 72 : 340,
        child: CommunityLeaderboardTable(leaders: leaders),
      ),
      actions: [
        WoodPlaqueDialogButton(
          onPressed: () => Navigator.pop(context),
          label: text('Close', 'Cerrar'),
        ),
      ],
    );
  }
}
