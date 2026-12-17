import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/artwork/pixel_art.dart';
import '../../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../../shared/artwork/artwork_panel.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../../shared/widgets/emblems/fruit_emblem.dart';
import '../../../shared/widgets/emblems/pet_emblem.dart';
import '../../../shared/widgets/factory_chrome.dart';
import '../../../shared/widgets/stat_plaque.dart';
import '../../../shared/widgets/wood_plaque.dart';
import '../../../shared/widgets/wood_plaque_config.dart';
import '../../../shared/widgets/wood_plaque_text.dart';
import '../../floors/game_floor_catalog.dart';
import '../../gacha/domain/gacha.dart';
import '../../home/domain/home_simulation.dart';
import '../../home/presentation/home_bounces.dart';
import '../../home/presentation/home_pet_strip.dart';
import '../../pets/catalog/pet_catalog.dart';
import '../../scenarios/scenario_camera_viewport.dart';
import '../data/rebote_progress.dart';
import '../data/rebote_scenario_repository.dart';
import '../domain/rebote_run.dart';
import '../domain/rebote_scenario.dart';
import '../game/rebote_art.dart';
import '../game/rebote_game.dart';

const _diamond = 'assets/images/materiales/diamante.webp';
const _ring = 'assets/images/bolas/aro-bola-especial.webp';

const _heart = 'assets/images/materiales/corazon.webp';

/// Todos los emblemas de la pestaña miden lo mismo que los de Home.
const _emblem = HomePetStrip.emblemSize;

/// Pestaña Rebote: preparo mi corrida (compañera y mejoras) y defiendo el
/// edificio oleada tras oleada.
class ReboteScreen extends StatefulWidget {
  const ReboteScreen({
    super.key,
    required this.simulation,
    required this.active,
    this.progress,
    this.random,
    this.scenario,
    this.menuButton,
  });

  /// Mi casa: de ahí salen mis bolas especiales y mis mascotas.
  final HomeSimulation simulation;

  /// Falso al salir de la pestaña: la corrida se congela hasta volver.
  final bool active;

  /// Para probar un escenario desde el editor; sin él, se usa el del juego.
  final ReboteScenario? scenario;
  final ReboteProgress? progress;
  final math.Random? random;

  /// El botón del menú del juego, arriba a la izquierda.
  final Widget? menuButton;

  @override
  State<ReboteScreen> createState() => _ReboteScreenState();
}

class _ReboteScreenState extends State<ReboteScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late final ReboteProgress _progress = widget.progress ?? ReboteProgress(null);
  ReboteGame? _game;
  final _scenarios = ReboteScenarioRepository();
  late ReboteScenario _scenario = widget.scenario ?? ReboteScenario.classic();
  bool _loaded = false;
  bool _rewarded = false;
  bool _newBest = false;

  /// La cámara de Home: zoom con dos dedos y arrastre, sin salirse.
  ScenarioCameraController? _camera;
  int _cameraLevel = 0;
  Size _viewport = Size.zero;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String english, String spanish) => _spanish ? spanish : english;

  /// Mis bolas especiales, de la de más nivel a la de menos.
  List<ReboteFruit> get _owned {
    final balls = widget.simulation.availableBalls()
      ..removeWhere((ball) => ball.art == null)
      ..sort((a, b) => b.level.compareTo(a.level));
    return [
      for (final ball in balls)
        ReboteFruit(ball.art!, ball.level, _blockOf(ball.art!)),
    ];
  }

  ReboteBlock _blockOf(PixelArt art) {
    for (final floor in gameFloorDefinitions) {
      if (floor.specialBallArtIds.contains(art.id)) {
        return ReboteBlock.of(floor.id);
      }
    }
    return ReboteBlock.fruitShop;
  }

  /// Los pisos de los que tengo bolas.
  List<ReboteBlock> get _blocks {
    final fruits = _fruits;
    return [
      for (final block in ReboteBlock.values)
        if (fruits.any((fruit) => fruit.block == block)) block,
    ];
  }

  /// El piso cuyas cartas estoy viendo en el menú.
  ReboteBlock? _floor;

  String _floorName(ReboteBlock block) =>
      gameFloorById(block.floorId).name(_spanish);

  /// Las que entran a la corrida: solas, las mejores. Sin ninguna bola
  /// especial todavía, se juega con las tres primeras frutas sin ventaja.
  List<ReboteFruit> get _fruits {
    final mine = _owned.take(ReboteRun.maxChosen).toList();
    if (mine.isNotEmpty) return mine;
    return [
      for (final art
          in widget.simulation.progress.catalog.floors.first.products.take(3))
        ReboteFruit(art, 0),
    ];
  }

  List<PetDefinition> get _pets => [
    for (final pet in homePets)
      if (widget.simulation.isUnlocked(pet)) pet,
  ];

  ReboteCompanion? get _companion {
    final pets = _pets;
    if (pets.isEmpty) return null;
    final pet = pets.firstWhere(
      (pet) => pet.id == _progress.companionId,
      orElse: () => pets.first,
    );
    return ReboteCompanion(
      pet,
      pet.levelAt(widget.simulation.constructionFor(pet).value),
    );
  }

  @override
  void initState() {
    super.initState();
    widget.simulation.unlockedPets.addListener(_refresh);
    unawaited(_load());
    unawaited(_loadScenario());
  }

  Future<void> _loadScenario() async {
    if (widget.scenario != null) return;
    final scenario = await _scenarios.load();
    if (mounted) setState(() => _scenario = scenario);
  }

  Future<void> _load() async {
    await _progress.load();
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void didUpdateWidget(ReboteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _game?.paused = !widget.active;
    // Al volver a la pestaña puede haber cambios del editor.
    if (widget.active && !oldWidget.active) unawaited(_loadScenario());
  }

  @override
  void dispose() {
    widget.simulation.unlockedPets.removeListener(_refresh);
    _camera?.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _start() {
    final run = ReboteRun(
      fruits: _fruits,
      upgrades: _progress.upgrades,
      companion: _companion,
      scenario: _scenario,
      random: widget.random,
    );
    setState(() {
      // La corrida nueva vuelve a encuadrar.
      _viewport = Size.zero;
      _rewarded = false;
      _game = ReboteGame(run: run, onPhaseChanged: _phaseChanged)
        ..paused = !widget.active;
    });
  }

  void _phaseChanged() {
    final run = _game?.run;
    if (!mounted || run == null) return;
    if (run.phase == RebotePhase.over && !_rewarded) {
      _rewarded = true;
      _newBest = run.cleared > _progress.best;
      unawaited(_progress.finishRun(reward: run.reward, cleared: run.cleared));
    }
    _game?.selected = null;
    setState(() {});
  }

  void _tap(Offset point) {
    final game = _game!, run = game.run;
    if (run.phase != RebotePhase.preparing) return;
    ReboteBall? tapped, chosen;
    for (final ball in run.roster) {
      if (ball.id == game.selected) chosen = ball;
    }
    for (final ball in run.balls) {
      if ((Offset(ball.x, ball.y) - point).distance < run.radiusOf(ball) + 11) {
        tapped ??= ball;
      }
    }
    var zone = -1;
    for (final (index, spot) in run.zones.indexed) {
      if (spot.contains(point.dx, point.dy)) zone = index;
    }
    // Con bolas esperando en la barra, tocar un marco pone la primera.
    if (chosen == null && zone >= 0) {
      final waiting = run.roster.where((ball) => ball.zone < 0);
      if (waiting.isNotEmpty && run.move(waiting.first.id, zone)) {
        setState(() {});
        return;
      }
    }
    // Tocar una bola la elige; tocar otra zona la lleva ahí.
    var full = -1;
    setState(() {
      if (tapped != null &&
          tapped != chosen &&
          (chosen == null || tapped.zone == chosen.zone)) {
        game.selected = tapped.id;
      } else if (chosen != null && zone >= 0) {
        if (run.move(chosen.id, zone)) {
          game.selected = null;
        } else {
          full = zone;
        }
      } else {
        game.selected = null;
        if (chosen == null) full = zone;
      }
    });
    if (full >= 0) unawaited(_frameShop(full));
  }

  void _startWave() => setState(() {
    _game!.selected = null;
    _game!.run.startWave();
  });

  void _faster() => setState(() => _game!.speed = _game!.speed % 3 + 1);

  /// Congela el juego mientras hay un diálogo abierto.
  Future<T?> _holding<T>(Future<T?> Function() dialog) async {
    final game = _game!;
    game
      ..hold = true
      ..paused = true;
    final result = await dialog();
    game
      ..hold = false
      ..paused = !widget.active;
    return result;
  }

  void _auto() => setState(() => _game!.auto = !_game!.auto);

  /// Tocar una bola de la barra: si está en un marco, regresa; si está afuera,
  /// la elijo para tocar después su marco.
  void _pick(ReboteBall ball) {
    final game = _game!, run = game.run;
    if (run.phase != RebotePhase.preparing) return;
    setState(() {
      if (run.bench(ball.id)) {
        game.selected = null;
      } else {
        game.selected = game.selected == ball.id ? null : ball.id;
      }
    });
  }

  /// Saca todas las bolas de los marcos.
  void _returnAll() {
    final game = _game!;
    setState(() {
      for (final ball in [...game.run.balls]) {
        game.run.bench(ball.id);
      }
      game.selected = null;
    });
  }

  /// Mete las bolas que esperan, las mejores primero.
  void _fillAll() {
    final game = _game!;
    setState(() {
      game.run.fill();
      game.selected = null;
    });
  }

  /// Comprar un lugar más en un marco, solo para esta partida.
  Future<void> _frameShop(int zone) {
    final run = _game!.run;
    final capacity = run.capacityOf(zone);
    final maxed = capacity >= ReboteRun.maxPerZone;
    final ready = run.canWiden(zone);
    return _holding(
      () => showDialog<void>(
        context: context,
        builder: (context) => BounceDialog(
          maxWidth: 300,
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    BounceDialogTitle(child: Text(_text('Frame', 'Marco'))),
                    Opacity(
                      opacity: ready || maxed ? 1 : .65,
                      child: _option(
                        key: const ValueKey('rebote-widen'),
                        title: maxed
                            ? _text('Full size', 'Al máximo')
                            : _text('One more spot', 'Un lugar más'),
                        art: Stack(
                          alignment: Alignment.center,
                          children: [
                            Image.asset(
                              _ring,
                              filterQuality: FilterQuality.medium,
                            ),
                            const Icon(
                              Icons.crop_square_rounded,
                              color: FactoryPalette.plaqueText,
                              size: 20,
                            ),
                          ],
                        ),
                        onTap: ready
                            ? () {
                                setState(() => run.widen(zone));
                                Navigator.pop(context);
                              }
                            : null,
                        children: [
                          _label(
                            maxed
                                ? _text(
                                    '$capacity balls fit.',
                                    'Caben $capacity bolas.',
                                  )
                                : _text(
                                    'From $capacity to ${capacity + 1}.',
                                    'De $capacity a ${capacity + 1} bolas.',
                                  ),
                            size: 11,
                          ),
                          if (!maxed) _diamonds('${run.frameCost}', size: 12),
                        ],
                      ),
                    ),
                    _label(
                      _text(
                        'Only this run. You have ${run.reward}.',
                        'Solo esta partida. Llevas ${run.reward}.',
                      ),
                      size: 11,
                    ),
                  ],
                ),
              ),
              BounceDialogCloseButton(
                tooltip: _text('Close', 'Cerrar'),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _quit() async {
    final confirmed = await _holding(
      () => showDialog<bool>(
        context: context,
        builder: (dialogContext) => BounceAlertDialog(
          maxWidth: 380,
          title: Text(
            _text('End the run?', '¿Terminar la corrida?'),
            textAlign: TextAlign.center,
          ),
          content: Text(
            _text(
              'You keep the diamonds you earned.',
              'Te quedas con los diamantes que ganaste.',
            ),
            textAlign: TextAlign.center,
          ),
          actions: [
            WoodPlaqueDialogButton(
              label: _text('Keep playing', 'Seguir'),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            WoodPlaqueDialogButton(
              label: _text('End', 'Terminar'),
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || _game == null) return;
    _game!.run.giveUp();
    _phaseChanged();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FactoryGrass(
      child: SafeArea(
        bottom: false,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : _game == null
            ? Stack(
                fit: StackFit.expand,
                children: [
                  _menu(),
                  // El menú del juego; durante la partida no, para no taparla.
                  if (widget.menuButton case final button?)
                    Positioned(top: 18, left: 4, child: button),
                ],
              )
            : _run(_game!),
      ),
    );
  }

  /// Texto del juego sobre madera.
  TextStyle _ink([double size = 13, Color? color]) => TextStyle(
    color: color ?? FactoryPalette.plaqueText,
    fontWeight: FontWeight.w800,
    fontSize: size,
    height: 1.2,
  );

  Widget _label(
    String label, {
    double size = 13,
    Color? color,
    TextAlign align = TextAlign.center,
  }) => Text(label, textAlign: align, style: _ink(size, color));

  /// La placa de la barra de arriba del juego, para un dato corto.
  Widget _stat(Widget child) => WoodPlaque(
    size: WoodPlaqueSize.medium,
    variant: WoodPlaqueConfig.buildingHeader,
    child: child,
  );

  /// La placa de los avisos del juego.
  Widget _message(Widget child) => WoodPlaque(
    size: WoodPlaqueSize.mega,
    variant: WoodPlaqueConfig.snackbar,
    child: child,
  );

  Widget _diamonds(String amount, {double size = 14}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        _diamond,
        width: size + 4,
        height: size + 4,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: 4),
      _label(amount, size: size),
    ],
  );

  Widget _heartImage([double? size]) => Image.asset(
    _heart,
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );

  static const _shadows = [
    Shadow(
      color: FactoryPalette.woodShadow,
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  /// Título suelto, igual que los de Amigos y Comunidad.
  Widget _heading(String title) => Text(
    title,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.titleLarge?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w900,
      shadows: _shadows,
    ),
  );

  Widget _note(String note) => Text(
    note,
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w700,
      shadows: _shadows,
    ),
  );

  Widget _section(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: children,
    ),
  );

  /// Todo va centrado; lo que sobre de alto se reparte parejo. ¡Jugar! queda
  /// siempre a la mano.
  Widget _menu() => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, space) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: space.maxWidth,
                minHeight: space.maxHeight,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _preparation(),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: WoodPlaqueDialogButton(
          label: _text('Play', '¡Jugar!'),
          icon: Icons.shield_rounded,
          onPressed: _start,
        ),
      ),
    ],
  );

  List<Widget> _preparation() {
    final companion = _companion;
    final blocks = _blocks;
    final floor = blocks.contains(_floor) ? _floor! : blocks.first;
    return [
      _section([
        WoodPlaqueText(
          type: WoodPlaqueTextType.primaryTitle,
          text: _text('Defend your building', 'Defiende tu edificio'),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            _stat(
              _label(
                '${_text('Best wave', 'Mejor oleada')}: ${_progress.best}',
              ),
            ),
            _stat(_diamonds('${_progress.diamonds}')),
          ],
        ),
      ]),
      _section([
        _heading(_text('Your pet', 'Tu mascota')),
        if (companion != null)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [for (final pet in _pets) _petChoice(pet, companion.pet)],
          ),
        // La placa se cambia en `WoodPlaqueConfig.rebotePetAdvantage`.
        WoodPlaque(
          size: WoodPlaqueSize.mega,
          variant: WoodPlaqueConfig.rebotePetAdvantage,
          dimensions: const Size(320, 64),
          child: _label(
            companion == null
                ? _text(
                    'Get a pet to bring a companion.',
                    'Consigue una mascota para llevar compañera.',
                  )
                : _advantage(companion),
          ),
        ),
      ]),
      _section([
        _heading(_text('Permanent upgrades', 'Mejoras permanentes')),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final upgrade in ReboteUpgrade.values)
                _upgradeEmblem(upgrade),
            ],
          ),
        ),
      ]),
      _section([
        _heading(_text('Floor cards', 'Cartas de piso')),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 12,
          children: [for (final block in blocks) _floorChoice(block, floor)],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final slot in ReboteSlot.values) _slotEmblem(floor, slot),
            ],
          ),
        ),
      ]),
    ];
  }

  Widget _floorChoice(ReboteBlock block, ReboteBlock chosen) => GestureDetector(
    key: ValueKey('rebote-floor-${block.name}'),
    onTap: () => setState(() => _floor = block),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: block == chosen
            ? const [
                BoxShadow(color: FactoryPalette.purchaseGlow, spreadRadius: 3),
              ]
            : const [],
      ),
      child: WoodPlaqueText(
        type: WoodPlaqueTextType.smallChip,
        text: _floorName(block),
      ),
    ),
  );

  Widget _slotEmblem(ReboteBlock block, ReboteSlot slot) {
    final kind = block.kindOf(slot);
    final level = _progress.cardLevel(block, slot);
    final maxed = level >= ReboteCardStats.maxLevel;
    final badge = FruitEmblem.badgeSizeFor(const Size.square(_emblem));
    return GestureDetector(
      key: ValueKey('rebote-slot-${slot.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _slotDialog(block, slot),
      child: Opacity(
        opacity: maxed || _progress.canBuyCard(block, slot) ? 1 : .65,
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              SizedBox.square(
                dimension: _emblem,
                child: FruitEmblem(
                  fruit: FittedBox(
                    child: Icon(
                      _kindIcon(kind),
                      color: _rarityColor(slot.rarity),
                    ),
                  ),
                  showCaptionBelowCircle: true,
                  chip: WoodPlaqueText(
                    type: WoodPlaqueTextType.smallChip,
                    text: 'Lv. $level',
                    dimensions: badge,
                    contentInsets: FruitEmblem.plaqueInsetsFor(badge),
                  ),
                  plaque: maxed
                      ? Text(_text('Max', 'Máx'))
                      : _diamonds(
                          '${ReboteProgress.cardCost(slot, level)}',
                          size: 9,
                        ),
                ),
              ),
              WoodPlaqueText(
                type: WoodPlaqueTextType.smallChip,
                text: _kindName(kind),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Qué hace la carta, qué gana al 5 y al 10, y subirla de nivel.
  Future<void> _slotDialog(ReboteBlock block, ReboteSlot slot) {
    final kind = block.kindOf(slot);
    return showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, redraw) {
          final level = _progress.cardLevel(block, slot);
          final maxed = level >= ReboteCardStats.maxLevel;
          Widget milestone(int at, String text) => _label(
            '${_text('Level', 'Nivel')} $at: $text',
            size: 11,
            color: level >= at
                ? FactoryPalette.purchaseGlow
                : FactoryPalette.plaqueMuted,
          );
          return BounceDialog(
            maxWidth: 360,
            padding: EdgeInsets.zero,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        BounceDialogTitle(child: Text(_kindName(kind))),
                        _label(
                          '${_rarityName(slot.rarity)} · ${_floorName(block)}',
                          color: _rarityColor(slot.rarity),
                        ),
                        StatPlaqueRow([
                          _trait(
                            Icons.star_rounded,
                            _text('Level', 'Nivel'),
                            '$level/${ReboteCardStats.maxLevel}',
                          ),
                          _trait(
                            _kindIcon(kind),
                            _text('Power', 'Fuerza'),
                            _kindValue(kind, level, 1),
                          ),
                        ]),
                        _label(_effect(kind, level)),
                        milestone(
                          ReboteCardStats.favoredAt,
                          _text(
                            'shows up more and you start with it.',
                            'sale más y empiezas con ella.',
                          ),
                        ),
                        milestone(ReboteCardStats.maxLevel, _evolution(kind)),
                        if (!maxed) ...[
                          _diamonds(
                            '${ReboteProgress.cardCost(slot, level)}'
                            ' / ${_progress.diamonds}',
                          ),
                          WoodPlaqueDialogButton(
                            key: const ValueKey('rebote-slot-buy'),
                            label: _text('Upgrade', 'Mejorar'),
                            onPressed: _progress.canBuyCard(block, slot)
                                ? () {
                                    unawaited(_progress.buyCard(block, slot));
                                    redraw(() {});
                                    setState(() {});
                                  }
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                BounceDialogCloseButton(
                  tooltip: _text('Close', 'Cerrar'),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _kindName(ReboteCardKind kind) => switch (kind) {
    ReboteCardKind.newBall => _text('New ball', 'Nueva bola'),
    ReboteCardKind.levelUp => _text('+2 levels', '+2 niveles'),
    ReboteCardKind.fury => _text('Fury', 'Furia'),
    ReboteCardKind.heart => _text('Heart', 'Corazón'),
    ReboteCardKind.turbo => 'Turbo',
    ReboteCardKind.big => _text('Big', 'Bolota'),
    ReboteCardKind.ice => _text('Ice', 'Hielo'),
    ReboteCardKind.fire => _text('Fire', 'Fuego'),
    ReboteCardKind.twin => _text('Twin', 'Gemela'),
    ReboteCardKind.frost => _text('Frost', 'Escarcha'),
    ReboteCardKind.poison => _text('Poison', 'Veneno'),
  };

  IconData _kindIcon(ReboteCardKind kind) => switch (kind) {
    ReboteCardKind.newBall => Icons.add_circle_rounded,
    ReboteCardKind.levelUp => Icons.upgrade_rounded,
    ReboteCardKind.fury => Icons.whatshot_rounded,
    ReboteCardKind.heart => Icons.favorite_rounded,
    ReboteCardKind.turbo => Icons.speed_rounded,
    ReboteCardKind.big => Icons.zoom_out_map_rounded,
    ReboteCardKind.ice => Icons.ac_unit_rounded,
    ReboteCardKind.fire => Icons.local_fire_department_rounded,
    ReboteCardKind.twin => Icons.control_point_duplicate_rounded,
    ReboteCardKind.frost => Icons.severe_cold_rounded,
    ReboteCardKind.poison => Icons.science_rounded,
  };

  String _rarityName(ReboteRarity rarity) => switch (rarity) {
    ReboteRarity.common => _text('Common', 'Común'),
    ReboteRarity.uncommon => _text('Uncommon', 'Poco común'),
    ReboteRarity.rare => _text('Rare', 'Rara'),
    ReboteRarity.epic => _text('Epic', 'Épica'),
    ReboteRarity.legendary => _text('Legendary', 'Legendaria'),
  };

  Color _rarityColor(ReboteRarity rarity) => switch (rarity) {
    ReboteRarity.common => FactoryPalette.plaqueText,
    ReboteRarity.uncommon => const Color(0xFF8BE06A),
    ReboteRarity.rare => const Color(0xFF7CC4FF),
    ReboteRarity.epic => const Color(0xFFD79BFF),
    ReboteRarity.legendary => const Color(0xFFFFC93C),
  };

  /// El número que resume una carta de piso.
  String _kindValue(ReboteCardKind kind, int level, int stacks) {
    int percent(double part) => (part * 100).round();
    String times(double value) => value == value.roundToDouble()
        ? '${value.round()}'
        : value.toStringAsFixed(1);
    return switch (kind) {
      ReboteCardKind.turbo =>
        'x${times(ReboteCardStats.turboSpeed(level, stacks))}',
      ReboteCardKind.big =>
        '+${percent(ReboteCardStats.bigGrowth(level) * stacks)}%',
      ReboteCardKind.ice =>
        '${times(ReboteCardStats.iceSeconds(level, stacks))} s',
      ReboteCardKind.fire =>
        '${percent(ReboteCardStats.burnShare(level, stacks))}%',
      ReboteCardKind.twin =>
        '+${percent(ReboteCardStats.twinDamage(level) * stacks)}%',
      ReboteCardKind.frost =>
        '-${percent(ReboteCardStats.frostSlow(level, stacks))}%',
      ReboteCardKind.poison =>
        '${percent(ReboteCardStats.poisonShare(level, stacks))}%',
      ReboteCardKind.newBall ||
      ReboteCardKind.levelUp ||
      ReboteCardKind.fury ||
      ReboteCardKind.heart => '',
    };
  }

  /// Lo que hace una carta de piso en ese nivel.
  String _effect(ReboteCardKind kind, int level, [int stacks = 1]) {
    final value = _kindValue(kind, level, stacks);
    return switch (kind) {
      ReboteCardKind.turbo => _text(
        'Speed $value for ${ReboteCardStats.turboWaves(level)} waves.',
        'Velocidad $value por ${ReboteCardStats.turboWaves(level)} oleadas.',
      ),
      ReboteCardKind.big => _text(
        'Balls $value.',
        'Bolas ${value.substring(1)} más grandes.',
      ),
      ReboteCardKind.ice => _text(
        'Slows them for $value.',
        'Las frena $value.',
      ),
      ReboteCardKind.fire => _text(
        'Burns $value of the hit.',
        'Quema $value del golpe.',
      ),
      ReboteCardKind.twin => _text(
        'Damage $value.',
        'Pegan ${value.substring(1)} más.',
      ),
      ReboteCardKind.frost => _text(
        'Its frames slow them ${value.substring(1)}.',
        'Sus marcos frenan ${value.substring(1)}.',
      ),
      ReboteCardKind.poison => _text(
        'Its frames poison them.',
        'Sus marcos envenenan.',
      ),
      ReboteCardKind.newBall ||
      ReboteCardKind.levelUp ||
      ReboteCardKind.fury ||
      ReboteCardKind.heart => '',
    };
  }

  String _evolution(ReboteCardKind kind) => switch (kind) {
    ReboteCardKind.turbo => _text('lasts 5 waves.', 'dura 5 oleadas.'),
    ReboteCardKind.big => _text(
      'they also hit 25% harder.',
      'además pegan 25% más.',
    ),
    ReboteCardKind.ice => _text(
      'freezes them the first time.',
      'la primera vez las congela.',
    ),
    ReboteCardKind.fire => _text(
      'burns twice as long.',
      'quema el doble de tiempo.',
    ),
    ReboteCardKind.twin => _text(
      'the twin hits like two.',
      'la gemela pega como dos.',
    ),
    ReboteCardKind.frost => _text(
      'the cold follows them 2 s.',
      'el frío las sigue 2 s.',
    ),
    ReboteCardKind.poison => _text(
      'the poison follows them 3 s.',
      'el veneno las sigue 3 s.',
    ),
    ReboteCardKind.newBall ||
    ReboteCardKind.levelUp ||
    ReboteCardKind.fury ||
    ReboteCardKind.heart => '',
  };

  Widget _petChoice(PetDefinition pet, PetDefinition chosen) => DecoratedBox(
    key: ValueKey('rebote-pet-${pet.id}'),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: pet == chosen
          ? const [
              BoxShadow(color: FactoryPalette.purchaseGlow, spreadRadius: 3),
            ]
          : const [],
    ),
    child: PetEmblem(
      pet: pet,
      construction: widget.simulation.constructionFor(pet),
      available: true,
      stars: widget.simulation.progress.petStars(pet),
      size: _emblem,
      onTap: () {
        unawaited(_progress.chooseCompanion(pet.id));
        setState(() {});
      },
    ),
  );

  String _advantage(ReboteCompanion companion) {
    final percent = (companion.power * 100).round();
    return switch (companion.species) {
      ReboteSpecies.hamster => _text(
        'Your balls move $percent% faster.',
        'Tus bolas van $percent% más rápido.',
      ),
      ReboteSpecies.rabbit => _text(
        '$percent% chance of a fourth card.',
        '$percent% de que salga una cuarta carta.',
      ),
      ReboteSpecies.ferret => _text(
        '+$percent% diamonds.',
        '+$percent% de diamantes.',
      ),
      ReboteSpecies.cat => _text(
        '$percent% chance of double damage.',
        '$percent% de golpear el doble.',
      ),
    };
  }

  Widget _upgradeEmblem(ReboteUpgrade upgrade) {
    final owned = _progress.owned(upgrade);
    final maxed = owned >= upgrade.max;
    final canBuy = _progress.canBuy(upgrade);
    final (name, hint) = switch (upgrade) {
      ReboteUpgrade.strength => (
        _text('Damage', 'Daño'),
        _text('Damage +10%', 'Daño +10%'),
      ),
      ReboteUpgrade.life => (
        _text('Life', 'Vida'),
        _text('One more life', 'Una vida más'),
      ),
      ReboteUpgrade.ball => (
        _text('Start ball', 'Bola ini.'),
        _text('Start with another ball', 'Empiezas con otra bola'),
      ),
      ReboteUpgrade.frame => (
        _text('Frame ball', 'Bola marco'),
        _text('One more ball fits in every frame', 'Cabe una más por marco'),
      ),
    };
    final badge = FruitEmblem.badgeSizeFor(const Size.square(_emblem));
    return Tooltip(
      message: hint,
      child: GestureDetector(
        key: ValueKey('rebote-upgrade-${upgrade.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: canBuy
            ? () {
                unawaited(_progress.buy(upgrade));
                setState(() {});
              }
            : null,
        child: Opacity(
          opacity: canBuy || maxed ? 1 : .65,
          child: SizedBox(
            width: 88,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                SizedBox.square(
                  dimension: _emblem,
                  child: FruitEmblem(
                    fruit: switch (upgrade) {
                      ReboteUpgrade.ball => SpecialArtworkBall(
                        _fruits.first.art,
                      ),
                      ReboteUpgrade.life => _heartImage(),
                      ReboteUpgrade.frame => Image.asset(
                        reboteFrames.first.asset,
                        filterQuality: FilterQuality.medium,
                      ),
                      ReboteUpgrade.strength => const FittedBox(
                        child: Icon(
                          Icons.local_fire_department_rounded,
                          color: FactoryPalette.plaqueText,
                        ),
                      ),
                    },
                    showCaptionBelowCircle: true,
                    chip: WoodPlaqueText(
                      type: WoodPlaqueTextType.smallChip,
                      text: 'Lv. $owned',
                      dimensions: badge,
                      contentInsets: FruitEmblem.plaqueInsetsFor(badge),
                    ),
                    plaque: maxed
                        ? Text(_text('Max', 'Máx'))
                        : _diamonds('${upgrade.cost(owned)}', size: 9),
                  ),
                ),
                WoodPlaqueText(type: WoodPlaqueTextType.smallChip, text: name),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _run(ReboteGame game) {
    final run = game.run;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          ValueListenableBuilder<int>(
            valueListenable: game.progress,
            builder: (context, _, _) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  _stat(
                    _label(
                      '${_text('Wave', 'Oleada')} ${run.wave}'
                      '${run.phase == RebotePhase.wave && run.wave % ReboteRun.bossEvery == 0 ? ' · ${_text('BOSS', 'JEFE')}' : ''}',
                    ),
                  ),
                  _stat(
                    Row(
                      key: const ValueKey('rebote-lives'),
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        for (var i = 0; i < run.lives; i++) _heartImage(18),
                      ],
                    ),
                  ),
                  _stat(_diamonds('${run.reward}')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          _ballBar(game),
          const SizedBox(height: 4),
          Expanded(child: _arena(game)),
          const SizedBox(height: 4),
          if (run.phase != RebotePhase.over)
            Row(
              children: [
                WoodPlaqueDialogButton(
                  label:
                      '${_text('Wave', 'Oleada')} '
                      '${run.phase == RebotePhase.wave ? run.wave : run.wave + 1}',
                  icon: Icons.play_arrow_rounded,
                  onPressed: run.phase == RebotePhase.preparing
                      ? _startWave
                      : null,
                ),
                const SizedBox(width: 8),
                WoodPlaqueButton(
                  key: const ValueKey('rebote-speed'),
                  tooltip: _text('Speed', 'Velocidad'),
                  variant: WoodPlaqueConfig.buildingMenuButton,
                  onPressed: _faster,
                  child: _label('x${game.speed}', size: 16),
                ),
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: game.auto
                        ? const [
                            BoxShadow(
                              color: FactoryPalette.purchaseGlow,
                              spreadRadius: 3,
                            ),
                          ]
                        : const [],
                  ),
                  child: WoodPlaqueButton(
                    key: const ValueKey('rebote-auto'),
                    tooltip: _text('Autoplay', 'Automático'),
                    variant: WoodPlaqueConfig.buildingMenuButton,
                    onPressed: _auto,
                    child: const Icon(
                      Icons.autorenew_rounded,
                      color: FactoryPalette.plaqueText,
                      size: 22,
                    ),
                  ),
                ),
                const Spacer(),
                WoodPlaqueButton(
                  key: const ValueKey('rebote-quit'),
                  tooltip: _text('End run', 'Terminar corrida'),
                  variant: WoodPlaqueConfig.buildingMenuButton,
                  onPressed: _quit,
                  child: const Icon(
                    Icons.flag_rounded,
                    color: FactoryPalette.plaqueText,
                    size: 22,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Mis bolas de la mejor a la peor. Las que están en un marco se ven
  /// apagadas; al mantener presionada una salen sus características. Siempre a
  /// la mano, a la izquierda el emblema que las regresa todas y a la derecha el
  /// que las acomoda.
  Widget _ballBar(ReboteGame game) {
    final balls = game.run.roster;
    return SizedBox(
      height: _emblem + 8,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          _returnEmblem(game.run),
          Flexible(
            child: ListView.separated(
              key: const ValueKey('rebote-bar'),
              shrinkWrap: true,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(4),
              itemCount: balls.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) => _barBall(game, balls[index]),
            ),
          ),
          _fillEmblem(game.run),
        ],
      ),
    );
  }

  Widget _returnEmblem(ReboteRun run) => _barAction(
    key: const ValueKey('rebote-return'),
    tooltip: _text('Return all balls', 'Regresar todas las bolas'),
    icon: Icons.undo_rounded,
    caption: _text('Clear', 'Quitar'),
    onTap: run.phase == RebotePhase.preparing && run.balls.isNotEmpty
        ? _returnAll
        : null,
  );

  Widget _fillEmblem(ReboteRun run) => _barAction(
    key: const ValueKey('rebote-fill'),
    tooltip: _text('Place the best balls', 'Poner las mejores bolas'),
    icon: Icons.redo_rounded,
    caption: _text('Fill', 'Llenar'),
    onTap: run.canFill ? _fillAll : null,
  );

  /// Un emblema de la barra que hace algo con todas; apagado si no se puede.
  Widget _barAction({
    required Key key,
    required String tooltip,
    required IconData icon,
    required String caption,
    VoidCallback? onTap,
  }) => Tooltip(
    message: tooltip,
    child: GestureDetector(
      key: key,
      onTap: onTap,
      child: Opacity(
        opacity: onTap != null ? 1 : .35,
        child: SizedBox.square(
          dimension: _emblem,
          child: FruitEmblem(
            fruit: FittedBox(
              child: Icon(icon, color: FactoryPalette.plaqueText),
            ),
            showCaptionBelowCircle: true,
            plaque: Text(caption),
          ),
        ),
      ),
    ),
  );

  Widget _barBall(ReboteGame game, ReboteBall ball) => GestureDetector(
    key: ValueKey('rebote-bar-${ball.id}'),
    onTap: () => _pick(ball),
    onLongPress: () => _ballInfo(game.run, ball),
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: game.selected == ball.id
            ? const [
                BoxShadow(color: FactoryPalette.purchaseGlow, spreadRadius: 3),
              ]
            : const [],
      ),
      child: Opacity(
        opacity: ball.zone >= 0 ? .35 : 1,
        child: _ballEmblem(ball, _emblem),
      ),
    ),
  );

  Widget _ballEmblem(ReboteBall ball, double size) => SizedBox.square(
    dimension: size,
    child: FruitEmblem(
      fruit: PixelPicture(
        ball.fruit.art,
        (pigment) => ball.fruit.art.requirements[pigment]!,
      ),
      showCaptionBelowCircle: true,
      plaque: Text('Lv. ${ball.level}'),
    ),
  );

  /// Una característica en su placa cuadrada.
  Widget _trait(IconData icon, String name, String value) => StatPlaque(
    children: [
      Icon(icon, size: 20, color: FactoryPalette.plaqueText),
      _label(name, size: 10, color: FactoryPalette.plaqueMuted),
      _label(value, size: 12),
    ],
  );

  Future<void> _ballInfo(ReboteRun run, ReboteBall ball) {
    String more(double factor) => '+${((factor - 1) * 100).round()}%';
    final traits = [
      _trait(Icons.star_rounded, _text('Level', 'Nivel'), '${ball.level}'),
      _trait(
        Icons.flash_on_rounded,
        _text('Damage', 'Daño'),
        '${run.damageOf(ball).round()}',
      ),
      _trait(
        Icons.speed_rounded,
        _text('Speed', 'Velocidad'),
        '${run.speedOf(ball).round()}',
      ),
    ];
    // Las cartas de su piso, y la furia, que vale para todas.
    final block = ball.fruit.block;
    final boosts = [
      for (final slot in ReboteSlot.values)
        if (slot == ReboteSlot.turbo
            ? run.turboLeft(block) > 0
            : run.stacksOf(block, slot) > 0)
          _trait(
            _kindIcon(block.kindOf(slot)),
            '${_kindName(block.kindOf(slot))} ${run.levelOf(block, slot)}',
            _kindValue(
              block.kindOf(slot),
              run.levelOf(block, slot),
              run.stacksOf(block, slot),
            ),
          ),
      if (run.fury > 1)
        _trait(Icons.whatshot_rounded, _text('Fury', 'Furia'), more(run.fury)),
    ];
    return _holding(
      () => showDialog<void>(
        context: context,
        builder: (context) => BounceDialog(
          maxWidth: 360,
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 12,
                    children: [
                      BounceDialogTitle(
                        child: Text(ball.fruit.art.name(_spanish)),
                      ),
                      _ballEmblem(ball, 144),
                      StatPlaqueRow(traits),
                      for (var i = 0; i < boosts.length; i += 3)
                        StatPlaqueRow(boosts.skip(i).take(3).toList()),
                    ],
                  ),
                ),
              ),
              BounceDialogCloseButton(
                tooltip: _text('Close', 'Cerrar'),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _arena(ReboteGame game) => LayoutBuilder(
    builder: (context, constraints) {
      final level = game.run.level;
      final (width, height) = ReboteScenario.sizeOf(level + 1);
      final world = Size(width, height);
      final viewport = constraints.biggest;
      // Con este zoom se ve todo el terreno.
      final fit = math.min(viewport.width / width, viewport.height / height);
      if (_camera == null || level != _cameraLevel || viewport != _viewport) {
        final old = _camera;
        if (old != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
        }
        _camera = ScenarioCameraController()
          ..configureBounds(worldSize: world, viewportSize: viewport)
          ..value = ScenarioCameraViewport.transformForZoom(
            world,
            viewport,
            fit,
          );
        _cameraLevel = level;
        _viewport = viewport;
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            key: const ValueKey('rebote-camera'),
            transformationController: _camera,
            minScale: fit,
            maxScale: math.max(1.5, fit * 2.5),
            boundaryMargin: ScenarioCameraViewport.boundaryMarginForMinimumZoom(
              world,
              viewport,
              fit,
            ),
            constrained: false,
            child: SizedBox.fromSize(
              size: world,
              child: GestureDetector(
                key: const ValueKey('rebote-arena'),
                behavior: HitTestBehavior.opaque,
                // De la pantalla a las coordenadas del terreno.
                onTapUp: (details) => _tap(
                  details.localPosition + ReboteArt.boundsOf(level + 1).topLeft,
                ),
                child: GameWidget<ReboteGame>(key: ObjectKey(game), game: game),
              ),
            ),
          ),
          if (game.run.phase == RebotePhase.preparing)
            if (ReboteWave.themeOf(game.run.wave + 1) case final theme?)
              _warning(game.run.wave + 1, theme),
          if (game.run.phase == RebotePhase.choosing) _cards(game.run),
          if (game.run.phase == RebotePhase.over) _results(game.run),
        ],
      );
    },
  );

  /// Aviso de la oleada que viene, cuando trae tema o jefe. No estorba: los
  /// toques pasan al terreno.
  Widget _warning(int wave, ReboteTheme theme) {
    final (title, detail) = switch (theme) {
      ReboteTheme.stampede => (
        _text('Hamster stampede!', '¡Estampida de hámsters!'),
        _text('Fast and very close together.', 'Rápidos y muy juntos.'),
      ),
      ReboteTheme.hop => (
        _text('Rabbit hops!', '¡Brincos de conejos!'),
        _text('They jump ahead.', 'Avanzan a saltos.'),
      ),
      ReboteTheme.wall => (
        _text('Wall of cats!', '¡Muro de gatos!'),
        _text('Slow and very tough.', 'Lentos y muy duros.'),
      ),
      ReboteTheme.iceproof => (
        _text('Ferret raid!', '¡Asalto de hurones!'),
        _text('Ice does not slow them.', 'El hielo no los frena.'),
      ),
      ReboteTheme.boss => (
        switch (ReboteWave.bossOf(wave)!) {
          ReboteSpecies.hamster => _text('Hamster boss!', '¡Jefe hámster!'),
          ReboteSpecies.rabbit => _text('Rabbit boss!', '¡Jefe conejo!'),
          ReboteSpecies.ferret => _text('Ferret boss!', '¡Jefe hurón!'),
          ReboteSpecies.cat => _text('Cat boss!', '¡Jefe gato!'),
        },
        _text('It takes two hearts.', 'Quita dos corazones.'),
      ),
    };
    return Positioned(
      top: 4,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: _message(
            Column(
              key: const ValueKey('rebote-warning'),
              mainAxisSize: MainAxisSize.min,
              children: [
                _label('${_text('Wave', 'Oleada')} $wave: $title'),
                _label(detail, size: 11, color: FactoryPalette.plaqueMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(List<Widget> children) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );

  static const _optionSide = 104.0;

  /// Una mejora: su nombre arriba, la descripción en una placa cuadrada y su
  /// dibujo en la esquina.
  Widget _option({
    Key? key,
    required String title,
    String? subtitle,
    required Widget art,
    required List<Widget> children,
    VoidCallback? onTap,
  }) => SizedBox(
    width: _optionSide,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        SizedBox(
          height: 34,
          child: Center(
            child: Text.rich(
              TextSpan(
                text: title,
                children: [
                  if (subtitle != null)
                    TextSpan(
                      text: '\n$subtitle',
                      style: _ink(10, FactoryPalette.plaqueMuted),
                    ),
                ],
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              style: _ink(
                14,
              ).copyWith(fontWeight: FontWeight.w900, shadows: _shadows),
            ),
          ),
        ),
        GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              WoodPlaque(
                size: WoodPlaqueSize.large,
                variant: WoodPlaqueConfig.fruitDetailStat,
                dimensions: const Size.square(_optionSide),
                // Con ancho fijo, el texto baja de renglón sin encogerse.
                child: SizedBox(
                  width: _optionSide - 28,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: children,
                  ),
                ),
              ),
              Positioned(
                top: -14,
                right: -8,
                child: SizedBox.square(dimension: 34, child: art),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Lo que dice una carta de la partida.
  String _cardText(ReboteRun run, ReboteCard card) {
    final fruit = card.fruit?.art.name(_spanish) ?? '';
    return switch (card.kind) {
      ReboteCardKind.newBall => _text(
        '$fruit, level ${card.level}.',
        '$fruit en nivel ${card.level}.',
      ),
      ReboteCardKind.levelUp => _text(
        '$fruit: ${card.level} to ${card.level + 2}.',
        '$fruit: de ${card.level} a ${card.level + 2}.',
      ),
      ReboteCardKind.fury => _text('All damage +25%.', 'Todo tu daño +25%.'),
      ReboteCardKind.heart => _text(
        'You get a life back.',
        'Recuperas una vida.',
      ),
      ReboteCardKind.turbo ||
      ReboteCardKind.big ||
      ReboteCardKind.ice ||
      ReboteCardKind.fire ||
      ReboteCardKind.twin ||
      ReboteCardKind.frost ||
      ReboteCardKind.poison => () {
        final (level, stacks) = run.nextOf(
          card.block!,
          ReboteBlock.slotOf(card.kind)!,
        );
        return _effect(card.kind, level, stacks);
      }(),
    };
  }

  /// El nivel que deja la carta: "Nv. 1", "Nv. 8 → 10" o más fuerza al máximo.
  String _cardLevelText(ReboteRun run, ReboteBlock block, ReboteSlot slot) {
    final short = _text('Lv.', 'Nv.');
    final (next, stacks) = run.nextOf(block, slot);
    if (run.stacksOf(block, slot) == 0) return '$short $next';
    final level = run.levelOf(block, slot);
    return next > level
        ? '$short $level → $next'
        : '$short $level · +${stacks - 1}';
  }

  /// Lo que va en la esquina de cada carta: la fruta, o un símbolo en el aro.
  Widget _cardArt(ReboteCard card) {
    final fruit = card.fruit;
    if (fruit != null) return SpecialArtworkBall(fruit.art);
    return Stack(
      alignment: Alignment.center,
      children: [
        Image.asset(_ring, filterQuality: FilterQuality.medium),
        if (card.kind == ReboteCardKind.heart)
          _heartImage(20)
        else
          Icon(
            _kindIcon(card.kind),
            color: FactoryPalette.plaqueText,
            size: 20,
          ),
      ],
    );
  }

  Widget _cardOption(ReboteRun run, int index, ReboteCard card) {
    final slot = ReboteBlock.slotOf(card.kind);
    return _option(
      key: ValueKey('rebote-card-$index'),
      title: _kindName(card.kind),
      subtitle: card.block == null ? null : _floorName(card.block!),
      art: _cardArt(card),
      onTap: () => setState(() => run.choose(index)),
      children: [
        if (slot != null) ...[
          _label(
            _rarityName(slot.rarity),
            size: 9,
            color: _rarityColor(slot.rarity),
          ),
          _label(_cardLevelText(run, card.block!, slot), size: 10),
        ],
        _label(_cardText(run, card), size: 11),
      ],
    );
  }

  Widget _cards(ReboteRun run) => _overlay([
    _heading(
      _text('Wave ${run.wave} cleared!', '¡Oleada ${run.wave} superada!'),
    ),
    if (run.grew)
      _note(
        run.joined == 0
            ? _text('Your land grew!', '¡Tu terreno creció!')
            : _text(
                'Your land grew! ${run.joined} more balls join.',
                '¡Tu terreno creció! Entran ${run.joined} bolas más.',
              ),
      ),
    const SizedBox(height: 16),
    // En una fila; con la cuarta carta se encogen para caber.
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            for (final (index, card) in run.cards.indexed)
              _cardOption(run, index, card),
          ],
        ),
      ),
    ),
  ]);

  Widget _results(ReboteRun run) => _overlay([
    _section([
      WoodPlaqueText(
        type: WoodPlaqueTextType.primaryTitle,
        text: run.lives == 0
            ? _text('They got in!', '¡Llegaron!')
            : _text('Run over', 'Fin'),
      ),
      _message(
        _label(
          _text(
            'Waves cleared: ${run.cleared}\nPets stopped: ${run.defeated}',
            'Oleadas superadas: ${run.cleared}\n'
                'Mascotas frenadas: ${run.defeated}',
          ),
        ),
      ),
      if (_newBest) _heading(_text('New record!', '¡Nuevo récord!')),
      _stat(_diamonds('+${run.reward}', size: 18)),
      WoodPlaqueDialogButton(
        label: _text('Continue', 'Continuar'),
        onPressed: () => setState(() => _game = null),
      ),
    ]),
  ]);
}
