import 'dart:collection';
import 'dart:math' as math;
import 'boost_balance.dart';
import '../../../core/formatting/economy_amount.dart';

/// Uses game time, not wall time. No timers or advertising SDK.
///
/// El estado se guarda con [toJson] y se restaura con [BoostManager.fromJson].
/// Todos los tiempos se guardan como segundos restantes de juego: mientras la
/// app está cerrada los boosts no avanzan ni caducan.
class BoostManager {
  BoostManager({math.Random? random}) : _random = random ?? math.Random();

  /// Restaura el estado guardado. Ignora lo que no entienda (tipos, claves o
  /// valores inválidos) y se queda con el valor inicial correspondiente.
  factory BoostManager.fromJson(Object? json, {math.Random? random}) {
    final manager = BoostManager(random: random);
    if (json is! Map) return manager;

    BoostKind? kindOf(Object? name) {
      for (final kind in BoostKind.values) {
        if (kind.name == name) return kind;
      }
      return null;
    }

    double? seconds(Object? value, double maximum) {
      if (value is! num || !value.isFinite || value <= 0) return null;
      return math.min(value.toDouble(), maximum);
    }

    // Tiempo de juego transcurrido: solo importa hasta llenar la ventana de
    // ingresos, que es lo único que lo usa de forma absoluta.
    final tracked = seconds(json['time'], BoostBalance.incomeWindow);
    manager._time = tracked ?? 0;

    final active = json['active'];
    if (active is Map) {
      for (final entry in active.entries) {
        final kind = kindOf(entry.key);
        final remaining = seconds(entry.value, BoostBalance.duration);
        if (kind == null || kind == BoostKind.goldRain || remaining == null) {
          continue;
        }
        manager._ends[kind] = manager._time + remaining;
      }
    }

    final cooldowns = json['cooldowns'];
    if (cooldowns is Map) {
      for (final entry in cooldowns.entries) {
        final kind = kindOf(entry.key);
        final remaining = seconds(
          entry.value,
          math.max(BoostBalance.rainCooldown, BoostBalance.dismissedCooldown) +
              BoostBalance.duration +
              BoostBalance.expiredCooldown,
        );
        if (kind == null || remaining == null) continue;
        manager._eligibleAt[kind] = manager._time + remaining;
      }
    }

    final nextOfferIn = seconds(
      json['nextOfferIn'],
      math.max(BoostBalance.firstOfferDelay, BoostBalance.offerInterval),
    );
    manager._nextOffer = manager._time + (nextOfferIn ?? 0);

    final offer = kindOf(json['offer']);
    final offerRemaining = seconds(
      json['offerRemaining'],
      BoostBalance.offerDuration,
    );
    if (offer != null &&
        offer.scope == BoostScope.factory &&
        offerRemaining != null &&
        !manager.active(offer)) {
      manager.offer = offer;
      manager._offerEnd = manager._time + offerRemaining;
    }

    final petNextOfferIn = seconds(
      json['petNextOfferIn'],
      math.max(BoostBalance.firstOfferDelay, BoostBalance.offerInterval),
    );
    manager._petNextOffer = manager._time + (petNextOfferIn ?? 0);
    final petOffer = kindOf(json['petOffer']);
    final petOfferRemaining = seconds(
      json['petOfferRemaining'],
      BoostBalance.offerDuration,
    );
    if (petOffer != null &&
        petOffer.scope == BoostScope.pets &&
        petOfferRemaining != null &&
        !manager.active(petOffer)) {
      manager.petOffer = petOffer;
      manager._petOfferEnd = manager._time + petOfferRemaining;
    }

    final samples = json['samples'];
    if (samples is List) {
      for (final raw in samples) {
        if (raw is! Map) continue;
        final ago = raw['ago'];
        final gold = raw['gold'] is String
            ? BigInt.tryParse(raw['gold'] as String)
            : null;
        if (ago is! num ||
            !ago.isFinite ||
            ago < 0 ||
            ago >= BoostBalance.incomeWindow ||
            gold == null ||
            gold < BigInt.zero) {
          continue;
        }
        final time = manager._time - ago.toDouble();
        if (time <= 0) continue;
        manager._samples.add((time: time, gold: gold));
        manager._sampleGold += gold;
      }
    }
    return manager;
  }

  final math.Random _random;
  final _ends = <BoostKind, double>{};
  final _eligibleAt = <BoostKind, double>{};
  final _samples = Queue<({double time, BigInt gold})>();
  double _time = 0;
  double _nextOffer = BoostBalance.firstOfferDelay;
  double _offerEnd = 0;
  BigInt _sampleGold = BigInt.zero, _bucketGold = BigInt.zero;
  double _bucketTime = 0;
  BoostKind? offer;

  // Las ofertas de Mascotas llevan su propio temporizador: se ven en esa
  // pestaña y no compiten con las del Edificio.
  double _petNextOffer = BoostBalance.firstOfferDelay;
  double _petOfferEnd = 0;
  BoostKind? petOffer;

  /// Si [kind] está ofrecido ahora mismo (en el Edificio o en Mascotas).
  bool isOffered(BoostKind kind) => offer == kind || petOffer == kind;
  double remaining(BoostKind kind) => math.max(0.0, (_ends[kind] ?? 0) - _time);
  bool active(BoostKind kind) => remaining(kind) > 0;
  int get goldMultiplier =>
      active(BoostKind.goldRush) ? BoostBalance.goldMultiplier : 1;
  double get speedMultiplier =>
      active(BoostKind.superProduction) ? BoostBalance.speedMultiplier : 1.0;
  bool get rushActive => active(BoostKind.rushHour);
  double get constructionMultiplier => active(BoostKind.construction)
      ? BoostBalance.constructionMultiplier
      : 1.0;
  BigInt get rainReward {
    if (_time < BoostBalance.minimumIncomeSample) return BigInt.zero;
    final window = math.min(_time, BoostBalance.incomeWindow);
    final scale =
        DecimalRatio.fromNum(BoostBalance.incomeWindow) /
        DecimalRatio.fromNum(window);
    return scale.apply(_sampleGold + _bucketGold, AmountRounding.floor);
  }

  /// Estado para guardar. Solo tiempos relativos y oro en décimas como texto.
  Map<String, Object> toJson() {
    double seconds(double value) => double.parse(value.toStringAsFixed(3));
    final shownOffer = offer;
    return {
      'time': seconds(math.min(_time, BoostBalance.incomeWindow)),
      'active': {
        for (final kind in BoostKind.values)
          if (active(kind)) kind.name: seconds(remaining(kind)),
      },
      'cooldowns': {
        for (final entry in _eligibleAt.entries)
          if (entry.value > _time) entry.key.name: seconds(entry.value - _time),
      },
      'nextOfferIn': seconds(math.max(0.0, _nextOffer - _time)),
      'offer': ?shownOffer?.name,
      if (shownOffer != null)
        'offerRemaining': seconds(math.max(0.0, _offerEnd - _time)),
      'petNextOfferIn': seconds(math.max(0.0, _petNextOffer - _time)),
      'petOffer': ?petOffer?.name,
      if (petOffer != null)
        'petOfferRemaining': seconds(math.max(0.0, _petOfferEnd - _time)),
      'samples': [
        for (final sample in _samples)
          {'ago': seconds(_time - sample.time), 'gold': sample.gold.toString()},
      ],
    };
  }

  void advance(
    double seconds, {
    required BigInt normalGold,
    required bool unlocked,
    required bool rushEligible,
    bool petsEligible = false,
  }) {
    if (seconds <= 0) return;
    _time += seconds;
    _bucketGold += normalGold;
    _bucketTime += seconds;
    if (_bucketTime >= 1) {
      _samples.add((time: _time, gold: _bucketGold));
      _sampleGold += _bucketGold;
      _bucketGold = BigInt.zero;
      _bucketTime = 0;
    }
    while (_samples.isNotEmpty &&
        _samples.first.time <= _time - BoostBalance.incomeWindow) {
      _sampleGold -= _samples.removeFirst().gold;
    }
    if (offer != null &&
        (_time >= _offerEnd ||
            (offer == BoostKind.rushHour && !rushEligible))) {
      dismiss();
    }
    _advancePetOffer(petsEligible);
    if (!unlocked || offer != null || _time < _nextOffer) return;
    _nextOffer = _time + BoostBalance.offerInterval;
    final candidates = [
      for (final kind in BoostKind.values)
        if (kind.scope == BoostScope.factory &&
            !active(kind) &&
            _time >= (_eligibleAt[kind] ?? 0) &&
            (kind != BoostKind.rushHour ||
                (rushEligible &&
                    _random.nextDouble() < BoostBalance.rushOfferChance)) &&
            (kind != BoostKind.goldRain || rainReward > BigInt.zero))
          kind,
    ];
    if (candidates.isEmpty) return;
    offer = candidates[_random.nextInt(candidates.length)];
    _offerEnd = _time + BoostBalance.offerDuration;
  }

  /// Ofrece el boost de Mascotas solo mientras alguna construcción
  /// local esté en marcha ([eligible]); si deja de haberla, la oferta se retira.
  void _advancePetOffer(bool eligible) {
    if (petOffer != null) {
      if (!eligible) {
        // Ya no hay construcción en marcha: se retira sin castigo.
        petOffer = null;
      } else if (_time >= _petOfferEnd) {
        dismissPetOffer();
      }
    }
    if (!eligible || petOffer != null || _time < _petNextOffer) return;
    _petNextOffer = _time + BoostBalance.offerInterval;
    const kind = BoostKind.construction;
    if (active(kind) || _time < (_eligibleAt[kind] ?? 0)) return;
    petOffer = kind;
    _petOfferEnd = _time + BoostBalance.offerDuration;
  }

  void dismissPetOffer() {
    final kind = petOffer;
    if (kind == null) return;
    _eligibleAt[kind] = _time + BoostBalance.dismissedCooldown;
    petOffer = null;
    _petNextOffer = _time + BoostBalance.offerInterval;
  }

  void dismiss() {
    final kind = offer;
    if (kind == null) return;
    _eligibleAt[kind] = _time + BoostBalance.dismissedCooldown;
    offer = null;
    _nextOffer = _time + BoostBalance.offerInterval;
  }

  /// Returns instant gold in tenths, or zero for a timed boost.
  BigInt claim(BoostKind kind) {
    if (!isOffered(kind) || active(kind)) return BigInt.zero;
    if (petOffer == kind) {
      petOffer = null;
      _petNextOffer = _time + BoostBalance.offerInterval;
    } else {
      offer = null;
      _nextOffer = _time + BoostBalance.offerInterval;
    }
    if (kind == BoostKind.goldRain) {
      _eligibleAt[kind] = _time + BoostBalance.rainCooldown;
      return rainReward;
    }
    _ends[kind] = _time + BoostBalance.duration;
    _eligibleAt[kind] = _ends[kind]! + BoostBalance.expiredCooldown;
    return BigInt.zero;
  }
}
