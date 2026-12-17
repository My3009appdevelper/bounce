import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../shared/artwork/artwork_panel.dart' show FruitDetailStat;
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/stat_plaque.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../community/community_room_card.dart' show formatCommunityRate;
import '../../factory/domain/progress.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../pets/domain/pet_balance.dart';
import '../domain/gacha.dart';
import 'pet_stars.dart';

/// Las características de una mascota, iguales en su diálogo y en el premio del
/// boleto: pedazos, estrellas y px/s.
class PetStatPlaques extends StatelessWidget {
  const PetStatPlaques({
    required this.progress,
    required this.pet,
    required this.level,
    this.gained,
    super.key,
  });

  final Progress progress;
  final PetDefinition pet;
  final int level;

  /// Lo ganado, en la esquina de los pedazos.
  final String? gained;

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';
    final stars = progress.petStars(pet);
    final rate = level < 1
        ? '0'
        : formatCommunityRate(
            PetBalance.rateForLevel(level) * progress.petStarBonus(pet),
          );
    final shards = FruitDetailStat.image(
      GameIcon.puzzle,
      es ? 'Pedazos' : 'Shards',
      stars >= GachaBalance.maxStars
          ? (es ? '¡Máx!' : 'Max!')
          : '${progress.petShardProgress(pet)}/${GachaBalance.shardsFor(pet)}',
      color: FactoryPalette.plaqueText,
    );

    return StatPlaqueRow([
      if (gained case final gained?)
        SizedBox.square(
          dimension: StatPlaque.side,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              shards,
              // Plaquita en la esquina con lo ganado.
              Positioned(top: -6, right: -6, child: GainedBadge(gained)),
            ],
          ),
        )
      else
        shards,
      StatPlaque(
        children: [
          PetStarCluster(stars, size: 20, color: FactoryPalette.plaqueText),
        ],
      ),
      FruitDetailStat.image(
        GameIcon.pixels,
        es ? 'Píxeles por segundo' : 'Pixels per second',
        '$rate px/s',
        color: FactoryPalette.plaqueText,
      ),
    ]);
  }
}

/// Plaquita cuadrada con lo ganado, para la esquina de una placa o un emblema.
class GainedBadge extends StatelessWidget {
  const GainedBadge(this.text, {this.side = 38, super.key});

  final String text;
  final double side;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: side,
    child: WoodPlaque(
      size: WoodPlaqueSize.small,
      variant: WoodPlaqueVariant.square512x512,
      dimensions: Size.square(side),
      contentInsets: EdgeInsets.all(side * .13),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: FactoryPalette.purchaseGlow,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
    ),
  );
}
