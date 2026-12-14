class CommunityPetSettings {
  CommunityPetSettings.fromJson(Map<String, dynamic> json)
    : baseRate = (json['base_pixels_per_second'] as num).toDouble(),
      maxLevelBonus = (json['max_level_bonus'] as num).toDouble(),
      levelsForHalfBonus = (json['levels_for_half_bonus'] as num).toInt(),
      maxHours = (json['max_hours'] as num).toInt();

  final double baseRate, maxLevelBonus;
  final int levelsForHalfBonus, maxHours;

  // Preview of the rate calculated by Supabase for an eligible pet.
  double rateForLevel(int level) => level < 1
      ? 0
      : baseRate +
            maxLevelBonus * (level - 1) / (level - 1 + levelsForHalfBonus);

  Map<String, dynamic> toJson() => {
    'base_pixels_per_second': baseRate,
    'max_level_bonus': maxLevelBonus,
    'levels_for_half_bonus': levelsForHalfBonus,
    'max_hours': maxHours,
  };
}

class CommunityPetAssignment {
  CommunityPetAssignment.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      roomId = json['room_id'] as String,
      petId = json['pet_id'] as String,
      level = (json['level'] as num).toInt(),
      rate = (json['pixels_per_second'] as num).toDouble(),
      returnAt = DateTime.parse(json['return_at'] as String);

  final String id, roomId, petId;
  final int level;
  final double rate;
  final DateTime returnAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'room_id': roomId,
    'pet_id': petId,
    'level': level,
    'pixels_per_second': rate,
    'return_at': returnAt.toUtc().toIso8601String(),
  };
}
