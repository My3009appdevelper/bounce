import 'community_repository.dart';
import 'models/community_room.dart';

class CommunityController {
  CommunityController({CommunityRepository? repository})
    : repository = repository ?? CommunityRepository();

  final CommunityRepository repository;

  Future<List<CommunityRoom>> load({int offset = 0}) =>
      repository.catalog(offset: offset);
}
