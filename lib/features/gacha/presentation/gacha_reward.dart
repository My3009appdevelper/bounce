import 'package:flutter/material.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../../factory/domain/progress.dart';
import '../domain/gacha.dart';
import 'orb_view.dart';
import 'pet_stat_plaques.dart';

/// Pantalla de logro de lo que salió de un boleto. Con orbe salen los dos
/// juntos, como al abrir varios; si solo salió la mascota, va en grande con sus
/// pedazos (con lo ganado), sus estrellas y sus px/s.
Future<void> showGachaReward(
  BuildContext context, {
  required Progress progress,
  required GachaPull pull,
}) {
  if (pull.orb != null) return showGachaSummary(context, [pull]);
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  final pet = pull.pet;
  final level = pet.levelAt(progress.homeConstruction(pet.id));
  final style = (Theme.of(context).textTheme.titleMedium ?? const TextStyle())
      .copyWith(color: FactoryPalette.plaqueText, fontWeight: FontWeight.w800);

  return CompletionCelebration.show(
    context,
    name: spanish ? pet.nameEs : pet.nameEn,
    image: Image.asset(
      pet.constructionAsset,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    ),
    details: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(GachaBalance.rarityOf(pet).name(spanish), style: style),
        const SizedBox(height: 8),
        PetStatPlaques(
          progress: progress,
          pet: pet,
          level: level,
          gained: _gained(pull, spanish),
        ),
      ],
    ),
  );
}

String _gained(GachaPull pull, bool spanish) =>
    pull.isNew ? (spanish ? '¡Nueva!' : 'New!') : '+${pull.shards}';

/// Resumen de varios boletos: las mascotas juntas, cada una con lo que dio.
Future<void> showGachaSummary(BuildContext context, List<GachaPull> pulls) {
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  // Un orbe por piso, con su último nivel y cuántas veces salió.
  final orbs = <String, ({OrbPull last, int count})>{};
  for (final orb in pulls.map((pull) => pull.orb).nonNulls) {
    orbs[orb.floorId] = (last: orb, count: (orbs[orb.floorId]?.count ?? 0) + 1);
  }
  return CompletionCelebration.showMany(
    context,
    title: spanish ? 'Premios' : 'Rewards',
    items: [
      for (final pull in pulls)
        (
          name: spanish ? pull.pet.nameEs : pull.pet.nameEn,
          image: Image.asset(
            pull.pet.constructionAsset,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          badge: (side) => GainedBadge(_gained(pull, spanish), side: side),
        ),
      for (final orb in orbs.values)
        (
          name: orb.last.definition.name(spanish),
          image: OrbView(orb.last.definition, tier: orb.last.tier),
          badge: (side) => GainedBadge(
            orb.count == 1 && orb.last.isNew
                ? (spanish ? '¡Nuevo!' : 'New!')
                : '+${orb.count}',
            side: side,
          ),
        ),
    ],
  );
}
