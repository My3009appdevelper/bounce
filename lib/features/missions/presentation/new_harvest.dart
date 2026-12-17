import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../home/presentation/home_bounces.dart';
import '../../../core/formatting/coin_amount.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/stat_plaque.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../factory/domain/progress.dart';
import '../../floors/game_floor_catalog.dart';
import '../../gacha/presentation/gacha_machine.dart';
import '../../gacha/presentation/pet_stat_plaques.dart';
import '../../market/presentation/customer_arrival.dart';
import '../../materials/domain/home_material.dart';
import '../../pets/catalog/pet_catalog.dart';

/// Un bono escrito: x3, x4.5, x9…
String harvestBonusText(double multiplier) =>
    'x${multiplier == multiplier.roundToDouble() ? multiplier.toInt() : multiplier}';

/// Pregunta antes de reiniciar la fábrica: no se puede deshacer. Se cierra sin
/// cosechar con el tache. Casi todo se dice con dibujos.
Future<bool> confirmNewHarvest(BuildContext context, Progress progress) async {
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  final next = progress.harvests + 1;
  final floors = progress.catalog.floors;
  final opened = floors
      .where((floor) => floor.requiredHarvests == next)
      .firstOrNull;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => BounceAlertDialog(
      title: Text(spanish ? 'Florecer' : 'Bloom'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (opened != null) ...[
            _Label(spanish ? 'Se desbloquea' : 'Unlocks'),
            SizedBox.square(
              dimension: 112,
              child: FruitEmblem(
                key: const ValueKey('harvest-unlocks'),
                fruit: _sprite(
                  gameFloorById(opened.id).previewAsset,
                  opened.name(spanish),
                ),
                showBottomWood: false,
                showChip: false,
              ),
            ),
            _Label(opened.name(spanish)),
            const SizedBox(height: 10),
          ],
          _Label(spanish ? 'Bono' : 'Bonus'),
          // Los pisos que ya estaban abiertos, con el bono que tendrán.
          _SpriteRow([
            for (final floor in floors)
              if (floor.requiredHarvests < next)
                SizedBox.square(
                  dimension: 64,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: _sprite(
                          gameFloorById(floor.id).previewAsset,
                          floor.name(spanish),
                        ),
                      ),
                      Positioned(
                        right: -18,
                        top: -8,
                        child: GainedBadge(
                          harvestBonusText(
                            progress.harvestMultiplier(floor, count: next),
                          ),
                          side: 44,
                        ),
                      ),
                    ],
                  ),
                ),
          ]),
          const SizedBox(height: 10),
          _Label(spanish ? 'Se reinicia' : 'Restarts'),
          _SpriteRow([
            _icon(GoldCoinIcon.asset, spanish ? 'Oro' : 'Gold'),
            _icon(campaignArtwork.first.asset!, spanish ? 'Frutas' : 'Fruits'),
            _icon(
              marketOrderSprite(MarketOrderKind.retail),
              spanish ? 'Clientes' : 'Customers',
            ),
            _icon(
              marketOrderSprite(MarketOrderKind.truck),
              spanish ? 'Vehículos' : 'Vehicles',
            ),
          ]),
          const SizedBox(height: 10),
          _Label(spanish ? 'Se queda' : 'You keep'),
          _SpriteRow([
            Tooltip(
              message: spanish ? 'Bolas especiales' : 'Special balls',
              child: SizedBox.square(
                dimension: 40,
                child: SpecialArtworkBall(campaignArtwork.first),
              ),
            ),
            _icon(
              whiteHamster.constructionAsset,
              spanish ? 'Mascotas' : 'Pets',
            ),
            _icon(
              'assets/images/hogar/construcciones/refugio_palitos.webp',
              spanish ? 'Construcciones' : 'Constructions',
            ),
            _icon(
              HomeMaterial.diamante.asset,
              spanish ? 'Diamantes' : 'Diamonds',
            ),
            _icon(GachaArt.ticket, spanish ? 'Boletos' : 'Tickets'),
          ]),
        ],
      ),
      actions: [
        WoodPlaqueDialogButton(
          key: const ValueKey('confirm-new-harvest'),
          label: spanish ? 'Florecer' : 'Bloom',
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Widget _sprite(String asset, String name) => Image.asset(
  asset,
  fit: BoxFit.contain,
  filterQuality: FilterQuality.none,
  semanticLabel: name,
);

/// Un dibujo chico con su nombre al mantenerlo presionado.
Widget _icon(String asset, String name) => Tooltip(
  message: name,
  child: SizedBox.square(dimension: 40, child: _sprite(asset, name)),
);

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: FactoryPalette.plaqueText,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _SpriteRow extends StatelessWidget {
  const _SpriteRow(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 18,
    runSpacing: 8,
    children: children,
  );
}

Future<void> showNewHarvest(BuildContext context, Progress progress) {
  final harvest = progress.harvests;
  final spanish = Localizations.localeOf(context).languageCode == 'es';
  return CompletionCelebration.show(
    context,
    name: '${spanish ? 'Florecer' : 'Bloom'} $harvest',
    image: Image.asset(
      GameIcon.bloom,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    ),
    details: StatPlaqueRow([
      FruitDetailStat.image(
        GameIcon.percent,
        spanish ? 'Bono' : 'Bonus',
        // El del primer piso, que es el mayor.
        harvestBonusText(
          progress.harvestMultiplier(progress.catalog.floors.first),
        ),
        color: FactoryPalette.plaqueText,
      ),
    ]),
  );
}
