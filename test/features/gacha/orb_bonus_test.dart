import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bounce_ball/core/config/development_profile.dart';
import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/catalog/floor_catalog.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/factory/game/factory_game.dart';
import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/profile/data/player_save_snapshot.dart';
import 'package:bounce_ball/features/scenarios/home_layout_repository.dart';
import 'package:bounce_ball/features/scenarios/scenario_definition.dart';
import 'package:bounce_ball/shared/artwork/pixel_art.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _emptyHome() => {
  'selected_id': HomeLayoutRepository.layoutId(0),
  'layouts': [
    for (var index = 0; index < HomeLayoutRepository.layoutCount; index++)
      ScenarioDefinition(
        id: HomeLayoutRepository.layoutId(index),
        name: 'Home ${index + 1}',
        backgroundColor: '#87A85C',
        groundAsset: 'assets/images/grass.webp',
        seed: index + 1,
        objects: const [],
        worldSize: homeLayoutWorldSize,
      ).toJson(),
  ],
};

/// Seis parcelas completas (dos filas de tres) con el orbe de [floorId], o sin
/// él si [orb] es falso.
Progress _floor(String floorId, {bool orb = true}) {
  final progress = DevelopmentProfile.createLaboratoryProgress(
    catalog: FloorCatalog([
      FloorDefinition(
        id: floorId,
        englishName: floorId,
        spanishName: floorId,
        products: campaignArtwork.take(6),
      ),
    ]),
  )..orbLuck = math.Random(5);
  if (orb) progress.floorOrbs[floorId] = 1;
  return progress;
}

/// Rebotes en la primera parcela suficientes para muchas cosechas.
void _bounce(Progress progress, int weight) {
  final stand = progress.fruitStands.first;
  progress.creditBounce(stand.art.mainPigment, stand: stand, weight: weight);
}

/// Justo los rebotes para una cosecha en la primera parcela. Devuelve los
/// píxeles que pasaron de ella al siguiente dibujo.
int _oneHarvest(Progress progress) {
  final stand = progress.fruitStands.first;
  final cells = stand.art.canvasCells;
  final missing = cells - progress.paintedCells(stand.art) % cells;
  final step = stand.pigmentMultiplier;
  final weight = (missing + step - 1) ~/ step;
  _bounce(progress, weight);
  return weight * step - missing;
}

/// Todo lo producido en el piso, en píxeles.
int _produced(Progress progress) => progress.fruitStands.fold(
  0,
  (sum, stand) =>
      sum +
      stand.stock * stand.art.canvasCells +
      progress.paintedCells(stand.art) % stand.art.canvasCells,
);

/// Cuánto más produce el piso con orbe que sin él, tras muchas cosechas.
double _gain(String floorId, {int weight = 4000000}) {
  int run(Progress progress) {
    final before = _produced(progress);
    _bounce(progress, weight);
    return _produced(progress) - before;
  }

  return run(_floor(floorId)) / run(_floor(floorId, orb: false));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada piso tiene su efecto', () {
    Iterable<String> floorsOf(OrbEffect effect) => [
      for (final orb in floorOrbDefinitions)
        if (orb.effectKind == effect) orb.floorId,
    ];

    expect(floorsOf(OrbEffect.rain), ['fruit-shop', 'cereals', 'nursery']);
    expect(floorsOf(OrbEffect.irrigation), [
      'farm',
      'flower-shop',
      'greenhouse',
    ]);
    expect(floorsOf(OrbEffect.sprout), ['barnyard', 'mushrooms']);
    expect(floorsOf(OrbEffect.miracle), ['apiary', 'enchanted']);
  });

  test('lo que da sube con el nivel del orbe', () {
    expect(OrbTier.values.map(OrbBalance.extraPercent), [10, 15, 20, 25]);
  });

  test('llueve justo la parte del tiempo que da el orbe', () {
    final progress = _floor('fruit-shop');
    final floor = progress.catalog.floors.first;
    int rainySeconds() => [
      for (var second = 0; second < OrbBalance.rainCycle; second++)
        if ((progress..orbClock = second.toDouble()).isRaining(floor)) second,
    ].length;

    expect(rainySeconds(), 12);
    progress.floorOrbs['fruit-shop'] = OrbBalance.maxCopies;
    expect(rainySeconds(), 30);
    progress.floorOrbs.clear();
    expect(rainySeconds(), 0);
  });

  test('mientras llueve las cosechas salen dobles', () {
    final dry = _floor('fruit-shop');
    final wet = _floor('fruit-shop')..orbClock = OrbBalance.rainCycle - 1;
    final start = dry.fruitStands.first.stock;

    _bounce(dry, 100000);
    _bounce(wet, 100000);

    final normal = dry.fruitStands.first.stock - start;
    expect(normal, greaterThan(10));
    expect(wet.fruitStands.first.stock - start, normal * 2);
  });

  test('estando fuera, la lluvia cuenta en promedio', () {
    final base = _floor('fruit-shop', orb: false);
    final boosted = _floor('fruit-shop');
    int away(Progress progress) =>
        progress.creditAwayBounces(progress.fruitStands.first, 100000).harvested;

    final normal = away(base);

    expect(away(boosted), normal + normal * 10 ~/ 100);
  });

  test('el brote deja empezado el siguiente dibujo', () {
    final progress = _floor('barnyard');
    final stand = progress.fruitStands.first;

    final over = _oneHarvest(progress);

    // q = 10/110 de 144 píxeles son 13, más lo que sobró de la cosecha.
    expect(
      progress.paintedCells(stand.art) % stand.art.canvasCells,
      over + 13,
    );
  });

  test('el riego adelanta solo a las parcelas vecinas', () {
    final progress = _floor('farm');
    final stands = progress.fruitStands;
    final painted = [
      for (final stand in stands) progress.paintedCells(stand.art),
    ];

    _oneHarvest(progress);

    for (final (index, stand) in stands.indexed.skip(1)) {
      // La primera tiene a su derecha la 1 y debajo la 3.
      expect(
        progress.paintedCells(stand.art) != painted[index],
        index == 1 || index == 3,
        reason: 'parcela $index',
      );
    }
    expect(progress.orbEvents.single.to, [
      stands[1].art.id,
      stands[3].art.id,
    ]);
  });

  test('brote, riego y milagro dan lo mismo: 10% más', () {
    expect(_gain('barnyard'), closeTo(1.1, .005));
    expect(_gain('farm'), closeTo(1.1, .005));
    // El milagro es al azar: con muchas cosechas se acerca.
    expect(_gain('apiary', weight: 40000000), closeTo(1.1, .02));
  });

  test('el milagro cosecha todas las parcelas a la vez', () {
    final progress = _floor('apiary');
    final before = [for (final stand in progress.fruitStands) stand.stock];

    _bounce(progress, 4000000);

    final gained = [
      for (final (index, stand) in progress.fruitStands.indexed.skip(1))
        stand.stock - before[index],
    ];
    expect(gained.first, greaterThan(0));
    expect(gained.toSet(), hasLength(1));
  });

  test('completar un producto también activa el orbe', () {
    final progress = Progress()..floorOrbs['fruit-shop'] = 1;
    progress.orbClock = OrbBalance.rainCycle - 1;
    final art = progress.currentArt!;
    final stand = progress.currentStand;

    while (!progress.isArtworkComplete(art)) {
      progress.creditBounce(art.mainPigment, stand: stand);
    }

    expect(stand.stock, 2);
  });

  test('estando fuera no se guardan animaciones', () {
    final progress = _floor('farm');

    progress.creditAwayBounces(progress.fruitStands.first, 100000);

    expect(progress.orbEvents, isEmpty);
  });

  testWidgets('el edificio dibuja la lluvia y los demás efectos', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final floorId in ['fruit-shop', 'farm', 'barnyard', 'apiary']) {
        final progress = _floor(floorId)..orbClock = OrbBalance.rainCycle - 1;
        final game = FactoryGame(progress, onEconomyChanged: () {});
        game.onGameResize(Vector2(400, 700));
        await game.onLoad();
        _bounce(progress, 4000000);
        game.update(.1);
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder));
        recorder.endRecording().dispose();
        expect(progress.orbEvents, isEmpty, reason: floorId);
      }
    });
  });

  test('lo juntado de la lluvia estando fuera se guarda', () {
    final progress = Progress()
      ..floorOrbs['fruit-shop'] = 1
      ..orbCharge['fruit-shop'] = 70;

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
    );
    final cloud = PlayerSaveSnapshot.fromJson(
      PlayerSaveSnapshot.capture(
        progress: progress,
        homeState: _emptyHome(),
      ).toJson(),
    ).restoreProgress();

    expect(restored.orbCharge, {'fruit-shop': 70});
    expect(cloud.orbCharge, {'fruit-shop': 70});
  });

  test('cada orbe se explica sin números', () {
    final texts = {
      for (final orb in floorOrbDefinitions) orb.effect(true),
    };

    expect(texts, {
      'Lluvia: de vez en cuando todo sale doble',
      'Riego: cada cosecha riega a sus vecinas',
      'Brote: el siguiente dibujo nace empezado',
      'Milagro: rara vez cosecha todo el piso',
    });
  });
}
