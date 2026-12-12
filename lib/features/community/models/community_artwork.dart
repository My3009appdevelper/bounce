class CommunityArtwork {
  CommunityArtwork.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String, name = json['name'] as String,
      imagePath = json['image_path'] as String,
      width = (json['width'] as num).toInt(), height = (json['height'] as num).toInt();
  final String id, name, imagePath;
  final int width, height;
}
