/// Una construcción de la Tienda de Home: se paga con diamantes y cada compra
/// entrega una copia para colocar. Se puede comprar las veces que se quiera.
class ShopBuilding {
  const ShopBuilding({required this.assetId, required this.cost});

  /// Id en el catálogo de escenarios (`assets/scenarios/catalog.json`), que es
  /// donde están su nombre, su imagen y su tamaño.
  final String assetId;

  /// Diamantes que cuesta cada copia.
  final int cost;
}

/// Catálogo de la Tienda, en el orden en que se muestra. Para agregar una
/// construcción: poner la imagen en `assets/images/hogar/construcciones/`, registrarla en
/// el catálogo de escenarios y añadirla aquí con su costo.
const buildingShopCatalog = <ShopBuilding>[
  ShopBuilding(assetId: 'cerca_ramas', cost: 25),
  ShopBuilding(assetId: 'banco_rustico', cost: 75),
  ShopBuilding(assetId: 'arco_bosque', cost: 150),
  ShopBuilding(assetId: 'refugio_palitos', cost: 350),
  ShopBuilding(assetId: 'pabellon_bosque', cost: 1000),
  ShopBuilding(assetId: 'refugio_hojas', cost: 65),
  ShopBuilding(assetId: 'columpio_bosque', cost: 150),
  ShopBuilding(assetId: 'arco_vegetal', cost: 300),
  ShopBuilding(assetId: 'mirador_elevado', cost: 700),
  ShopBuilding(assetId: 'santuario_bosque', cost: 1750),
];
