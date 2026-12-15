import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../community/community_completion_dialog.dart';
import '../../community/community_repository.dart';
import '../../community/models/community_room.dart';
import '../../home/domain/home_object_catalog.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../pets/presentation/pet_completion_dialog.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/artwork/pixel_art.dart' show Pigment;
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_snackbar.dart';
import '../catalog/floor_catalog.dart';
import '../../scenarios/scenario_catalog.dart';

class LaboratoryPreviewsScreen extends StatefulWidget {
  const LaboratoryPreviewsScreen({super.key});

  @override
  State<LaboratoryPreviewsScreen> createState() =>
      _LaboratoryPreviewsScreenState();
}

class _LaboratoryPreviewsScreenState extends State<LaboratoryPreviewsScreen> {
  final _random = math.Random();
  List<CommunityRoom> _artworks = CommunityRepository.cachedFirstPage;
  bool _loadingArtworks = false;
  bool _previewSequenceActive = false;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';

  String _text(String english, String spanish) => _spanish ? spanish : english;

  List<T> _randomPreviewBatch<T>(Iterable<T> catalog) {
    final candidates = catalog.toList()..shuffle(_random);
    if (candidates.length <= 1) return candidates;

    final maximum = math.min(5, candidates.length);
    final count = 2 + _random.nextInt(maximum - 1);
    return candidates.take(count).toList(growable: false);
  }

  Future<void> _runPreviewSequence(Future<void> Function() preview) async {
    if (_previewSequenceActive) return;
    setState(() => _previewSequenceActive = true);
    try {
      await preview();
    } catch (error, stackTrace) {
      debugPrint('[LABORATORY][PREVIEW] $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (mounted) setState(() => _previewSequenceActive = false);
    }
  }

  Future<void> _showFruitPreview() => _runPreviewSequence(() async {
    final fruits = _randomPreviewBatch(defaultFloorCatalog.products);
    for (final fruit in fruits) {
      if (!mounted) return;
      final sampleBalls = <Pigment?>[
        for (final pigment in fruit.requirements.keys)
          for (var index = 0; index < 4; index++) pigment,
      ];
      await ArtworkDialog.showCompletion(context, fruit, sampleBalls);
    }
  });

  Future<void> _showPetPreview() => _runPreviewSequence(() async {
    final pets = _randomPreviewBatch(homePets);
    for (final pet in pets) {
      if (!mounted) return;
      await PetCompletionDialog.show(context, pet);
    }
  });

  Future<void> _showLocalConstructionPreview() => _runPreviewSequence(() async {
    await loadScenarioCatalog();
    if (!mounted) return;
    final constructions = [
      for (final object in homeUnlockableObjects)
        if (scenarioAssetById(object.assetId) case final asset?)
          if (asset.path != null) asset,
    ];
    if (constructions.isEmpty) {
      WoodPlaqueSnackBar.show(
        context,
        _text(
          'No local construction is available for preview.',
          'No hay una construcción local disponible para previsualizar.',
        ),
      );
      return;
    }

    for (final construction in _randomPreviewBatch(constructions)) {
      if (!mounted) return;
      await CompletionCelebration.show(
        context,
        name: construction.name(_spanish),
        image: Image.asset(
          construction.path!,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      );
    }
  });

  Future<void> _showCommunityPreview() => _runPreviewSequence(() async {
    var artworks = _artworks;
    if (artworks.isEmpty) {
      setState(() => _loadingArtworks = true);
      try {
        artworks = await CommunityRepository().catalog();
        if (mounted) setState(() => _artworks = artworks);
      } catch (error, stackTrace) {
        debugPrint('[LABORATORY][PREVIEW] Community catalog failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        if (mounted) setState(() => _loadingArtworks = false);
      }
    }
    if (!mounted) return;

    final candidatesById = <String, CommunityRoom>{};
    for (final room in artworks) {
      if (room.artwork.imagePath.isNotEmpty) {
        candidatesById.putIfAbsent(room.artwork.id, () => room);
      }
    }
    final candidates = [...candidatesById.values];
    if (candidates.isEmpty) {
      WoodPlaqueSnackBar.show(
        context,
        _text(
          'No community artwork is available for preview.',
          'No hay una construcción comunitaria disponible para previsualizar.',
        ),
      );
      return;
    }

    const contribution = 125000;
    final previews = _randomPreviewBatch(candidates);
    for (final artworkRoom in previews) {
      if (!mounted) return;
      final now = DateTime.now().toUtc();
      final room = CommunityRoom.forArtwork(
        artworkRoom.artwork,
        state: {
          'id':
              'laboratory-preview-${artworkRoom.artwork.id}-'
              '${now.microsecondsSinceEpoch}',
          'status': 'completed',
          'target_pixels': artworkRoom.artwork.requiredPixels,
          'accumulated_pixels': artworkRoom.artwork.requiredPixels,
          'pixels_per_second': 0,
          'ends_at': now.toIso8601String(),
          'last_calculated_at': now.toIso8601String(),
          'server_time': now.toIso8601String(),
          'my_contribution': contribution,
          'player_count': 12,
          'pet_count': 5,
          'my_pet_count': 5,
        },
      );
      await CommunityCompletionDialog.show(context, room: room);
    }
  });

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w900,
    );
    return FactoryGrass(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                child: Row(
                  children: [
                    WoodPlaqueButton(
                      onPressed: () => Navigator.of(context).pop(),
                      size: WoodPlaqueSize.medium,
                      variant: WoodPlaqueConfig.editorAction,
                      tooltip: _text('Back', 'Regresar'),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: FactoryPalette.plaqueText,
                      ),
                    ),
                    Expanded(
                      child: WoodPlaqueTitle(
                        size: WoodPlaqueSize.large,
                        variant: WoodPlaqueConfig.editorPanel,
                        child: Text(
                          _text('Laboratory previews', 'Vistas previas'),
                          textAlign: TextAlign.center,
                          style: titleStyle,
                        ),
                      ),
                    ),
                    SizedBox(width: WoodPlaqueSize.medium.squareSide),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _text(
                            'Open either celebration without changing your save.',
                            'Abre cualquiera de las felicitaciones sin modificar tu partida.',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: FactoryPalette.plaqueText,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 24),
                        _previewButton(
                          icon: Icons.local_florist_rounded,
                          label: _text('Fruit unlock', 'Desbloqueo de fruta'),
                          onPressed: _previewSequenceActive
                              ? null
                              : _showFruitPreview,
                        ),
                        const SizedBox(height: 16),
                        _previewButton(
                          icon: Icons.construction_rounded,
                          label: _loadingArtworks
                              ? _text(
                                  'Loading artwork…',
                                  'Cargando construcción…',
                                )
                              : _text(
                                  'Community construction',
                                  'Construcción comunitaria',
                                ),
                          onPressed: _loadingArtworks || _previewSequenceActive
                              ? null
                              : _showCommunityPreview,
                        ),
                        const SizedBox(height: 16),
                        _previewButton(
                          icon: Icons.pets_rounded,
                          label: _text('Pet unlock', 'Desbloqueo de mascota'),
                          onPressed: _previewSequenceActive
                              ? null
                              : _showPetPreview,
                        ),
                        const SizedBox(height: 16),
                        _previewButton(
                          icon: Icons.bed_rounded,
                          label: _text(
                            'Local construction',
                            'Construcción local',
                          ),
                          onPressed: _previewSequenceActive
                              ? null
                              : _showLocalConstructionPreview,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) => WoodPlaqueButton(
    onPressed: onPressed,
    size: WoodPlaqueSize.mega,
    fitChild: false,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 26, color: FactoryPalette.plaqueText),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: FactoryPalette.plaqueText,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    ),
  );
}
