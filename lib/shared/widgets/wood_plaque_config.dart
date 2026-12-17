import 'wood_plaque.dart';

/// Selecciones visuales de las placas por pantalla y componente del juego.
///
/// Cambia la variante aquí para ajustar el aspecto en el lugar indicado. Un
/// valor `null` conserva la placa rectangular predeterminada.
abstract final class WoodPlaqueConfig {
  /// Fallback para las placas rectangulares si no se selecciona un marco.
  static const WoodPlaqueVariant? defaultRectangle = null;

  /// `FactoryChrome`: piso y monedas de la barra superior; `FactoryScreen`:
  /// encabezados y opciones del drawer.
  static const buildingHeader = WoodPlaqueVariant.landscape1280x512;

  /// `FactoryScreen`: botón de menú del AppBar y placas cuadradas de navegación.
  static const buildingMenuButton = WoodPlaqueVariant.square512x512;

  /// `UpgradePage`: marco detrás de la imagen de cada vehículo.
  static const vehicleUpgradeImage = WoodPlaqueVariant.square512x512;

  /// `UpgradePage`: placa de precio o `MAX` debajo de cada vehículo.
  static const vehicleUpgradePrice = WoodPlaqueVariant.landscape640x256;

  /// `CustomerArrival`: placa detrás de la fruta que pide cada cliente.
  static const customerOrderFruit = WoodPlaqueVariant.square512x512;

  /// `FruitEmblem._buildPlotEmblem`: marco de las parcelas y detalles de fruta
  /// que muestran la placa inferior con texto.
  static const fruitPlotFrame = WoodPlaqueVariant.round512x512;

  /// `FruitEmblem._buildCircularEmblem`: emblema compacto de fruta en Home.
  static const fruitEmblemCompact = WoodPlaqueVariant.round512x512;

  /// `FruitEmblem._buildCircularEmblem`: emblema grande en detalles y
  /// celebraciones de frutas.
  static const fruitEmblemLarge = WoodPlaqueVariant.round512x512;

  /// `ArtworkPanel._FruitDetailStat`: placas cuadradas de estadísticas de fruta.
  static const fruitDetailStat = WoodPlaqueVariant.square512x512;

  /// `PetEmblem`: marco circular de mascotas en Home y en las listas de Comunidad.
  static const petEmblem = WoodPlaqueVariant.round512x512;

  /// `CommunityWorkingPets`: placa de cada mascota y su cantidad trabajando.
  static const communityPetTile = WoodPlaqueVariant.landscape896x256;

  /// `CommunityPets`: botones de deshacer y regresar mascota.
  static const communityPetAction = WoodPlaqueVariant.square512x512;

  /// `CommunityPets`: botón rectangular para asignar las mascotas seleccionadas.
  static const communityPetAssignmentButton =
      WoodPlaqueVariant.landscape1280x512;

  /// `CommunityRoomCard._construction`: marco de la construcción en la sala.
  static const communityRoomConstruction = WoodPlaqueVariant.square512x512;

  /// `CommunityRoomCard._information`: placa con el nombre de la construcción.
  static const communityRoomInformation = WoodPlaqueVariant.landscape1280x512;

  /// `CommunityRoomCard._indicatorPlaque`: marcos de los indicadores de jugadores
  /// y mascotas en la sala.
  static const communityRoomIndicator = WoodPlaqueVariant.square512x512;

  /// `CommunityCatalogRoomCard._construction`: marco de la imagen en el catálogo.
  static const communityCatalogConstruction = WoodPlaqueVariant.round512x512;

  /// `CommunityArtworkCard._information`: placa de título y progreso del catálogo.
  static const communityCatalogInformation = WoodPlaqueVariant.landscape640x256;

  /// `CommunitySquareActionButton`: botón para volver desde la página de una sala.
  static const communityActionButton = WoodPlaqueVariant.square512x512;

  /// `BalanceEditor` y `MarketBalanceSummary`: títulos y placas de valores.
  static const gameSettingsPanel = WoodPlaqueVariant.landscape1280x512;

  /// `BalanceEditor._woodAction`: botones para editar y aplicar parámetros.
  static const gameSettingsAction = WoodPlaqueVariant.landscape1280x512;

  /// `ScenarioEditorScreen` y `LaboratoryPreviewsScreen`: títulos del editor.
  static const editorPanel = WoodPlaqueVariant.landscape640x256;

  /// Botones cuadrados del editor de escenarios y distribuciones de Home.
  static const editorAction = WoodPlaqueVariant.square512x512;

  /// Tamaño de las construcciones seleccionables en el constructor de Home.
  static const homeConstructorObjectSize = WoodPlaqueSize.large;

  /// Placa y tamaño de las muestras de entorno de los constructores.
  static const constructorEnvironmentPlaque =
      WoodPlaqueVariant.portraitTransparent384x512;
  static const constructorEnvironmentPlaqueSize = WoodPlaqueSize.large;

  /// Escala horizontal y vertical del fondo dentro de la placa transparente.
  /// Valores mayores amplían y recortan el fondo; menores dejan ver el entorno.
  static const constructorEnvironmentBackgroundWidthFactor = 1.0;
  static const constructorEnvironmentBackgroundHeightFactor = 1.0;

  /// `ScenarioSceneView`: controles para duplicar y borrar el objeto seleccionado.
  static const editorCanvasAction = WoodPlaqueVariant.square512x512;

  /// `WoodPlaqueSlider`: control deslizante horizontal del editor.
  static const editorSliderThumb = WoodPlaqueVariant.square256x256;

  /// `WoodPlaqueSwitch`: base rectangular del interruptor en el editor.
  static const editorSwitchTrack = WoodPlaqueVariant.landscape640x256;

  /// `WoodPlaqueSwitch`: botón cuadrado del interruptor en el editor.
  static const editorSwitchThumb = WoodPlaqueVariant.square256x256;

  /// `WoodPlaqueSegmentedButton`: opciones de orden visual del inspector.
  static const editorSegment = WoodPlaqueVariant.square512x512;

  /// Control de `WoodPlaqueScrollbar` y control vertical de `WoodPlaqueSlider`.
  static const editorScrollbarThumb = WoodPlaqueVariant.landscape640x256;

  /// Placa única para los títulos de todos los diálogos enmarcados.
  static const dialogTitle = WoodPlaqueVariant.landscape640x256;

  /// `BounceDialogCloseButton`: placa cuadrada para cerrar cualquier diálogo.
  static const dialogCloseButton = WoodPlaqueVariant.square512x512;

  /// Marco predeterminado de `WoodPlaqueButton` si la página no lo reemplaza.
  static const dialogButton = WoodPlaqueVariant.landscape1280x512;

  /// Botón principal y opciones del selector `WoodPlaqueDropdown`.
  static const dropdownButton = WoodPlaqueVariant.landscape1280x256;

  /// Alto del selector principal, conservando la proporción de la variante.
  static const dropdownButtonHeight = 44.8;

  /// `ReboteScreen`: la ventaja de mi mascota, en la placa larga de los campos
  /// de texto.
  static const rebotePetAdvantage = WoodPlaqueVariant.landscape1280x256;

  /// Placa flotante de mensajes dibujada por `WoodPlaqueSnackBar`.
  static const snackbar = WoodPlaqueVariant.landscape1280x256;

  /// Variante floral disponible; asígnala al selector de una pantalla para usarla.
  static const flowerPlant1 = WoodPlaqueVariant.flowerPlant1;

  /// Variante floral disponible; asígnala al selector de una pantalla para usarla.
  static const flowerPlant2 = WoodPlaqueVariant.flowerPlant2;

  /// Variante floral disponible; asígnala al selector de una pantalla para usarla.
  static const flowerPlant3 = WoodPlaqueVariant.flowerPlant3;

  /// Variante floral disponible; asígnala al selector de una pantalla para usarla.
  static const flowerPlant4 = WoodPlaqueVariant.flowerPlant4;

  /// Variante floral disponible; asígnala al selector de una pantalla para usarla.
  static const flowerPlant5 = WoodPlaqueVariant.flowerPlant5;
}
