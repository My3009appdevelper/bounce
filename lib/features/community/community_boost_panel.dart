import 'package:flutter/material.dart';

import '../../shared/widgets/game_icons.dart';
import '../boosts/presentation/boost_signs.dart';
import 'models/community_boosts.dart';

/// Boost comunitario con los mismos círculos que el resto del juego: el letrero
/// con el botón de activar cuando el jugador aún no ayudó (o ya puede volver a
/// hacerlo) y el círculo pequeño con el tiempo restante mientras su boost sigue
/// en marcha. En ambos casos se ve un tiempo.
class CommunityBoostPanel extends StatelessWidget {
  const CommunityBoostPanel({
    super.key,
    required this.boosts,
    required this.now,
    required this.spanish,
    required this.busy,
    required this.onActivate,
  });

  final CommunityBoosts boosts;
  final DateTime now;
  final bool spanish;

  /// Hay una activación en curso.
  final bool busy;

  /// Null cuando el jugador no puede participar (por ejemplo, no es miembro).
  final VoidCallback? onActivate;

  /// Mismos tamaños que los círculos del edificio y de Mascotas.
  static const offerDiameter = 104.0;
  static const badgeDiameter = 64.0;

  static const buttonKey = ValueKey('community-boost-button');
  static const statusKey = ValueKey('community-boost-status');

  String _t(String en, String es) => spanish ? es : en;

  static String formatMultiplier(double value) =>
      '×${value.toStringAsFixed(1)}';

  static String formatDuration(int seconds) {
    final total = seconds < 0 ? 0 : seconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final secs = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  int _secondsUntil(DateTime? at) {
    if (at == null) return 0;
    final milliseconds = at.difference(now).inMilliseconds;
    return milliseconds <= 0 ? 0 : (milliseconds / 1000).ceil();
  }

  /// Cuándo termina el último boost de este jugador, o null si no tiene uno.
  DateTime? get _myEnd {
    DateTime? latest;
    for (final boost in boosts.active) {
      if (!boost.mine) continue;
      if (latest == null || boost.endsAt.isAfter(latest)) {
        latest = boost.endsAt;
      }
    }
    return latest;
  }

  /// Tiempo que se muestra en el letrero: la duración del boost si se puede
  /// activar, o lo que falta para poder hacerlo.
  String get _offerCaption {
    final wait = boosts.secondsUntilAvailable(now);
    if (wait > 0) return formatDuration(wait);
    if (boosts.isFull) return formatDuration(_secondsUntil(boosts.nextEnd));
    return '${boosts.durationMinutes} min';
  }

  String get _tooltip {
    final wait = boosts.secondsUntilAvailable(now);
    final help = _t(
      'You have helped ${boosts.myTotal} times in this room.',
      'Has ayudado ${boosts.myTotal} veces en esta sala.',
    );
    if (boosts.isFull) {
      return _t(
        'The room already has the maximum number of boosts.',
        'La sala ya tiene el máximo de boosts.',
      );
    }
    if (boosts.block == CommunityBoostBlock.dailyLimit && wait > 0) {
      return _t(
        'Daily limit reached (${boosts.dailyLimit}). Next in '
            '${formatDuration(wait)}. $help',
        'Límite diario alcanzado (${boosts.dailyLimit}). Siguiente en '
            '${formatDuration(wait)}. $help',
      );
    }
    if (wait > 0) {
      return _t(
        'You can help again in ${formatDuration(wait)}. $help',
        'Podrás ayudar de nuevo en ${formatDuration(wait)}. $help',
      );
    }
    return _t(
      'Boost the whole room for ${boosts.durationMinutes} min '
          '(${formatMultiplier(boosts.nextMultiplier)}). $help',
      'Acelera toda la sala durante ${boosts.durationMinutes} min '
          '(${formatMultiplier(boosts.nextMultiplier)}). $help',
    );
  }

  @override
  Widget build(BuildContext context) {
    final myEnd = _myEnd;
    final canActivate = boosts.canActivate(now);
    if (myEnd != null && !canActivate) {
      return BoostActiveBadge(
        diameter: badgeDiameter,
        tooltip: _tooltip,
        icon: GameIcon.roomBoost,
        label: _t('Room', 'Sala'),
        value: formatMultiplier(boosts.multiplier),
        time: formatDuration(_secondsUntil(myEnd)),
        timeKey: statusKey,
      );
    }
    final enabled = onActivate != null && !busy && canActivate;
    return BoostOfferSign(
      diameter: offerDiameter,
      tooltip: _tooltip,
      title: _t('Room boost', 'Boost de sala'),
      icon: GameIcon.roomBoost,
      value: formatMultiplier(boosts.nextMultiplier),
      caption: _offerCaption,
      onActivate: enabled ? onActivate : null,
      activateKey: buttonKey,
      captionKey: statusKey,
    );
  }
}
