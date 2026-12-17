import 'dart:io';

import 'package:bounce_ball/features/pets/domain/pet_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// Valores de px/s que fija la migración de Supabase más reciente que los toca.
({double base, double bonus, int half}) _serverBalance() {
  final migrations =
      Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in migrations.reversed) {
    final sql = file.readAsStringSync();
    final base = RegExp(
      r'pet_base_pixels_per_second\s*=\s*([0-9.]+)',
    ).firstMatch(sql);
    final bonus = RegExp(
      r'pet_max_level_bonus\s*=\s*([0-9.]+)',
    ).firstMatch(sql);
    final half = RegExp(
      r'pet_levels_for_half_bonus\s*=\s*([0-9]+)',
    ).firstMatch(sql);
    if (base != null && bonus != null && half != null) {
      return (
        base: double.parse(base.group(1)!),
        bonus: double.parse(bonus.group(1)!),
        half: int.parse(half.group(1)!),
      );
    }
  }
  fail('ninguna migración fija los px/s de las mascotas');
}

void main() {
  test('el balance de la app coincide con el que fija Supabase', () {
    final server = _serverBalance();

    expect(PetBalance.baseRate, server.base);
    expect(PetBalance.maxLevelBonus, server.bonus);
    expect(PetBalance.levelsForHalfBonus, server.half);
  });

  test('los px/s siguen la fórmula de private.community_pet_rate', () {
    expect(PetBalance.rateForLevel(0), 0);
    expect(PetBalance.rateForLevel(1), 0.5);
    // 0.50 + 10 × 1 / (1 + 39)
    expect(PetBalance.rateForLevel(2), closeTo(0.75, 1e-9));
    // La mitad del bonus máximo llega con 39 niveles de ventaja.
    expect(PetBalance.rateForLevel(40), closeTo(0.5 + 10 / 2, 1e-9));
    // Crece siempre y nunca pasa de base + bonus.
    var previous = 0.0;
    for (var level = 1; level <= 500; level++) {
      final rate = PetBalance.rateForLevel(level);
      expect(rate, greaterThan(previous));
      expect(rate, lessThan(10.5));
      previous = rate;
    }
  });
}
