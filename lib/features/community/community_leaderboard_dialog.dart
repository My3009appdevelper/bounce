import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/game_icons.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import '../factory/domain/progress.dart';
import 'models/community_member.dart';

/// Lo que pasó al pedir amistad desde la clasificación.
typedef CommunityFriendRequest = ({bool sent, String message});

/// Reusable ranking rows shared by the construction and completion views.
class CommunityLeaderboardTable extends StatelessWidget {
  const CommunityLeaderboardTable({
    super.key,
    required this.leaders,
    this.highlightCurrentPlayer = false,
    this.onAddFriend,
    this.requested = const {},
  });

  final List<CommunityMember> leaders;
  final bool highlightCurrentPlayer;

  /// Con ella, cada jugador que no es amigo tiene su botón "Agregar".
  final ValueChanged<CommunityMember>? onAddFriend;

  /// Ids a los que ya se les mandó solicitud desde esta ventana.
  final Set<String> requested;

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
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatWholeNumber(member.contribution.round()),
                      style: const TextStyle(
                        color: FactoryPalette.plaqueText,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (onAddFriend != null) ...[
                      const SizedBox(width: 6),
                      SizedBox.square(
                        dimension: 32,
                        child: _friendControl(member, text),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget? _friendControl(
    CommunityMember member,
    String Function(String, String) text,
  ) {
    final id = member.userId;
    if (id == null) return null;
    final state = requested.contains(id)
        ? CommunityFriendState.pending
        : member.friendState;
    return switch (state) {
      CommunityFriendState.none => WoodPlaqueButton(
        key: ValueKey('add-friend-$id'),
        tooltip: text('Add friend', 'Agregar amigo'),
        onPressed: () => onAddFriend?.call(member),
        size: WoodPlaqueSize.small,
        variant: WoodPlaqueConfig.communityActionButton,
        child: const Icon(
          Icons.person_add_alt_1_rounded,
          size: 16,
          color: FactoryPalette.plaqueText,
        ),
      ),
      CommunityFriendState.pending => Tooltip(
        message: text('Request pending', 'Solicitud pendiente'),
        child: const Icon(
          Icons.hourglass_top_rounded,
          size: 18,
          color: FactoryPalette.plaqueMuted,
        ),
      ),
      CommunityFriendState.friend => Tooltip(
        message: text('Friends', 'Amigos'),
        child: const GameIcon(GameIcon.friends, size: 22),
      ),
      CommunityFriendState.unavailable || null => null,
    };
  }
}

class CommunityLeaderboardDialog extends StatefulWidget {
  const CommunityLeaderboardDialog({
    super.key,
    required this.leaders,
    this.onAddFriend,
  });

  final List<CommunityMember> leaders;
  final Future<CommunityFriendRequest> Function(CommunityMember member)?
  onAddFriend;

  @override
  State<CommunityLeaderboardDialog> createState() =>
      _CommunityLeaderboardDialogState();
}

class _CommunityLeaderboardDialogState
    extends State<CommunityLeaderboardDialog> {
  final _requested = <String>{};
  String? _message;
  bool _sending = false;

  Future<void> _addFriend(CommunityMember member) async {
    final add = widget.onAddFriend;
    final id = member.userId;
    if (add == null || id == null || _sending) return;
    _sending = true;
    final result = await add(member);
    _sending = false;
    if (!mounted) return;
    setState(() {
      if (result.sent) _requested.add(id);
      _message = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final leaders = widget.leaders;
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    String text(String english, String spanishText) =>
        spanish ? spanishText : english;

    return BounceDialog(
      maxWidth: 420,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desiredHeight = leaders.isEmpty ? 212.0 : 480.0;
          final dialogHeight = math.min(desiredHeight, constraints.maxHeight);
          return SizedBox(
            width: 360,
            height: dialogHeight,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 40, 12, 12),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 192,
                        child: BounceDialogTitle(
                          child: Text(
                            text('Leaderboard', 'Clasificación'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: CommunityLeaderboardTable(
                          leaders: leaders,
                          onAddFriend: widget.onAddFriend == null
                              ? null
                              : _addFriend,
                          requested: _requested,
                        ),
                      ),
                      // El aviso va dentro: un snackbar quedaría detrás.
                      if (_message case final message?)
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: FactoryPalette.plaqueText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
                BounceDialogCloseButton(
                  tooltip: text('Close', 'Cerrar'),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
