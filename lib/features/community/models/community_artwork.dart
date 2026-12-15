import '../community_artwork_catalog.dart';

/// Obra comunitaria con sus datos de presentación tomados del catálogo local.
///
/// Supabase aporta el id y `required_pixels`. Nombre, descripción, imagen y
/// tamaño salen del cliente cuando el id existe en el catálogo local.
class CommunityArtwork {
  CommunityArtwork.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final local = CommunityArtworkCatalog.byId(id);
    this.id = id;
    name = local?.name ?? json['name']?.toString() ?? '';
    description = local?.description ?? json['description']?.toString();
    imagePath =
        local?.imagePath ?? json['image_path']?.toString().trim() ?? '';
    width = local?.size ?? _positiveInt(json['width']) ?? 1;
    height = local?.size ?? _positiveInt(json['height']) ?? 1;
    requiredPixels =
        _positiveInt(json['required_pixels']) ??
        local?.requiredPixels ??
        width * height;
  }

  late final String id, name, imagePath;
  late final int width, height, requiredPixels;
  late final String? description;

  static int? _positiveInt(dynamic value) {
    final number = value is num ? value.toInt() : int.tryParse('$value');
    return number != null && number > 0 ? number : null;
  }
}
