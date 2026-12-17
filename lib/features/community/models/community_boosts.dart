/// Por qué el jugador no puede activar un boost ahora mismo.
enum CommunityBoostBlock { none, cooldown, dailyLimit }

/// Un boost vigente en la sala. [mine] indica si lo activó este jugador.
class CommunityActiveBoost {
  const CommunityActiveBoost({required this.endsAt, required this.mine});

  final DateTime endsAt;
  final bool mine;
}

/// Estado de los boosts comunitarios de una sala, tal como lo calcula el
/// servidor. El cliente solo lo muestra: la curva sirve únicamente para
/// anticipar cuánto subiría el siguiente boost.
class CommunityBoosts {
  const CommunityBoosts({
    required this.multiplier,
    required this.active,
    required this.durationMinutes,
    required this.cooldownMinutes,
    required this.dailyLimit,
    required this.maxConcurrent,
    required this.curve,
    required this.block,
    required this.availableAt,
    required this.usedLast24h,
    required this.myTotal,
  });

  /// Devuelve null si el servidor aún no trae boosts comunitarios.
  static CommunityBoosts? tryParse(Map<String, dynamic> json) {
    final settings = json['boost_settings'];
    if (settings is! Map) return null;
    final mine = json['my_boosts'];
    final myState = mine is Map ? mine : const {};
    final curve = [
      for (final value in (settings['bonus_curve'] as List?) ?? const [])
        (value as num).toDouble(),
    ];
    return CommunityBoosts(
      multiplier: (json['boost_multiplier'] as num?)?.toDouble() ?? 1,
      active: [
        for (final item in (json['active_boosts'] as List?) ?? const [])
          if (item is Map && DateTime.tryParse('${item['ends_at']}') != null)
            CommunityActiveBoost(
              endsAt: DateTime.parse('${item['ends_at']}'),
              mine: item['mine'] == true,
            ),
      ],
      durationMinutes: (settings['duration_minutes'] as num?)?.toInt() ?? 30,
      cooldownMinutes: (settings['cooldown_minutes'] as num?)?.toInt() ?? 20,
      dailyLimit: (settings['daily_limit'] as num?)?.toInt() ?? 12,
      maxConcurrent:
          (settings['max_concurrent'] as num?)?.toInt() ??
          (curve.length > 1 ? curve.length - 1 : 1),
      curve: curve,
      block: switch (myState['blocked_by']) {
        'cooldown' => CommunityBoostBlock.cooldown,
        'daily_limit' => CommunityBoostBlock.dailyLimit,
        _ => CommunityBoostBlock.none,
      },
      availableAt: DateTime.tryParse('${myState['available_at'] ?? ''}'),
      usedLast24h: (myState['used_last_24h'] as num?)?.toInt() ?? 0,
      myTotal: (myState['my_total'] as num?)?.toInt() ?? 0,
    );
  }

  final double multiplier;
  final List<CommunityActiveBoost> active;
  final int durationMinutes, cooldownMinutes, dailyLimit, maxConcurrent;
  final List<double> curve;
  final CommunityBoostBlock block;
  final DateTime? availableAt;
  final int usedLast24h;

  /// Cuántas veces este jugador ha ayudado en esta sala.
  final int myTotal;

  int get count => active.length;
  bool get isActive => active.isNotEmpty;
  bool get isFull => count >= maxConcurrent;

  /// El boost que termina primero; con él cambia el ritmo de la sala.
  DateTime? get nextEnd => active.isEmpty
      ? null
      : active
            .map((boost) => boost.endsAt)
            .reduce((a, b) => a.isBefore(b) ? a : b);

  /// El que termina al último: cuando acaba, la sala vuelve a su ritmo base.
  DateTime? get lastEnd => active.isEmpty
      ? null
      : active
            .map((boost) => boost.endsAt)
            .reduce((a, b) => a.isAfter(b) ? a : b);

  /// Multiplicador que tendría la sala con un boost más.
  double get nextMultiplier {
    if (curve.isEmpty) return multiplier;
    return 1 + curve[(count + 1).clamp(0, curve.length - 1).toInt()];
  }

  /// Segundos que faltan para poder activar otro, o 0 si ya se puede.
  int secondsUntilAvailable(DateTime now) {
    final at = availableAt;
    if (block == CommunityBoostBlock.none || at == null) return 0;
    final remaining = at.difference(now).inMilliseconds;
    return remaining <= 0 ? 0 : (remaining / 1000).ceil();
  }

  bool canActivate(DateTime now) => !isFull && secondsUntilAvailable(now) == 0;

  /// Mismas claves que entrega el servidor, para conservar el estado cuando
  /// solo se actualiza una parte de la sala.
  Map<String, dynamic> toJson() => {
    'boost_multiplier': multiplier,
    'boost_count': count,
    'active_boosts': [
      for (final boost in active)
        {'ends_at': boost.endsAt.toIso8601String(), 'mine': boost.mine},
    ],
    'boost_settings': {
      'duration_minutes': durationMinutes,
      'cooldown_minutes': cooldownMinutes,
      'daily_limit': dailyLimit,
      'max_concurrent': maxConcurrent,
      'bonus_curve': curve,
    },
    'my_boosts': {
      'available_at': availableAt?.toIso8601String(),
      'blocked_by': switch (block) {
        CommunityBoostBlock.none => null,
        CommunityBoostBlock.cooldown => 'cooldown',
        CommunityBoostBlock.dailyLimit => 'daily_limit',
      },
      'used_last_24h': usedLast24h,
      'daily_limit': dailyLimit,
      'my_total': myTotal,
    },
  };
}

/// Motivo por el que el servidor rechazó activar un boost.
enum CommunityBoostFailure {
  cooldown,
  dailyLimit,
  roomFull,
  roomInactive,
  notMember,
  receiptRequired,
  unknown,
}

class CommunityBoostException implements Exception {
  const CommunityBoostException(this.failure, {this.availableAt});

  /// Convierte el mensaje del servidor (por ejemplo `boost_cooldown`) en un
  /// motivo. [detail] trae, cuando existe, el instante en que se podrá reintentar.
  factory CommunityBoostException.fromServer(String message, String? detail) {
    final failure = switch (message.trim()) {
      'boost_cooldown' => CommunityBoostFailure.cooldown,
      'boost_daily_limit' => CommunityBoostFailure.dailyLimit,
      'boost_room_full' => CommunityBoostFailure.roomFull,
      'boost_room_inactive' => CommunityBoostFailure.roomInactive,
      'boost_not_member' => CommunityBoostFailure.notMember,
      'boost_receipt_required' => CommunityBoostFailure.receiptRequired,
      _ => CommunityBoostFailure.unknown,
    };
    return CommunityBoostException(
      failure,
      availableAt: DateTime.tryParse(detail ?? ''),
    );
  }

  /// Los rechazos del servidor son definitivos: no se reintentan con el mismo
  /// identificador. Un error de red sí, porque la petición pudo haber llegado.
  bool get isDefinitive => failure != CommunityBoostFailure.unknown;

  final CommunityBoostFailure failure;
  final DateTime? availableAt;

  @override
  String toString() => 'CommunityBoostException($failure)';
}
