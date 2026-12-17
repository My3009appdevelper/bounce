import 'dart:math' as math;

class SpecialBallBalance {
  const SpecialBallBalance._();

  // Hitos de evolución.
  static const List<int> milestones = [
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    15,
    20,
    25,
    30,
    35,
    40,
    45,
    50,
    60,
    70,
    80,
    90,
    100,
    125,
    150,
    175,
    200,
    250,
    300,
    400,
    500,
    750,
    1000,
    1500,
    2000,
    2500,
    5000,
    7500,
    10000,
    25000,
    50000,
    100000,
  ];

  // Configuración de tamaño.
  static const double baseSize = 1.0;
  static const double sizeIncrease = 0.2;

  // Configuración de velocidad.
  static const double baseSpeed = 40.0;
  static const double speedIncrease = 5.0;
  static const double maxSpeed = 250.0;

  // Configuración de construcción.
  static const int baseValue = 1;

  // Determina el nivel correspondiente a una cantidad.
  static int levelFor(int quantity) {
    for (var i = milestones.length - 1; i >= 0; i--) {
      if (quantity >= milestones[i]) {
        return i + 1;
      }
    }

    return 0;
  }

  // Bolas equivalentes necesarias para un nivel.
  static int requiredBalls(int level) {
    if (level < 1 || level > milestones.length) {
      throw RangeError.range(level, 1, milestones.length);
    }

    return milestones[level - 1];
  }

  // Tamaño relativo.
  static double sizeAt(int level) {
    return baseSize + (level - 1) * sizeIncrease;
  }

  // Lo que mide la bola en Pets, en píxeles lógicos.
  static double diameterAt(int level) => 16.5 / .85 * sizeAt(level);

  // Velocidad en píxeles lógicos por segundo.
  static double speedAt(int level) {
    return math.min(maxSpeed, baseSpeed + (level - 1) * speedIncrease);
  }

  // Valor de construcción por impacto.
  static int valueAt(int level) {
    return requiredBalls(level) * baseValue;
  }

  // Descomponer una colección en sus niveles.
  static List<int> merge(int quantity) {
    final levels = <int>[];

    var remaining = quantity;

    while (remaining > 0) {
      final level = levelFor(remaining);

      levels.add(level);

      remaining -= requiredBalls(level);
    }

    return levels;
  }
}
