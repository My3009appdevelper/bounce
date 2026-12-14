import 'dart:collection';
import 'dart:math' as math;
import 'boost_balance.dart';
import '../../../core/formatting/economy_amount.dart';

/// Uses game time, not wall time. No timers or advertising SDK.
class BoostManager {
  BoostManager({math.Random? random}) : _random = random ?? math.Random();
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
  double remaining(BoostKind kind) => math.max(0.0, (_ends[kind] ?? 0) - _time);
  bool active(BoostKind kind) => remaining(kind) > 0;
  int get goldMultiplier =>
      active(BoostKind.goldRush) ? BoostBalance.goldMultiplier : 1;
  double get speedMultiplier =>
      active(BoostKind.superProduction) ? BoostBalance.speedMultiplier : 1.0;
  bool get rushActive => active(BoostKind.rushHour);
  BigInt get rainReward {
    if (_time < BoostBalance.minimumIncomeSample) return BigInt.zero;
    final window = math.min(_time, BoostBalance.incomeWindow);
    final scale =
        DecimalRatio.fromNum(BoostBalance.incomeWindow) /
        DecimalRatio.fromNum(window);
    return scale.apply(_sampleGold + _bucketGold, AmountRounding.floor);
  }

  void advance(
    double seconds, {
    required BigInt normalGold,
    required bool unlocked,
    required bool rushEligible,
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
    if (!unlocked || offer != null || _time < _nextOffer) return;
    _nextOffer = _time + BoostBalance.offerInterval;
    final candidates = [
      for (final kind in BoostKind.values)
        if (!active(kind) &&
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

  void dismiss() {
    final kind = offer;
    if (kind == null) return;
    _eligibleAt[kind] = _time + BoostBalance.dismissedCooldown;
    offer = null;
    _nextOffer = _time + BoostBalance.offerInterval;
  }

  /// Returns instant gold in tenths, or zero for a timed boost.
  BigInt claim(BoostKind kind) {
    if (offer != kind || active(kind)) return BigInt.zero;
    offer = null;
    _nextOffer = _time + BoostBalance.offerInterval;
    if (kind == BoostKind.goldRain) {
      _eligibleAt[kind] = _time + BoostBalance.rainCooldown;
      return rainReward;
    }
    _ends[kind] = _time + BoostBalance.duration;
    _eligibleAt[kind] = _ends[kind]! + BoostBalance.expiredCooldown;
    return BigInt.zero;
  }
}
