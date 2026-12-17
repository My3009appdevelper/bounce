import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../features/factory/catalog/floor_catalog.dart';
import '../../features/gacha/domain/floor_orbs.dart';
import '../../features/settings/domain/game_balance.dart';
import '../../features/pets/catalog/pet_catalog.dart';
import '../../features/pets/domain/pet_balance.dart';
import '../../shared/artwork/pixel_art.dart';
import '../../features/factory/domain/progress.dart';
import '../storage/save_store.dart';

/// Local-only profiles used to exercise the game during development.
///
/// The profile is selected at compile time with `BOUNCE_PROFILE`. It is
/// deliberately available only in debug builds so a release build can never
/// create or load a laboratory progression by accident.
class DevelopmentProfile {
  const DevelopmentProfile._();

  static const requestedName = String.fromEnvironment(
    'BOUNCE_PROFILE',
    defaultValue: 'normal',
  );

  static bool get isLaboratory => kDebugMode && requestedName == 'laboratory';

  static Future<SaveStore> openStore(Directory baseDirectory) async {
    if (!isLaboratory) return SaveStore(baseDirectory);

    final directory = Directory(
      '${baseDirectory.path}${Platform.pathSeparator}profiles${Platform.pathSeparator}laboratory',
    );
    await directory.create(recursive: true);
    return SaveStore(directory);
  }

  /// Creates a rich but valid save using the same versioned save contract as
  /// normal games. This keeps the fixture close to real player data and lets
  /// all existing screens exercise their normal code paths.
  static Progress createLaboratoryProgress({FloorCatalog? catalog}) {
    final campaign = catalog ?? defaultFloorCatalog;
    // Solo los pisos que se abren sin cosechar.
    final products = [
      for (final floor in campaign.floors)
        if (floor.requiredHarvests == 0) ...floor.products,
    ];
    final completedArtworkIds = [for (final art in products) art.id];
    final backgrounds = {
      for (final floor in campaign.floors) floor.id: floor.backgroundCells,
    };
    final floorUpgrades = {
      for (final floor in campaign.floors)
        floor.id: {
          'queue': 2,
          'arrival': 20,
          'truckArrival': 20,
          'shipArrival': 20,
          'extraArrival': {
            for (final kind in const [
              'train',
              'plane',
              'cruise',
              'rocket',
              'spaceship',
            ])
              kind: 5,
          },
        },
    };
    final lastArtwork = products.last;

    final save = <String, dynamic>{
      'homeConstruction': {
        for (final pet in homePets) pet.id: pet.basePixels * 10,
      },
      'coins': 1000000000000,
      'earned': 1000000000000,
      'levels': {'speed': 25, 'value': 25},
      'floorUpgrades': floorUpgrades,
      'customerOrders': const <dynamic>[],
      'wholesaleOrders': const <dynamic>[],
      'backgroundCells': backgrounds,
      'marketTimeline': const <dynamic>[],
      'lastTruckFruit': const <String, String>{},
      'fruitStands': [for (final art in products) _standFor(art)],
      'cargoPricingVersion': 3,
      'coloredBalls': [
        for (var index = 0; index < _coloredBallPurchases; index++)
          {'pigment': lastArtwork.mainPigment.name},
      ],
      'canvasProgress': 0,
      'pigments': const <String, int>{},
      'completedArtworkIds': completedArtworkIds,
      'currentArtworkId': '',
      'legacyCompletedArt': 0,
      'classicCompletedArt': 0,
      'appearance': 'dark',
    };

    return Progress.fromJson(save, version: 28, catalog: campaign);
  }

  /// Starts the laboratory at the same state as a new normal game.
  ///
  /// Automation is a runtime option in the game screen; this fixture only
  /// isolates the local save from the normal profile.
  static Progress createFreshLaboratoryProgress({
    FloorCatalog? catalog,
    GameBalance balance = const GameBalance.defaults(),
  }) => Progress(balance: balance, catalog: catalog);

  /// Unlocks every floor, fruit, pet and orb, without maxing ball progression.
  ///
  /// Pets receive descending levels based on their catalog order, so the first
  /// pet gets one level per pet in the catalog and the last pet gets level 1.
  static Progress createUnlockedLaboratoryProgress({
    FloorCatalog? catalog,
    GameBalance balance = const GameBalance.defaults(),
  }) {
    final campaign = catalog ?? defaultFloorCatalog;
    final firstFruit = campaign.products.first;
    final petPixels = {
      for (final (index, pet) in homePets.indexed)
        pet.id: PetBalance.cumulativePixels(
          homePets.length - index,
          pet.basePixels,
        ),
    };
    final save = <String, dynamic>{
      'homeConstruction': petPixels,
      'coins': 100000000,
      'earned': 100000000,
      'levels': {'speed': 0, 'value': 0},
      'floorUpgrades': {
        for (final floor in campaign.floors)
          floor.id: {
            'queue': 0,
            'arrival': 0,
            'truckArrival': 1,
            'shipArrival': 1,
            'extraArrival': {
              for (final kind in const [
                'train',
                'plane',
                'cruise',
                'rocket',
                'spaceship',
              ])
                kind: 1,
            },
          },
      },
      'customerOrders': const <dynamic>[],
      'wholesaleOrders': const <dynamic>[],
      'backgroundCells': {
        for (final floor in campaign.floors) floor.id: floor.backgroundCells,
      },
      'marketTimeline': const <dynamic>[],
      'lastTruckFruit': const <String, String>{},
      'fruitStands': [
        for (final floor in campaign.floors)
          for (final art in floor.products) _unlockedStandFor(art),
      ],
      // Al día, para que no reemplace un balance elegido a propósito.
      'cargoPricingVersion': 6,
      'coloredBalls': [
        {'pigment': firstFruit.mainPigment.name},
      ],
      'canvasProgress': 0,
      'pigments': const <String, int>{},
      'completedArtworkIds': [
        for (final floor in campaign.floors)
          for (final art in floor.products) art.id,
      ],
      'currentArtworkId': '',
      'legacyCompletedArt': 0,
      'classicCompletedArt': 0,
      'appearance': 'dark',
      // Las cosechas que pide el último piso, para que todos queden abiertos.
      'harvests': campaign.floors
          .map((floor) => floor.requiredHarvests)
          .reduce(math.max),
      // El orbe de cada piso, recién desbloqueado (sin subir de nivel).
      'floorOrbs': {
        for (final floor in campaign.floors)
          floor.id: OrbBalance.copiesPerTier.first,
      },
      // Boletos dorados de sobra para probar: en la práctica no se acaban.
      'gachaTickets': 9999,
      'balance': balance.toJson(),
    };
    return Progress.fromJson(save, version: 28, catalog: campaign);
  }

  static const _coloredBallPurchases = 500;

  static Map<String, dynamic> _standFor(PixelArt art) => {
    'art': art.id,
    'stock': 1000,
    'totalSold': 1000,
    'speedLevel': 25,
    'valueLevel': 25,
    'productionPixels': art.canvasCells,
    'openingReference': 100000,
    'coloredBalls': [
      for (var index = 0; index < _coloredBallPurchases; index++)
        {'pigment': art.mainPigment.name},
    ],
  };

  static Map<String, dynamic> _unlockedStandFor(PixelArt art) => {
    'art': art.id,
    'stock': 0,
    'totalSold': 0,
    'speedLevel': 0,
    'valueLevel': 0,
    'productionPixels': art.canvasCells,
    'openingReference': 100000,
    'coloredBalls': [
      {'pigment': art.mainPigment.name},
    ],
  };
}
