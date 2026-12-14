class CommunityArtwork {
  CommunityArtwork.fromJson(Map<String, dynamic> json)
    : id = json['id']?.toString() ?? '',
      name = json['name']?.toString() ?? '',
      imagePath = json['image_path']?.toString().trim() ?? '',
      width = _positiveInt(json['width']) ?? 1,
      height = _positiveInt(json['height']) ?? 1,
      requiredPixels =
          _positiveInt(json['required_pixels']) ??
          (_positiveInt(json['width']) ?? 1) *
              (_positiveInt(json['height']) ?? 1),
      description = json['description']?.toString();

  final String id, name, imagePath;
  final int width, height, requiredPixels;
  final String? description;

  static int? _positiveInt(dynamic value) {
    final number = value is num ? value.toInt() : int.tryParse('$value');
    return number != null && number > 0 ? number : null;
  }
}
