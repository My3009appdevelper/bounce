import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/game_icons.dart';
import '../../../core/formatting/coin_amount.dart';
import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_text.dart';
import '../../factory/catalog/floor_catalog.dart';
import '../../factory/domain/progress.dart';
import '../../gacha/presentation/gacha_machine.dart';
import '../../materials/domain/home_material.dart';
import '../../market/presentation/customer_arrival.dart';
import '../domain/mission.dart';
import 'mission_reward_gain.dart';
import 'new_harvest.dart';

/// El dibujo de la construcción que regala una misión.
String missionBuildingAsset(String id) => 'assets/images/hogar/construcciones/$id.webp';

/// Qué pide la misión, en palabras.
String missionText(Mission mission, FloorDefinition floor, bool spanish) {
  final amount = formatWholeNumber(mission.target);
  // Arriba de la Frutería no todo es fruta.
  final farm = floor.id != 'fruit-shop';
  final one = spanish
      ? (farm ? 'producto' : 'fruta')
      : (farm ? 'product' : 'fruit');
  final many = '${one}s';
  return switch (mission.goal) {
    MissionGoal.fruits =>
      '${spanish ? 'Completa' : 'Complete'} $amount '
          '${mission.target == 1 ? one : many}',
    MissionGoal.sold => '${spanish ? 'Vende' : 'Sell'} $amount $many',
    MissionGoal.balls =>
      spanish ? 'Consigue $amount bolas' : 'Get $amount balls',
    MissionGoal.fruitBalls =>
      spanish
          ? 'Junta $amount bolas en ${farm ? 'un producto' : 'una fruta'}'
          : 'Get $amount balls on one $one',
    MissionGoal.pets =>
      mission.target == 1
          ? (spanish ? 'Consigue 1 mascota' : 'Get a pet')
          : (spanish
                ? 'Consigue $amount mascotas diferentes'
                : 'Get $amount different pets'),
  };
}

/// La misión en pocas palabras, para la placa de arriba.
String _shortText(Mission mission, FloorDefinition floor, bool spanish) {
  final target = formatCompactMoney(mission.target);
  final farm = floor.id != 'fruit-shop';
  return switch (mission.goal) {
    MissionGoal.fruits =>
      '${spanish ? (farm ? 'Productos' : 'Frutas') : (farm ? 'Products' : 'Fruits')} '
          '$target',
    MissionGoal.sold => '${spanish ? 'Vende' : 'Sell'} $target',
    MissionGoal.balls ||
    MissionGoal.fruitBalls => '${spanish ? 'Bolas' : 'Balls'} $target',
    MissionGoal.pets => '${spanish ? 'Mascotas' : 'Pets'} $target',
  };
}

String _progressText(
  Progress progress,
  FloorDefinition floor,
  Mission mission,
) {
  final value = progress.missionValue(floor, mission).clamp(0, mission.target);
  return '${formatCompactMoney(value)}/${formatCompactMoney(mission.target)}';
}

bool _ready(Progress progress, FloorDefinition floor, Mission mission) =>
    progress.missionValue(floor, mission) >= mission.target;

TextStyle _bold(BuildContext context, double size) =>
    (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
      fontSize: size,
      height: 1.15,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Placa "Misiones" y debajo la actual. Al tocarla se abre la lista.
class MissionHudPlaque extends StatelessWidget {
  const MissionHudPlaque({
    required this.progress,
    required this.floor,
    required this.onTap,
    super.key,
  });

  final Progress progress;
  final FloorDefinition floor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final mission = progress.currentMission(floor);
    final ready = mission != null && _ready(progress, floor, mission);
    final style = FactoryHudPlaque.lineStyle(context);

    return Tooltip(
      message: mission == null
          ? (spanish ? 'Misiones' : 'Missions')
          : missionText(mission, floor, spanish),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: FactoryHudPlaque(
          children: [
            Text(
              spanish ? 'Misiones' : 'Missions',
              style: FactoryHudPlaque.titleStyle(context),
            ),
            Text(
              mission == null
                  ? (spanish ? '¡Completas!' : 'All done!')
                  : ready
                  ? (spanish ? '¡Reclama!' : 'Claim!')
                  : _shortText(mission, floor, spanish),
              style: ready
                  ? style.copyWith(color: FactoryPalette.purchaseGlow)
                  : style,
            ),
          ],
        ),
      ),
    );
  }
}

/// Premio de una misión en un emblema redondo, como los de las frutas, con una
/// plaquita abajo.
class _RewardEmblem extends StatelessWidget {
  const _RewardEmblem({
    required this.pictures,
    required this.size,
    required this.circle,
    required this.chip,
    this.label,
  });

  final List<Widget> pictures;
  final Size size, chip;
  final double circle;
  final Widget? label;

  static Widget image(String asset) => Image.asset(
    asset,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );

  static List<Widget> rewardsOf(Mission mission) => [
    if (mission.unlocks case final kind?) image(marketOrderSprite(kind)),
    if (mission.givesGold) image(GoldCoinIcon.asset),
    if (mission.diamonds > 0) image(HomeMaterial.diamante.asset),
    if (mission.building case final id?) image(missionBuildingAsset(id)),
    if (mission.ticket) const TicketIcon(),
  ];

  @override
  Widget build(BuildContext context) {
    // Con varios premios se acomodan encimándose un poco, para que no se
    // achiquen: esquina de cada uno y su tamaño, en partes del círculo.
    final (spots, side) = pictures.length == 2
        ? (const [Offset(.11, .11), Offset(.39, .26)], .50)
        : (
            const [
              Offset(.13, .09),
              Offset(.47, .09),
              Offset(.13, .38),
              Offset(.47, .38),
            ],
            .40,
          );
    final several = pictures.length > 1;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          SizedBox.square(
            dimension: circle,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FruitEmblem(
                  fruit: several ? const SizedBox.shrink() : pictures.single,
                  showCaptionBelowCircle: true,
                ),
                if (several)
                  for (final (index, picture) in pictures.indexed)
                    Positioned(
                      left: circle * spots[index].dx,
                      top: circle * spots[index].dy,
                      width: circle * side,
                      height: circle * side,
                      child: picture,
                    ),
              ],
            ),
          ),
          if (label case final content?)
            Positioned(
              bottom: 0,
              child: WoodPlaqueText(
                type: WoodPlaqueTextType.smallChip,
                dimensions: chip,
                contentInsets: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                child: content,
              ),
            ),
        ],
      ),
    );
  }
}

/// Lo que se ve en el emblema cuando ya se puede cosechar.
const harvestEmblemAsset = GameIcon.bloom;

/// El emblema junto a la misión: el premio de la actual y debajo el avance.
/// Con el piso completo sigue ahí: una palomita, o la canasta si ya se puede
/// cosechar.
class MissionRewardEmblem extends StatelessWidget {
  const MissionRewardEmblem({
    required this.progress,
    required this.floor,
    required this.mission,
    required this.onTap,
    super.key,
  });

  final Progress progress;
  final FloorDefinition floor;

  /// `null` cuando ya se reclamaron todas.
  final Mission? mission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final mission = this.mission;
    final harvest = mission == null && progress.canStartNewHarvest(floor);
    final total = progress.missionsAt(floor).length;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: _RewardEmblem(
        pictures: mission != null
            ? _RewardEmblem.rewardsOf(mission)
            : harvest
            ? [_RewardEmblem.image(harvestEmblemAsset)]
            : const [
                FittedBox(
                  child: GameIcon(GameIcon.check, size: 48),
                ),
              ],
        size: const Size(56, 56),
        circle: 48,
        chip: const Size(56, 21),
        label: mission != null
            ? Text(_progressText(progress, floor, mission))
            : harvest
            ? Text(
                spanish ? '¡Listo!' : 'Ready!',
                style: const TextStyle(color: FactoryPalette.purchaseGlow),
              )
            : Text('$total/$total'),
      ),
    );
  }
}

/// La placa de la misión y su premio, colgadas a la derecha debajo de la barra
/// de arriba, con una pestañita para esconderlas (como la de Home).
class MissionSidePanel extends StatelessWidget {
  const MissionSidePanel({
    required this.progress,
    required this.floor,
    required this.open,
    required this.onToggle,
    required this.onTap,
    super.key,
  });

  final Progress progress;
  final FloorDefinition floor;
  final bool open;
  final VoidCallback onToggle, onTap;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 32,
          child: WoodPlaqueButton(
            key: const ValueKey('missions-tab'),
            tooltip: open
                ? (spanish ? 'Esconder misiones' : 'Hide missions')
                : (spanish ? 'Mostrar misiones' : 'Show missions'),
            onPressed: onToggle,
            size: WoodPlaqueSize.small,
            variant: WoodPlaqueConfig.editorAction,
            child: GameIcon(
              open ? GameIcon.tabRight : GameIcon.tabLeft,
              size: 24,
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.centerRight,
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MissionHudPlaque(
                        key: const ValueKey('mission-sign'),
                        progress: progress,
                        floor: floor,
                        onTap: onTap,
                      ),
                      // El círculo es más angosto que su plaquita: se recorre
                      // para que quede pegado a la misión.
                      Transform.translate(
                        offset: const Offset(-6, 0),
                        child: MissionRewardEmblem(
                          progress: progress,
                          floor: floor,
                          mission: progress.currentMission(floor),
                          onTap: onTap,
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox(height: 56),
        ),
      ],
    );
  }
}

/// Todas las misiones del piso: las cumplidas, la actual (se reclama aquí) y
/// las que siguen, bloqueadas. [progress] se pide cada vez porque la partida
/// puede cambiar con la lista abierta.
Future<void> showMissionsDialog(
  BuildContext context, {
  required Progress Function() progress,
  required FloorDefinition floor,
  required VoidCallback onClaim,
  required VoidCallback onNewHarvest,
}) => showDialog<void>(
  context: context,
  builder: (context) => _MissionsDialog(
    progress: progress,
    floor: floor,
    onClaim: onClaim,
    onNewHarvest: onNewHarvest,
  ),
);

class _MissionsDialog extends StatefulWidget {
  const _MissionsDialog({
    required this.progress,
    required this.floor,
    required this.onClaim,
    required this.onNewHarvest,
  });

  final Progress Function() progress;
  final FloorDefinition floor;
  final VoidCallback onClaim, onNewHarvest;

  @override
  State<_MissionsDialog> createState() => _MissionsDialogState();
}

class _MissionsDialogState extends State<_MissionsDialog> {
  final _current = GlobalKey();
  late final Timer _refresh;

  @override
  void initState() {
    super.initState();
    // El juego sigue corriendo detrás: el avance se actualiza solo.
    _refresh = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => setState(() {}),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent());
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

  void _showCurrent() {
    final row = _current.currentContext;
    if (row != null) Scrollable.ensureVisible(row, alignment: .3);
  }

  void _claim() {
    widget.onClaim();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrent());
  }

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final progress = widget.progress();
    final floor = widget.floor;
    final missions = progress.missionsAt(floor);
    final claimed = progress.missionsClaimed(floor);

    return BounceAlertDialog(
      title: Text(spanish ? 'Misiones' : 'Missions'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (progress.harvests > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${spanish ? 'Florecer' : 'Bloom'} ${progress.harvests} · '
                '${spanish ? 'Bono del piso' : 'Floor bonus'} '
                '${harvestBonusText(progress.harvestMultiplier(floor))}',
                style: _bold(context, 13),
              ),
            ),
          if (progress.canStartNewHarvest(floor))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: WoodPlaqueDialogButton(
                key: const ValueKey('new-harvest'),
                label: spanish ? 'Florecer' : 'Bloom',
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onNewHarvest();
                },
              ),
            ),
          // Dos columnas.
          for (var first = 0; first < missions.length; first += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (final index in [first, first + 1]) ...[
                    if (index != first) const SizedBox(width: 6),
                    Expanded(
                      child: index >= missions.length
                          ? const SizedBox.shrink()
                          : KeyedSubtree(
                              key: index == claimed ? _current : null,
                              child: _MissionCard(
                                key: ValueKey('mission-row-$index'),
                                number: index + 1,
                                progress: progress,
                                floor: floor,
                                mission: missions[index],
                                done: index < claimed,
                                locked: index > claimed,
                                onClaim:
                                    index == claimed &&
                                        _ready(progress, floor, missions[index])
                                    ? _claim
                                    : null,
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Una misión: su estado arriba a la izquierda, el premio arriba a la derecha y
/// debajo qué pide.
class _MissionCard extends StatelessWidget {
  const _MissionCard({
    required this.number,
    required this.progress,
    required this.floor,
    required this.mission,
    required this.done,
    required this.locked,
    required this.onClaim,
    super.key,
  });

  /// La tarjeta toma la proporción de esta placa, sin estirarla.
  static const _plaque = WoodPlaqueVariant.landscape1280x512;

  final int number;
  final Progress progress;
  final FloorDefinition floor;
  final Mission mission;
  final bool done, locked;

  /// Solo en la misión actual cuando ya está cumplida.
  final VoidCallback? onClaim;

  Widget? get _rewardLabel {
    if (mission.givesGold) {
      return Text(formatCoins(progress.missionGold(floor, mission)));
    }
    if (mission.diamonds > 0) return Text('×${mission.diamonds}');
    if (mission.building != null) return const Text('+1');
    return mission.ticket ? const Text('+1') : null;
  }

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final style = _bold(context, 11);
    // Cumplida y bloqueada se dicen solo con el icono.
    final status = done || locked
        ? null
        : onClaim != null
        ? (spanish ? '¡Reclamar!' : 'Claim!')
        : _progressText(progress, floor, mission);

    return Semantics(
      button: onClaim != null,
      enabled: !locked && !done,
      child: Opacity(
        opacity: locked || done ? .5 : 1,
        child: InkWell(
          onTap: onClaim == null
              ? null
              : () {
                  showMissionGain(context, progress, floor, mission);
                  onClaim!();
                },
          child: LayoutBuilder(
            builder: (context, space) {
              final width = space.maxWidth;
              final height = width * _plaque.pixelHeight / _plaque.pixelWidth;
              // Con una placa alta el texto va debajo del premio; con una
              // baja no cabe ahí y va a su izquierda.
              final textBelow = height - width * .16 - 50 >= 40;
              final icon = done
                  ? GameIcon(GameIcon.check, size: textBelow ? 22 : 18)
                  : locked
                  ? GameIcon(GameIcon.lock, size: textBelow ? 22 : 18)
                  : Icon(
                      Icons.flag_rounded,
                      color: FactoryPalette.plaqueText,
                      size: textBelow ? 18 : 14,
                    );
              final title = Text(
                '$number. ${missionText(mission, floor, spanish)}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: style,
              );
              final statusLabel = status == null
                  ? null
                  : Text(
                      status,
                      style: onClaim != null
                          ? style.copyWith(color: FactoryPalette.purchaseGlow)
                          : style,
                    );
              final reward = _RewardEmblem(
                pictures: _RewardEmblem.rewardsOf(mission),
                size: const Size(52, 48),
                circle: 42,
                chip: const Size(52, 19),
                label: _rewardLabel,
              );
              // Se encoge si no cabe, en vez de cortarse.
              Widget fitted(List<Widget> children) => LayoutBuilder(
                builder: (context, box) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: children,
                    ),
                  ),
                ),
              );

              return SizedBox(
                width: width,
                height: height,
                child: Stack(
                  children: [
                    WoodPlaque(
                      size: WoodPlaqueSize.large,
                      variant: _plaque,
                      dimensions: Size(width, height),
                      contentInsets: EdgeInsets.zero,
                      fitChild: false,
                      child: const SizedBox.expand(),
                    ),
                    if (textBelow) ...[
                      Positioned(
                        left: width * .13,
                        top: width * .13,
                        child: icon,
                      ),
                      Positioned(
                        right: width * .07,
                        top: width * .07,
                        child: reward,
                      ),
                      Positioned(
                        left: width * .11,
                        right: width * .11,
                        top: width * .07 + 50,
                        bottom: width * .09,
                        child: fitted([
                          title,
                          const SizedBox(height: 2),
                          ?statusLabel,
                        ]),
                      ),
                    ] else ...[
                      Positioned(
                        right: width * .05,
                        top: (height - 48) / 2,
                        child: reward,
                      ),
                      Positioned(
                        left: width * .08,
                        right: width * .05 + 54,
                        top: height * .15,
                        bottom: height * .15,
                        child: fitted([
                          Row(
                            children: [
                              icon,
                              const SizedBox(width: 3),
                              ?statusLabel,
                            ],
                          ),
                          const SizedBox(height: 2),
                          title,
                        ]),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
