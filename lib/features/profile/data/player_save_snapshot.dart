import 'dart:convert';

import '../../../core/formatting/economy_amount.dart';
import '../../../core/storage/save_store.dart';
import '../../factory/catalog/floor_catalog.dart';
import '../../factory/domain/progress.dart';
import '../../scenarios/home_layout_repository.dart';
import '../../scenarios/scenario_definition.dart';

/// Compact, versioned representation of durable player progress for cloud
/// storage. Local SaveStore remains the offline source of truth.
class PlayerSaveSnapshot {
  PlayerSaveSnapshot._(this._data);

  static const format = 'bounce_factory_player_save';
  static const schemaVersion = 1;

  final Map<String, dynamic> _data;

  /// Distinguishes a new default save from actual player progress. Home is
  /// held identical in the comparison and is checked separately.
  bool get hasMeaningfulProgress {
    final initial = PlayerSaveSnapshot.capture(
      progress: Progress(),
      homeState: homeState,
    );
    final currentProgress = Map<String, dynamic>.from(
      _data['progress'] as Map<String, dynamic>,
    );
    final initialProgress = Map<String, dynamic>.from(
      initial._data['progress'] as Map<String, dynamic>,
    );
    for (final value in [currentProgress, initialProgress]) {
      value.remove('community_unlocks');
      value.remove('home_land_expansion_version');
      final purchaseCount = value['home_land_expansion_purchase_count'];
      final legacyLevel = value['home_land_expansion_level'];
      if ((purchaseCount is int ? purchaseCount : legacyLevel) == 0) {
        value.remove('home_land_expansion_level');
        value.remove('home_land_expansion_purchase_count');
      }
    }
    return jsonEncode(currentProgress) != jsonEncode(initialProgress);
  }

  factory PlayerSaveSnapshot.capture({
    required Progress progress,
    required Map<String, dynamic> homeState,
  }) {
    final local = _decodeMap(jsonEncode(progress.toJson()), 'local progress');
    final rawStands = local['fruitStands'];
    if (rawStands is! List || rawStands.isEmpty) {
      throw const FormatException('The player save has no fruit stands');
    }

    final stands = <Map<String, dynamic>>[];
    for (final rawStand in rawStands) {
      if (rawStand is! Map) {
        throw const FormatException('Invalid fruit stand in player save');
      }
      final stand = Map<String, dynamic>.from(rawStand);
      final balls = stand['coloredBalls'];
      if (balls is! List || balls.isEmpty) {
        throw const FormatException('Invalid ball count in fruit stand');
      }
      stands.add({
        'artwork_id': _requiredString(stand['art'], 'fruit stand artwork'),
        'stock': _requiredNonNegativeInt(stand['stock'], 'fruit stock'),
        'total_sold': _requiredNonNegativeInt(
          stand['totalSold'],
          'fruit sales',
        ),
        // Each stand starts with one ball; the rest are player purchases.
        'ball_purchases': balls.length - 1,
        'speed_level': _requiredNonNegativeInt(
          stand['speedLevel'],
          'speed level',
        ),
        'value_level': _requiredNonNegativeInt(
          stand['valueLevel'],
          'value level',
        ),
        if (stand['productionPixels'] != null)
          'production_pixels': _requiredPositiveInt(
            stand['productionPixels'],
            'fruit production progress',
          ),
        if (stand['openingReference'] != null)
          'opening_reference_tenths': _requiredString(
            stand['openingReference'],
            'fruit opening reference',
          ),
      });
    }

    final currentArtworkId = _requiredString(
      local['currentArtworkId'],
      'current artwork id',
      allowEmpty: true,
    );
    final normalizedHome = _normalizeHomeState(homeState);

    return PlayerSaveSnapshot._({
      'format': format,
      'schema_version': schemaVersion,
      'progress': {
        'coins_tenths': _requiredString(local['coins'], 'coins'),
        'lifetime_earned_tenths': _requiredString(
          local['earned'],
          'lifetime earnings',
        ),
        'fruit_stands': stands,
        'floor_upgrades': _requiredMap(
          local['floorUpgrades'],
          'floor upgrades',
        ),
        'background_cells': _requiredMap(
          local['backgroundCells'],
          'background progress',
        ),
        'canvas_progress_pixels': _requiredNonNegativeInt(
          local['canvasProgress'],
          'current artwork progress',
        ),
        'completed_artwork_ids': _stringList(
          local['completedArtworkIds'],
          'completed artwork ids',
        ),
        'current_artwork_id': currentArtworkId,
        'game_balance': _requiredMap(local['balance'], 'game balance'),
        'cargo_pricing_version': _requiredNonNegativeInt(
          local['cargoPricingVersion'],
          'cargo pricing version',
        ),
        'home_pet_construction_pixels': _requiredMap(
          local['homeConstruction'],
          'pet construction progress',
        ),
        'home_object_construction_pixels': _requiredMap(
          local['homeObjectConstruction'],
          'Home object construction progress',
        ),
        if (local['homeLandExpansionLevel'] case final int level)
          'home_land_expansion_level': _requiredNonNegativeInt(
            level,
            'Home land expansion level',
          ),
        if (local['homeLandExpansionPurchaseCount'] case final int count)
          'home_land_expansion_purchase_count': _requiredNonNegativeInt(
            count,
            'Home land expansion purchase count',
          ),
        if (local['homeLandProgressVersion'] case final int version)
          'home_land_expansion_version': _requiredNonNegativeInt(
            version,
            'Home land expansion version',
          ),
        'community_unlocks': _stringList(
          local['communityUnlockedArtworkIds'] ?? const <String>[],
          'community unlocks',
        ),
        'legacy_progress': {
          'completed_art': _requiredNonNegativeInt(
            local['legacyCompletedArt'],
            'legacy completed artwork count',
          ),
          'classic_completed_art': _requiredNonNegativeInt(
            local['classicCompletedArt'],
            'classic completed artwork count',
          ),
        },
        'settings': {
          if (local['language'] != null)
            'language': _requiredString(local['language'], 'language'),
          'appearance': _requiredString(local['appearance'], 'appearance'),
        },
      },
      'home': normalizedHome,
    });
  }

  factory PlayerSaveSnapshot.fromJson(Map<String, dynamic> json) {
    if (json['format'] != format || json['schema_version'] != schemaVersion) {
      throw const FormatException('Unsupported player save format');
    }
    final progress = _decodeMap(
      jsonEncode(json['progress']),
      'player progress',
    );
    final home = _normalizeHomeState(
      _requiredMap(json['home'], 'Home layouts'),
    );
    _validateProgress(progress);
    return PlayerSaveSnapshot._({
      'format': format,
      'schema_version': schemaVersion,
      'progress': progress,
      'home': home,
    });
  }

  Map<String, dynamic> toJson() => _decodeMap(jsonEncode(_data), 'snapshot');

  Map<String, dynamic> get homeState =>
      _decodeMap(jsonEncode(_data['home']), 'Home layouts');

  Progress restoreProgress({FloorCatalog? catalog}) {
    final data = _requiredMap(_data['progress'], 'player progress');
    _validateProgress(data);
    final stands = data['fruit_stands'] as List;
    final campaign = catalog ?? defaultFloorCatalog;
    final localStands = <Map<String, dynamic>>[];
    for (final rawStand in stands) {
      final stand = Map<String, dynamic>.from(rawStand as Map);
      final artworkId = stand['artwork_id'] as String;
      final artwork = campaign.byId[artworkId];
      if (artwork == null) {
        throw FormatException('Unknown artwork in player save: $artworkId');
      }
      final purchases = stand['ball_purchases'] as int;
      localStands.add({
        'art': artworkId,
        'stock': stand['stock'],
        'totalSold': stand['total_sold'],
        'speedLevel': stand['speed_level'],
        'valueLevel': stand['value_level'],
        if (stand['production_pixels'] != null)
          'productionPixels': stand['production_pixels'],
        if (stand['opening_reference_tenths'] != null)
          'openingReference': stand['opening_reference_tenths'],
        'coloredBalls': [
          for (var index = 0; index <= purchases; index++)
            {'pigment': artwork.mainPigment.name},
        ],
      });
    }

    final currentArtworkId = data['current_artwork_id'] as String;
    final activeStand = localStands.firstWhere(
      (stand) => stand['art'] == currentArtworkId,
      orElse: () => localStands.last,
    );
    final compatibility = data['legacy_progress'] as Map<String, dynamic>;
    final settings = data['settings'] as Map<String, dynamic>;
    final restored = <String, dynamic>{
      'coins': data['coins_tenths'],
      'earned': data['lifetime_earned_tenths'],
      'levels': {
        'speed': activeStand['speedLevel'],
        'value': activeStand['valueLevel'],
      },
      'pigments': <String, int>{},
      'floorUpgrades': data['floor_upgrades'],
      'backgroundCells': data['background_cells'],
      'fruitStands': localStands,
      'balance': data['game_balance'],
      'cargoPricingVersion': data['cargo_pricing_version'],
      'coloredBalls': activeStand['coloredBalls'],
      'canvasProgress': data['canvas_progress_pixels'],
      'completedArtworkIds': data['completed_artwork_ids'],
      'currentArtworkId': currentArtworkId,
      'legacyCompletedArt': compatibility['completed_art'],
      'classicCompletedArt': compatibility['classic_completed_art'],
      'homeConstruction': data['home_pet_construction_pixels'],
      'homeObjectConstruction': data['home_object_construction_pixels'],
      if (data['home_land_expansion_level'] != null)
        'homeLandExpansionLevel': _requiredNonNegativeInt(
          data['home_land_expansion_level'],
          'Home land expansion level',
        ),
      if (data['home_land_expansion_purchase_count'] != null)
        'homeLandExpansionPurchaseCount': _requiredNonNegativeInt(
          data['home_land_expansion_purchase_count'],
          'Home land expansion purchase count',
        ),
      if (data['home_land_expansion_version'] != null)
        'homeLandProgressVersion': _requiredNonNegativeInt(
          data['home_land_expansion_version'],
          'Home land expansion version',
        ),
      'communityUnlockedArtworkIds': data['community_unlocks'],
      'appearance': settings['appearance'],
      if (settings['language'] != null) 'language': settings['language'],
    };
    return Progress.fromJson(
      restored,
      version: SaveStore.currentVersion,
      catalog: campaign,
    );
  }

  static Map<String, dynamic> _normalizeHomeState(Map<String, dynamic> raw) {
    final selectedId = _requiredString(raw['selected_id'], 'selected Home id');
    final validIds = {
      for (var index = 0; index < HomeLayoutRepository.layoutCount; index++)
        HomeLayoutRepository.layoutId(index),
    };
    final layouts = raw['layouts'];
    if (!validIds.contains(selectedId) ||
        layouts is! List ||
        layouts.length != HomeLayoutRepository.layoutCount) {
      throw const FormatException('Invalid Home layouts');
    }

    final normalizedLayouts = <Map<String, dynamic>>[];
    for (var index = 0; index < layouts.length; index++) {
      final expectedId = HomeLayoutRepository.layoutId(index);
      final value = layouts[index];
      if (value is! Map) throw const FormatException('Invalid Home layout');
      final scene = ScenarioDefinition.fromJson(
        Map<String, dynamic>.from(value),
      );
      if (scene.id != expectedId) {
        throw const FormatException('Home layout order or id is invalid');
      }
      normalizedLayouts.add(scene.toJson());
    }
    return {'selected_id': selectedId, 'layouts': normalizedLayouts};
  }

  static void _validateProgress(Map<String, dynamic> progress) {
    _requiredString(progress['coins_tenths'], 'coins');
    _requiredString(progress['lifetime_earned_tenths'], 'lifetime earnings');
    final coins = parseGameAmount(progress['coins_tenths']);
    final earned = parseGameAmount(progress['lifetime_earned_tenths']);
    if (coins == null ||
        earned == null ||
        coins < BigInt.zero ||
        earned < coins) {
      throw const FormatException('Invalid player economy');
    }
    _requiredNonNegativeInt(
      progress['canvas_progress_pixels'],
      'current artwork progress',
    );
    final currentArtworkId = _requiredString(
      progress['current_artwork_id'],
      'current artwork id',
      allowEmpty: true,
    );
    final completedArtworkIds = _stringList(
      progress['completed_artwork_ids'],
      'completed artwork ids',
    );
    _stringList(progress['community_unlocks'], 'community unlocks');
    _requiredMap(progress['floor_upgrades'], 'floor upgrades');
    _requiredMap(progress['background_cells'], 'background progress');
    _requiredMap(progress['game_balance'], 'game balance');
    _requiredMap(
      progress['home_pet_construction_pixels'],
      'pet construction progress',
    );
    _requiredMap(
      progress['home_object_construction_pixels'],
      'Home object construction progress',
    );
    if (progress['home_land_expansion_level'] != null) {
      _requiredNonNegativeInt(
        progress['home_land_expansion_level'],
        'Home land expansion level',
      );
    }
    if (progress['home_land_expansion_purchase_count'] != null) {
      _requiredNonNegativeInt(
        progress['home_land_expansion_purchase_count'],
        'Home land expansion purchase count',
      );
    }
    if (progress['home_land_expansion_version'] != null) {
      _requiredNonNegativeInt(
        progress['home_land_expansion_version'],
        'Home land expansion version',
      );
    }
    _requiredNonNegativeInt(
      progress['cargo_pricing_version'],
      'cargo pricing version',
    );
    final legacy = _requiredMap(progress['legacy_progress'], 'legacy progress');
    if (_requiredNonNegativeInt(legacy['completed_art'], 'legacy progress') >
            3 ||
        _requiredNonNegativeInt(
              legacy['classic_completed_art'],
              'classic artwork progress',
            ) >
            3) {
      throw const FormatException('Invalid legacy artwork progress');
    }
    final settings = _requiredMap(progress['settings'], 'player settings');
    final appearance = _requiredString(settings['appearance'], 'appearance');
    if (!const {'dark', 'light', 'system'}.contains(appearance)) {
      throw const FormatException('Invalid appearance setting');
    }
    if (settings['language'] != null) {
      final language = _requiredString(settings['language'], 'language');
      if (language != 'en' && language != 'es') {
        throw const FormatException('Invalid language setting');
      }
    }
    final stands = progress['fruit_stands'];
    if (stands is! List || stands.isEmpty) {
      throw const FormatException('Player save has no fruit stands');
    }
    final seenArtworkIds = <String>{};
    for (final rawStand in stands) {
      if (rawStand is! Map) throw const FormatException('Invalid fruit stand');
      final stand = Map<String, dynamic>.from(rawStand);
      final artworkId = _requiredString(stand['artwork_id'], 'artwork id');
      if (!seenArtworkIds.add(artworkId)) {
        throw const FormatException('Duplicate fruit stand');
      }
      _requiredNonNegativeInt(stand['stock'], 'fruit stock');
      _requiredNonNegativeInt(stand['total_sold'], 'fruit sales');
      _requiredNonNegativeInt(stand['ball_purchases'], 'ball purchases');
      _requiredNonNegativeInt(stand['speed_level'], 'speed level');
      _requiredNonNegativeInt(stand['value_level'], 'value level');
      if (stand['production_pixels'] != null) {
        _requiredPositiveInt(stand['production_pixels'], 'production progress');
      }
      if (stand['opening_reference_tenths'] != null) {
        _requiredString(stand['opening_reference_tenths'], 'opening reference');
      }
    }
    if (currentArtworkId.isNotEmpty &&
        !seenArtworkIds.contains(currentArtworkId)) {
      throw const FormatException('Current artwork has no fruit stand');
    }
    if (completedArtworkIds.toSet().length != completedArtworkIds.length) {
      throw const FormatException('Duplicate completed artwork');
    }
  }

  static Map<String, dynamic> _requiredMap(Object? value, String label) {
    if (value is! Map) throw FormatException('Invalid $label');
    return Map<String, dynamic>.from(value);
  }

  static String _requiredString(
    Object? value,
    String label, {
    bool allowEmpty = false,
  }) {
    if (value is! String || (!allowEmpty && value.isEmpty)) {
      throw FormatException('Invalid $label');
    }
    return value;
  }

  static int _requiredNonNegativeInt(Object? value, String label) {
    if (value is! int || value < 0) throw FormatException('Invalid $label');
    return value;
  }

  static int _requiredPositiveInt(Object? value, String label) {
    if (value is! int || value < 1) throw FormatException('Invalid $label');
    return value;
  }

  static List<String> _stringList(Object? value, String label) {
    if (value is! List ||
        value.any((item) => item is! String || item.isEmpty)) {
      throw FormatException('Invalid $label');
    }
    return value.cast<String>();
  }

  static Map<String, dynamic> _decodeMap(String source, String label) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('Invalid $label');
    }
    return decoded;
  }
}
