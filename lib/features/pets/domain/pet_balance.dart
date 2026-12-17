class PetBalance {
  const PetBalance._();

  static const hamsterPixels = 128 * 128;

  // Producción de las mascotas en px/s. Es balance del juego y vive en la app,
  // como el resto del catálogo. Supabase usa la misma fórmula
  // (`private.community_pet_rate`) para contar el trabajo en Comunidad con la
  // app cerrada; un test comprueba que ambos lados coincidan.
  static const baseRate = 0.5;
  static const maxLevelBonus = 10.0;
  static const levelsForHalfBonus = 39;

  static double rateForLevel(int level) => level < 1
      ? 0
      : baseRate +
            maxLevelBonus * (level - 1) / (level - 1 + levelsForHalfBonus);

  static int requiredPixels(int targetLevel, int basePixels) =>
      basePixels * targetLevel;

  static int cumulativePixels(int level, int basePixels) =>
      basePixels * (level * (level + 1) ~/ 2);

  // Integer binary search: no floating-point rounding at level boundaries.
  static int levelAt(int pixels, int basePixels) {
    if (pixels <= 0 || basePixels <= 0) return 0;
    var low = 0;
    var high = 1;
    while (cumulativePixels(high, basePixels) <= pixels) {
      high *= 2;
    }
    while (high - low > 1) {
      final mid = low + (high - low) ~/ 2;
      if (cumulativePixels(mid, basePixels) <= pixels) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return low;
  }

  static double fractionAt(int pixels, int basePixels, int level) {
    final remaining = pixels - cumulativePixels(level, basePixels);
    return (remaining / requiredPixels(level + 1, basePixels))
        .clamp(0.0, 1.0)
        .toDouble();
  }
}
