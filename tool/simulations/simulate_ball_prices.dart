import 'dart:io';
import 'dart:math';

import 'package:bounce_ball/features/settings/domain/game_balance.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/arena_simulation.dart';

typedef Price = ({int first, double growth});
typedef Policy = ({String name, int interval, bool whiteFirst});

const _prices = <Price>[
  (first: 10, growth: 1.3),
  (first: 10, growth: 1.4),
  (first: 10, growth: 1.6),
];
const _policies = <Policy>[
  (name: 'color-only', interval: 1, whiteFirst: false),
  (name: 'white-first', interval: 1, whiteFirst: true),
  (name: 'occasional', interval: 5, whiteFirst: true),
];

({double firstBall, double cherry, double lemon, double apple, int purchases})
_play(Price price, Policy policy, int seed) {
  final progress = Progress(
    balance: GameBalance.fromJson({
      'colorPrice': price.first,
      'colorPriceGrowth': price.growth,
    }),
  );
  final arena = ArenaSimulation(
    progress,
    launchAngle: Random(seed).nextDouble() * 2 * pi,
  );
  const dt = ArenaSimulation.maxStep;
  final ticksPerSecond = (1 / dt).round();
  double? firstBall;
  double? cherry;
  double? lemon;
  var purchases = 0;

  for (var tick = 1; tick <= 7200 * ticksPerSecond; tick++) {
    final time = tick * dt;
    final result = arena.step(dt);
    if (result.completed) {
      if (progress.completedArt == 3) {
        return (
          firstBall: firstBall!,
          cherry: cherry!,
          lemon: lemon! - cherry,
          apple: time - lemon,
          purchases: purchases,
        );
      }
      if (progress.completedArt == 1) {
        cherry = time;
      } else {
        lemon = time;
      }
    }
    // One purchase per visit. Both ball types increase value and speed.
    if (tick % (policy.interval * ticksPerSecond) != 0) continue;
    if (policy.whiteFirst && arena.buy(Upgrade.whiteBall)) continue;
    if (arena.buy(Upgrade.ball)) {
      firstBall ??= time;
      purchases++;
    }
  }
  throw StateError('Did not finish for $price, $policy, seed $seed');
}

String _percentiles(Iterable<num> samples) {
  final sorted = samples.toList()..sort();
  num percentile(double fraction) =>
      sorted[(sorted.length * fraction).ceil() - 1];
  return '${percentile(.5).toStringAsFixed(1)}/${percentile(.9).toStringAsFixed(1)}';
}

void main(List<String> args) {
  final seeds = args.isEmpty ? 100 : int.parse(args.single);
  if (seeds <= 0) throw ArgumentError.value(seeds, 'seeds', 'Must be positive');
  stdout.writeln(
    'price,growth,policy,first_ball_p50/p90_s,cherry_p50/p90_s,'
    'lemon_p50/p90_s,apple_p50/p90_s,two_artworks_p50/p90_s,'
    'three_artworks_p50/p90_s,purchases_p50/p90',
  );
  for (final price in _prices) {
    for (final policy in _policies) {
      final runs = [
        for (var seed = 0; seed < seeds; seed++) _play(price, policy, seed),
      ];
      stdout.writeln(
        [
          price.first,
          price.growth,
          policy.name,
          _percentiles(runs.map((run) => run.firstBall)),
          _percentiles(runs.map((run) => run.cherry)),
          _percentiles(runs.map((run) => run.lemon)),
          _percentiles(runs.map((run) => run.apple)),
          _percentiles(runs.map((run) => run.cherry + run.lemon)),
          _percentiles(runs.map((run) => run.cherry + run.lemon + run.apple)),
          _percentiles(runs.map((run) => run.purchases)),
        ].join(','),
      );
    }
  }
}
