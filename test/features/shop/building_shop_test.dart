import 'package:bounce_ball/core/storage/save_store.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/materials/domain/home_material.dart';
import 'package:bounce_ball/features/scenarios/scenario_catalog.dart';
import 'package:bounce_ball/features/shop/domain/building_shop_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada construcción de la tienda tiene imagen y costo', () async {
    await loadScenarioCatalog();
    for (final building in buildingShopCatalog) {
      expect(
        scenarioAssetById(building.assetId)?.path,
        isNotNull,
        reason: building.assetId,
      );
      expect(building.cost, greaterThan(0), reason: building.assetId);
    }
  });

  test('comprar cobra diamantes, suma una copia y se guarda', () {
    final fence = buildingShopCatalog.first;
    final progress = Progress()..addMaterial(HomeMaterial.diamante, 60);

    expect(progress.buyBuilding(fence), isTrue);
    expect(progress.buyBuilding(fence), isTrue);
    // 60 - 25 - 25 = 10: no alcanza para la tercera y no se cobra nada.
    expect(progress.buyBuilding(fence), isFalse);
    expect(progress.diamonds, 10);
    expect(progress.boughtBuildings, {fence.assetId: 2});

    final restored = Progress.fromJson(
      progress.toJson(),
      version: SaveStore.currentVersion,
      catalog: progress.catalog,
    );
    expect(restored.boughtBuildings, {fence.assetId: 2});
  });
}
