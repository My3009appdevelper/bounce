import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_snackbar.dart';
import '../home/domain/home_simulation.dart';
import '../home/domain/home_territory.dart';
import '../materials/domain/home_material.dart';
import '../pets/catalog/pet_catalog.dart';
import '../scenarios/home_layout_repository.dart';
import '../scenarios/scenario_camera_viewport.dart';
import '../scenarios/scenario_catalog.dart';
import '../scenarios/scenario_definition.dart';
import '../scenarios/scenario_ground_backdrop.dart';
import '../scenarios/scenario_scene_view.dart';
import 'friends_repository.dart';

/// Mascotas del amigo que muestran globito en esta visita: hasta completar tres,
/// sin las que ya se recogieron.
List<PetDefinition> visitBubblePets(
  List<PetDefinition> pets,
  FriendVisit visit,
  math.Random random,
) {
  final left = FriendVisit.maxBubbles - visit.collected.length;
  if (!visit.canReward || left <= 0) return const [];
  final candidates = [
    for (final pet in pets)
      if (!visit.collected.contains(pet.id) &&
          MaterialBalance.materialOf(pet.id) != null)
        pet,
  ]..shuffle(random);
  return candidates.take(left).toList();
}

/// El Home activo de un amigo: su terreno, sus objetos y sus mascotas, sin
/// botones de construir. Aquí se recogen los globitos de la visita y se le deja
/// un regalo.
class FriendHomeScreen extends StatefulWidget {
  const FriendHomeScreen({
    super.key,
    required this.friend,
    required this.repository,
    required this.simulation,
    required this.onProgressChanged,
  });

  final FriendPlayer friend;
  final FriendsRepository repository;

  /// Mi casa: ahí caen los materiales, y sus mascotas fijan las cantidades.
  final HomeSimulation simulation;
  final VoidCallback onProgressChanged;

  @override
  State<FriendHomeScreen> createState() => _FriendHomeScreenState();
}

class _FriendHomeScreenState extends State<FriendHomeScreen> {
  final _camera = ScenarioCameraController();
  Size? _viewport;
  ScenarioDefinition? _scene;
  List<PetDefinition> _pets = const [];
  int _landLevel = 0;
  bool _loading = true;
  Object? _error;
  FriendVisit? _visit;
  bool _gifted = false;
  bool _sendingGift = false;
  final _bubbles = ValueNotifier<Map<String, HomeMaterial>>(const {});
  final _random = math.Random();

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String english, String spanish) => _spanish ? spanish : english;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _camera.dispose();
    _bubbles.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final home = await widget.repository.home(widget.friend.userId);
      ScenarioDefinition? scene;
      if (home.layout case final layout?) {
        scene = await HomeLayoutRepository.visitLayout(layout);
        if (!mounted) return;
        await Future.wait([
          ScenarioGroundBackdrop.prepareAsset(context, scene.groundAsset),
          ScenarioSceneView.prepareGroundAsset(scene.groundAsset),
        ]);
      }
      if (!mounted) return;
      setState(() {
        _scene = scene;
        _pets = [
          for (final pet in homePets)
            if (pet.levelAt(home.petPixels[pet.id] ?? 0) >= 1 &&
                !home.workingPetIds.contains(pet.id))
              pet,
        ];
        _landLevel = scene == null
            ? 0
            : math.max(
                home.landLevel ?? 0,
                HomeTerritory.levelRequiredBy([scene]),
              );
        _visit = home.visit;
        _gifted = home.visit.gifted;
        _bubbles.value = {
          for (final pet in visitBubblePets(_pets, home.visit, _random))
            pet.id: MaterialBalance.materialOf(pet.id)!,
        };
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS][VISIT] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  /// Toca un globito: se ve la ganancia de una vez y el material entra a mi
  /// casa cuando el servidor lo confirma.
  PendingMaterial? _collect(String petId) {
    final material = _bubbles.value[petId];
    final pet = petForId(petId);
    if (material == null || pet == null) return null;
    final amount = widget.simulation.visitMaterialAmount(pet);
    _bubbles.value = {..._bubbles.value}..remove(petId);
    unawaited(_confirmCollect(petId, material, amount));
    return PendingMaterial(material, amount);
  }

  Future<void> _confirmCollect(
    String petId,
    HomeMaterial material,
    int amount,
  ) async {
    try {
      await widget.repository.collectVisitMaterial(widget.friend.userId, petId);
      // Aunque ya haya salido de la visita, el material es suyo.
      widget.simulation.receiveMaterial(material, amount);
      widget.onProgressChanged();
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS][COLLECT] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      // Si el servidor no lo rechazó (sin internet), el globito vuelve.
      if (!'$error'.contains('friend_')) {
        _bubbles.value = {..._bubbles.value, petId: material};
      }
      WoodPlaqueSnackBar.show(
        context,
        friendErrorMessage(error, spanish: _spanish),
        replaceCurrent: true,
      );
    }
  }

  Future<void> _leaveGift() async {
    setState(() => _sendingGift = true);
    String message;
    try {
      await widget.repository.leaveGift(widget.friend.userId);
      if (!mounted) return;
      _gifted = true;
      message = _text(
        'You left a gift for ${widget.friend.username}!',
        '¡Le dejaste un regalo a ${widget.friend.username}!',
      );
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS][GIFT] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      message = friendErrorMessage(error, spanish: _spanish);
    }
    setState(() => _sendingGift = false);
    WoodPlaqueSnackBar.show(context, message, replaceCurrent: true);
  }

  void _placeCamera(ScenarioDefinition scene, Size viewport) {
    if (_viewport == viewport) return;
    _viewport = viewport;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _viewport != viewport) return;
      _camera.configureBounds(
        worldSize: scene.worldSize,
        viewportSize: viewport,
      );
      _camera.value = ScenarioCameraViewport.transformForZoom(
        scene.worldSize,
        viewport,
        scene.camera.initialZoom,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: FactoryGrass(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (scene != null) _view(scene) else Center(child: _status()),
                Positioned(top: 8, left: 8, right: 64, child: _nameSign()),
                if (_visit case final visit?)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Center(child: _reward(visit)),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: SizedBox.square(
                    dimension: WoodPlaqueSize.medium.squareSide,
                    child: WoodPlaqueButton(
                      tooltip: _text('Back', 'Regresar'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      size: WoodPlaqueSize.medium,
                      variant: WoodPlaqueConfig.editorAction,
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: factoryPlaqueText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nameSign() => Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: 192,
      height: 48,
      child: WoodPlaque(
        size: WoodPlaqueSize.large,
        variant: WoodPlaqueConfig.dropdownButton,
        dimensions: const Size(192, 48),
        child: Text(
          widget.friend.username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: factoryPlaqueText,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );

  Widget _reward(FriendVisit visit) {
    if (visit.canReward && !_gifted) {
      return WoodPlaqueDialogButton(
        label: _text('Leave a gift', 'Dejar regalo'),
        icon: Icons.card_giftcard_rounded,
        onPressed: _sendingGift ? null : _leaveGift,
      );
    }
    return Text(
      visit.canReward
          ? _text('Gift left today', 'Regalo de hoy entregado')
          : _text(
              'No more rewards today. You can still look around.',
              'Hoy ya no hay premios. Puedes mirar sin problema.',
            ),
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: FactoryPalette.plaqueText,
        fontWeight: FontWeight.w800,
        shadows: [Shadow(color: FactoryPalette.woodShadow, blurRadius: 3)],
      ),
    );
  }

  Widget _status() {
    if (_loading) return const CircularProgressIndicator();
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        _error != null
            ? friendErrorMessage(_error!, spanish: _spanish)
            : _text(
                'This Home has not been saved to the cloud yet.',
                'Este Home todavía no se ha guardado en la nube.',
              ),
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: FactoryPalette.plaqueText,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _view(ScenarioDefinition scene) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      _placeCamera(scene, viewport);
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ScenarioGroundBackdrop(
              assetPath: scene.groundAsset,
              backgroundColor: scenarioColor(scene.backgroundColor),
              camera: _camera,
            ),
          ),
          InteractiveViewer(
            transformationController: _camera,
            minScale: scene.camera.minZoom,
            maxScale: scene.camera.maxZoom,
            boundaryMargin: ScenarioCameraViewport.boundaryMarginForMinimumZoom(
              scene.worldSize,
              viewport,
              scene.camera.minZoom,
            ),
            constrained: false,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: scene.worldSize.width,
              height: scene.worldSize.height,
              child: ScenarioSceneView(
                definition: scene,
                walkableBounds: HomeTerritory.boundsForLevel(
                  scene.worldSize,
                  _landLevel,
                ),
                pets: _pets,
                totalPetCount: _pets.length,
                maxRenderedPets: _pets.length,
                useVariants: false,
                materialBubbles: _bubbles,
                onMaterialBubbleTap: _collect,
              ),
            ),
          ),
        ],
      );
    },
  );
}
