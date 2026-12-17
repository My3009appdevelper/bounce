import 'dart:math' as math;

import '../../pets/catalog/pet_catalog.dart';

/// Las oleadas de Rebote. Hasta la [ReboteWave.designed] están armadas a mano y
/// son iguales en cada partida; después salen al azar. Cada cinco hay una con
/// tema o jefe, y se avisa antes.

enum ReboteSpecies {
  hamster,
  rabbit,
  ferret,
  cat;

  static ReboteSpecies of(PetDefinition pet) =>
      values.firstWhere((species) => pet.id.startsWith(species.name));
}

enum ReboteTheme { stampede, hop, wall, iceproof, boss }

const _h = ReboteSpecies.hamster;
const _r = ReboteSpecies.rabbit;
const _f = ReboteSpecies.ferret;
const _c = ReboteSpecies.cat;

/// Los grupos de cada oleada, en el orden en que salen. Las que tienen tema
/// quedan vacías: las arma [ReboteWave.at].
const _designed = <List<(ReboteSpecies, int)>>[
  [(_h, 5)], // 1
  [(_h, 6)],
  [(_h, 5), (_r, 2)],
  [(_h, 4), (_r, 4)],
  [], // 5: estampida
  [(_h, 5), (_f, 2), (_r, 2)],
  [(_r, 4), (_h, 4), (_c, 2)],
  [(_h, 5), (_f, 4), (_r, 2)],
  [(_r, 5), (_c, 2), (_h, 5)],
  [(_h, 5), (_f, 4), (_c, 4)], // 10: jefe
  [(_r, 6), (_h, 7)],
  [(_c, 3), (_h, 6), (_f, 5)],
  [(_h, 5), (_r, 5), (_h, 5)],
  [(_f, 6), (_c, 4), (_r, 6)],
  [], // 15: brincos
  [(_h, 8), (_c, 4), (_f, 5)],
  [(_r, 7), (_f, 6), (_c, 5)],
  [(_h, 10), (_c, 4), (_r, 5)],
  [(_c, 6), (_f, 7), (_h, 7)],
  [(_r, 7), (_h, 7), (_c, 7)], // 20: jefe
  [(_f, 8), (_r, 8), (_h, 5)],
  [(_c, 6), (_h, 10), (_r, 6)],
  [(_r, 8), (_f, 8), (_c, 6)],
  [(_h, 8), (_c, 8), (_f, 6)],
  [], // 25: muro
  [(_h, 12), (_r, 10)],
  [(_f, 9), (_c, 7), (_h, 6)],
  [(_r, 8), (_c, 8), (_f, 6)],
  [(_h, 6), (_c, 10), (_r, 6)],
  [(_c, 6), (_r, 8), (_f, 8)], // 30: jefe
  [(_h, 10), (_f, 12)],
  [(_r, 10), (_c, 12)],
  [(_h, 6), (_r, 6), (_f, 5), (_c, 5)],
  [(_c, 8), (_h, 8), (_c, 6)],
  [], // 35: a prueba de hielo
  [(_r, 12), (_c, 10)],
  [(_h, 8), (_f, 8), (_c, 6)],
  [(_c, 10), (_r, 6), (_c, 6)],
  [(_f, 8), (_c, 10), (_h, 4)],
  [(_c, 8), (_r, 7), (_f, 7)], // 40: jefe
];

class ReboteWave {
  const ReboteWave(this.groups, {this.boss, this.gap = .75});

  final List<(ReboteSpecies, int)> groups;

  /// El jefe sale al final.
  final ReboteSpecies? boss;

  /// Segundos entre una mascota y la siguiente.
  final double gap;

  static const designed = 40;
  static const bossEvery = 10, themeEvery = 5;

  /// Cuántas mascotas trae, sin contar al jefe.
  static int countOf(int wave) => math.min(22, 5 + (wave * .8).floor());

  static ReboteTheme? themeOf(int wave) {
    if (wave % bossEvery == 0) return ReboteTheme.boss;
    if (wave % themeEvery != 0) return null;
    return const [
      ReboteTheme.stampede,
      ReboteTheme.hop,
      ReboteTheme.wall,
      ReboteTheme.iceproof,
    ][(wave ~/ bossEvery) % 4];
  }

  static ReboteSpecies? bossOf(int wave) => wave % bossEvery == 0
      ? const [_c, _r, _f, _h][(wave ~/ bossEvery - 1) % 4]
      : null;

  static ReboteWave at(int wave, math.Random random) {
    final count = countOf(wave);
    switch (themeOf(wave)) {
      case ReboteTheme.stampede:
        return ReboteWave([(_h, count)], gap: .35);
      case ReboteTheme.hop:
        return ReboteWave([(_r, count)]);
      case ReboteTheme.wall:
        return ReboteWave([(_c, count)]);
      case ReboteTheme.iceproof:
        return ReboteWave([(_f, count)]);
      case ReboteTheme.boss || null:
        return ReboteWave(
          wave <= designed
              ? _designed[wave - 1]
              : [
                  for (var i = 0; i < count; i++)
                    (ReboteSpecies.values[random.nextInt(4)], 1),
                ],
          boss: bossOf(wave),
        );
    }
  }
}
