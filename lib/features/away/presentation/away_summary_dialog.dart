import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/formatting/coin_amount.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../factory/domain/progress.dart';
import '../../market/presentation/customer_arrival.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../scenarios/scenario_catalog.dart';
import '../domain/away_clock.dart';
import '../domain/away_progress.dart';

/// Si hay algo que contar en el letrero.
bool awayReportHasNews(AwayReport report) =>
    report.gold > BigInt.zero ||
    report.customers > 0 ||
    report.fruitSold > 0 ||
    report.completedArtIds.isNotEmpty ||
    report.petLevels.isNotEmpty ||
    report.unlockedPetIds.isNotEmpty ||
    report.builtAssetIds.isNotEmpty;

String _duration(Duration time) {
  final hours = time.inHours;
  final minutes = time.inMinutes % 60;
  if (hours == 0) return '$minutes min';
  return minutes == 0 ? '$hours h' : '$hours h $minutes min';
}

const _spacing = 8.0;

/// Tamaño máximo de cada emblema; caben tres por fila.
const _emblemSize = 104.0;

/// Alto del nombre sobre el emblema (dos líneas).
const _nameHeight = 30.0;

/// "Mientras no estabas": cada cosa que cambió con su nombre y su dibujo en un
/// emblema de madera, separada en ganancias, mascotas y construcciones.
Future<void> showAwaySummary(
  BuildContext context,
  AwayReport report,
  Progress progress,
) {
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  String text(String en, String es) => spanish ? es : en;

  Widget fruit(PixelArt art) =>
      PixelPicture(art, (pigment) => art.requirements[pigment]!);

  final earnings = <_AwayEmblem>[
    if (report.gold > BigInt.zero)
      _AwayEmblem(
        key: const ValueKey('away-gold'),
        name: text('Gold', 'Oro'),
        label: formatCoins(report.gold),
        picture: _sprite(GoldCoinIcon.asset),
      ),
    if (report.customers > 0)
      _AwayEmblem(
        key: const ValueKey('away-customers'),
        name: text('Customers', 'Clientes'),
        label: formatCompactMoney(report.customers),
        picture: _sprite(marketOrderSprite(MarketOrderKind.retail)),
      ),
    if (report.fruitSold > 0)
      _AwayEmblem(
        key: const ValueKey('away-fruit'),
        name: text('Products', 'Productos'),
        label: formatCompactMoney(report.fruitSold),
        // La fruta más avanzada que ya se vendía antes de irse.
        picture: fruit(
          progress.artworks.lastWhere(
            (art) =>
                progress.isArtworkComplete(art) &&
                !report.completedArtIds.contains(art.id),
            orElse: () => progress.artworks.first,
          ),
        ),
      ),
    for (final id in report.completedArtIds)
      if (progress.catalog.byId[id] case final art?)
        _AwayEmblem(
          key: ValueKey('away-new-fruit-$id'),
          name: spanish ? art.title : art.englishTitle,
          label: text('New!', '¡Nueva!'),
          picture: fruit(art),
        ),
  ];
  final pets = <_AwayEmblem>[
    for (final pet in homePets)
      if (report.unlockedPetIds.contains(pet.id) ||
          report.petLevels.containsKey(pet.id))
        _AwayEmblem(
          key: ValueKey('away-pet-${pet.id}'),
          name: spanish ? pet.nameEs : pet.nameEn,
          label: report.unlockedPetIds.contains(pet.id)
              ? text('New!', '¡Nueva!')
              : '+${report.petLevels[pet.id]} ${text('lv', 'nv')}',
          picture: _sprite(pet.constructionAsset),
        ),
  ];
  final constructions = <_AwayEmblem>[
    for (final id in report.builtAssetIds)
      if (scenarioAssetById(id) case final asset?)
        if (asset.path case final path?)
          _AwayEmblem(
            key: ValueKey('away-construction-$id'),
            name: asset.name(spanish),
            label: text('Done!', '¡Lista!'),
            picture: _sprite(path),
          ),
  ];
  final sections = [
    (text('Earnings', 'Ganancias'), earnings),
    (text('Pets', 'Mascotas'), pets),
    (text('Constructions', 'Construcciones'), constructions),
  ];
  final capped = report.away > AwayBalance.cap;

  return showDialog<void>(
    context: context,
    builder: (context) => BounceAlertDialog(
      title: Text(text('While you were away', 'Mientras no estabas')),
      scrollable: true,
      content: LayoutBuilder(
        builder: (context, space) {
          final size = math.min(
            _emblemSize,
            (space.maxWidth - _spacing * 2) / 3,
          );
          final theme = Theme.of(context).textTheme;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                capped
                    ? text(
                        'Away ${_duration(report.away)} (counts up to 8 h)',
                        'Fuera ${_duration(report.away)} (cuenta hasta 8 h)',
                      )
                    : text(
                        'Away ${_duration(report.away)}',
                        'Fuera ${_duration(report.away)}',
                      ),
                textAlign: TextAlign.center,
                style: theme.bodyMedium,
              ),
              for (final (title, emblems) in sections)
                if (emblems.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.titleMedium?.copyWith(
                      color: FactoryPalette.plaqueText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: _spacing,
                    runSpacing: _spacing,
                    children: [
                      for (final emblem in emblems)
                        SizedBox(width: size, child: emblem),
                    ],
                  ),
                ],
            ],
          );
        },
      ),
    ),
  );
}

Widget _sprite(String asset) =>
    Image.asset(asset, fit: BoxFit.contain, filterQuality: FilterQuality.none);

/// Nombre arriba y emblema redondo de madera, igual al de las frutas, con su
/// dato abajo.
class _AwayEmblem extends StatelessWidget {
  const _AwayEmblem({
    required this.name,
    required this.label,
    required this.picture,
    super.key,
  });

  final String name;
  final String label;
  final Widget picture;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: _nameHeight,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: FactoryPalette.plaqueText,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
        ),
      ),
      const SizedBox(height: 2),
      AspectRatio(
        aspectRatio: 1,
        child: FruitEmblem(
          fruit: picture,
          plaque: Text(label),
          showCaptionBelowCircle: true,
        ),
      ),
    ],
  );
}
