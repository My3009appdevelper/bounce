import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'artwork_panel.dart';
import 'balance_editor.dart';
import 'bancal_layout.dart';
import 'bounce_theme.dart';
import 'coin_amount.dart';
import 'customer_arrival.dart';
import 'collection_page.dart';
import 'factory_game.dart';
import 'game_balance.dart';
import 'pixel_art.dart';
import 'progress.dart';
import 'save_store.dart';
import 'upgrade_page.dart';

void main() => runApp(const BounceBall());

class _KeepAliveGame extends StatefulWidget {
  const _KeepAliveGame({required this.child});
  final Widget child;

  @override
  State<_KeepAliveGame> createState() => _KeepAliveGameState();
}

class _KeepAliveGameState extends State<_KeepAliveGame>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class BounceBall extends StatefulWidget {
  const BounceBall({super.key});

  @override
  State<BounceBall> createState() => _BounceBallState();
}

class _BounceBallState extends State<BounceBall> {
  static final _lightTheme = bounceTheme(Brightness.light);
  static final _darkTheme = bounceTheme(Brightness.dark);
  Locale? _locale;
  Appearance _appearance = Appearance.dark;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'BounceBall',
    locale: _locale,
    supportedLocales: const [Locale('en'), Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: switch (_appearance) {
      Appearance.system => ThemeMode.system,
      Appearance.light => ThemeMode.light,
      Appearance.dark => ThemeMode.dark,
    },
    home: FactoryScreen(
      onLanguage: (language) {
        setState(() => _locale = Locale(language));
      },
      onAppearance: (appearance) => setState(() => _appearance = appearance),
    ),
  );
}

class FactoryScreen extends StatefulWidget {
  const FactoryScreen({
    required this.onLanguage,
    required this.onAppearance,
    this.openStore,
    super.key,
  });
  final ValueChanged<String> onLanguage;
  final ValueChanged<Appearance> onAppearance;
  final Future<SaveStore> Function()? openStore;

  @override
  State<FactoryScreen> createState() => _FactoryScreenState();
}

enum _GameTab { play, upgrades, collection }

class _FactoryScreenState extends State<FactoryScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final TabController _tabs;
  _GameTab _selectedTab = _GameTab.play;
  SaveStore? _store;
  FactoryGame? _game;
  Timer? _autosave;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _resetting = false;
  bool _completionOpen = false;
  bool _completionScheduled = false;
  bool _refreshScheduled = false;
  bool _routeVisible = true;
  bool _drawerOpen = false;
  bool _active = true;
  ({PixelArt art, List<Pigment?> balls})? _pendingCompletion;
  int _completedArt = 0;
  int _ballCount = 0;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String en, String es) => _spanish ? es : en;

  void _syncEngine() {
    final game = _game;
    if (game == null) return;
    if (_active && !_resetting) {
      game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }

  void _tabChanged() {
    final tab = _GameTab.values[_tabs.index];
    if (tab == _selectedTab) return;
    setState(() => _selectedTab = tab);
    _scheduleCompletion();
  }

  Future<void> _editBalance(FactoryGame game) async {
    final updated = await Navigator.of(context).push<GameBalance>(
      MaterialPageRoute(
        builder: (_) =>
            BalanceEditor(balance: game.progress.balance, spanish: _spanish),
      ),
    );
    if (!mounted || updated == null || !identical(_game, game)) return;
    game.applyBalance(updated);
    await _save();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _scheduleCompletion();
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _GameTab.values.length, vsync: this)
      ..addListener(_tabChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final store = await (widget.openStore?.call() ?? _openLocalStore());
      final progress = await store.load();
      if (!mounted) return;
      final game = FactoryGame(progress, onEconomyChanged: _refresh);
      if (!_active) game.pauseEngine();
      setState(() {
        _store = store;
        _install(game);
      });
      if (progress.language case final String language) {
        widget.onLanguage(language);
      }
      widget.onAppearance(progress.appearance);
      _autosave = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_active) unawaited(_save());
      });
    } catch (error, stack) {
      debugPrint('Load failed: $error\n$stack');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<SaveStore> _openLocalStore() async =>
      SaveStore(await getApplicationSupportDirectory());

  int _customerRevision = 0;
  int _unlockedFloors = 0;

  void _install(FactoryGame game) {
    _game = game;
    _pendingCompletion = null;
    _completionOpen = false;
    _completedArt = game.progress.completedArt;
    _ballCount = game.progress.ballCount;
    _customerRevision = game.customerRevision;
    _unlockedFloors = game.progress.arenaLevel;
  }

  void _refresh() {
    if (!mounted || _resetting) return;
    final binding = WidgetsBinding.instance;
    // Flame can call update(0) while its widget is laying out.
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_refreshScheduled) return;
      _refreshScheduled = true;
      binding.addPostFrameCallback((_) {
        _refreshScheduled = false;
        _refresh();
      });
      return;
    }
    final game = _game!;
    final progress = game.progress;
    final updated = progress.completedArt;
    if (updated > _completedArt) {
      _pendingCompletion = progress.lastCompletion;
      _scheduleCompletion();
    }
    if (progress.ballCount < _ballCount ||
        updated != _completedArt ||
        progress.arenaLevel != _unlockedFloors ||
        game.customerRevision != _customerRevision) {
      unawaited(_save());
    }
    _completedArt = updated;
    _ballCount = progress.ballCount;
    _customerRevision = game.customerRevision;
    _unlockedFloors = progress.arenaLevel;
    setState(() {});
  }

  bool get _canShowCompletion =>
      _active &&
      _routeVisible &&
      _selectedTab == _GameTab.play &&
      !_drawerOpen &&
      !_completionOpen &&
      !_resetting;

  void _scheduleCompletion() {
    if (_pendingCompletion == null ||
        !_canShowCompletion ||
        _completionScheduled) {
      return;
    }
    _completionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _completionScheduled = false;
      if (!mounted || !_canShowCompletion) return;
      final finished = _pendingCompletion;
      final game = _game;
      if (finished == null || game == null) return;
      _pendingCompletion = null;
      _completionOpen = true;
      unawaited(_showCompletedArtwork(game, finished.art, finished.balls));
    });
  }

  Future<void> _showCompletedArtwork(
    FactoryGame game,
    PixelArt artwork,
    List<Pigment?> balls,
  ) async {
    game.holdCustomers = true;
    try {
      await ArtworkDialog.showCompletion(context, artwork, balls);
    } finally {
      game.holdCustomers = false;
      if (mounted && identical(_game, game)) {
        _completionOpen = false;
        _scheduleCompletion();
      }
    }
  }

  Future<void> _save() async {
    final store = _store;
    final game = _game;
    if (_resetting || store == null || game == null) return;
    try {
      await store.save(game.progress);
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } catch (error, stack) {
      debugPrint('Save failed: $error\n$stack');
      if (mounted && !_saveFailed) setState(() => _saveFailed = true);
    }
  }

  void _buy(Upgrade upgrade) {
    if (!_resetting && _game?.buy(upgrade) == true) unawaited(_save());
  }

  Future<void> _reset() async {
    if (_game == null || _resetting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_text('Reset progress?', '¿Reiniciar la partida?')),
        content: Text(
          _text(
            'Your gold, upgrades, balls, pigments and album will be erased.',
            'Se borrarán el oro, las mejoras, las bolas, los pigmentos y el álbum.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_text('Cancel', 'Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_text('Reset', 'Reiniciar')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = _game!;
    final fresh = Progress(balance: previous.progress.balance)
      ..language = previous.progress.language
      ..appearance = previous.progress.appearance;
    var committed = false;
    setState(() => _resetting = true);
    previous.pauseEngine();
    try {
      await _store!.save(fresh);
      committed = true;
      if (!mounted) return;
      final game = FactoryGame(fresh, onEconomyChanged: _refresh)
        ..pauseEngine();
      setState(() {
        _install(game);
        _saveFailed = false;
      });
      ScaffoldMessenger.of(context).clearSnackBars();
      // Both slots must contain the new run so backup recovery cannot revive it.
      await _store!.save(fresh);
    } catch (error, stack) {
      debugPrint('Reset failed: $error\n$stack');
      if (mounted) {
        if (committed) setState(() => _saveFailed = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              committed
                  ? _text(
                      'Reset completed. The backup could not be saved.',
                      'Partida reiniciada. No se pudo guardar el respaldo.',
                    )
                  : _text(
                      'Could not reset progress.',
                      'No se pudo reiniciar la partida.',
                    ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _resetting = false);
        _syncEngine();
        _scheduleCompletion();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active == _active) return;
    _active = active;
    _syncEngine();
    if (active) {
      _scheduleCompletion();
    } else {
      unawaited(_save());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    _tabs.dispose();
    unawaited(_save());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      onDrawerChanged: (open) {
        _drawerOpen = open;
        _scheduleCompletion();
      },
      appBar: AppBar(
        title: const Text('BounceBall'),
        bottom: game == null
            ? null
            : TabBar(
                controller: _tabs,
                tabs: [
                  Tab(height: 38, text: _text('Play', 'Juego')),
                  Tab(height: 38, text: _text('Upgrades', 'Mejoras')),
                  Tab(height: 38, text: _text('Collection', 'Colección')),
                ],
              ),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              ListTile(title: Text(_text('Settings', 'Opciones'))),
              for (final language in ['en', 'es'])
                ListTile(
                  leading: Icon(
                    Localizations.localeOf(context).languageCode == language
                        ? Icons.check
                        : Icons.language,
                  ),
                  title: Text(language == 'es' ? 'Español' : 'English'),
                  onTap: game == null || _resetting
                      ? null
                      : () {
                          Navigator.pop(context);
                          game.progress.language = language;
                          widget.onLanguage(language);
                          unawaited(_save());
                        },
                ),
              const Divider(),
              if (game != null)
                ListTile(
                  leading: const Icon(Icons.contrast),
                  title: Text(_text('Appearance', 'Apariencia')),
                  trailing: DropdownButton<Appearance>(
                    value: game.progress.appearance,
                    onChanged: _resetting
                        ? null
                        : (appearance) {
                            if (appearance == null) return;
                            game.progress.appearance = appearance;
                            widget.onAppearance(appearance);
                            unawaited(_save());
                          },
                    items: [
                      for (final appearance in Appearance.values)
                        DropdownMenuItem(
                          value: appearance,
                          child: Text(switch (appearance) {
                            Appearance.system => _text('System', 'Sistema'),
                            Appearance.light => _text('Light', 'Claro'),
                            Appearance.dark => _text('Dark', 'Oscuro'),
                          }),
                        ),
                    ],
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.tune),
                title: Text(_text('Game settings', 'Ajustes del juego')),
                onTap: game == null || _resetting
                    ? null
                    : () {
                        Navigator.pop(context);
                        unawaited(_editBalance(game));
                      },
              ),
              ListTile(
                leading: const Icon(Icons.collections_outlined),
                title: Text(_text('Collection', 'Colección')),
                onTap: game == null || _resetting
                    ? null
                    : () {
                        Navigator.pop(context);
                        _tabs.animateTo(_GameTab.collection.index);
                      },
              ),
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: Text(_text('Reset progress', 'Reiniciar partida')),
                onTap: game == null || _resetting
                    ? null
                    : () {
                        Navigator.pop(context);
                        unawaited(_reset());
                      },
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: game == null
            ? _tabFrame(context, _loading())
            : TabBarView(
                controller: _tabs,
                children: [
                  _KeepAliveGame(child: _play(context, game)),
                  _tabFrame(
                    context,
                    UpgradePage(
                      game.progress,
                      floor: game.displayedFloor,
                      onBuyWhite: _resetting
                          ? null
                          : () => _buy(Upgrade.whiteBall),
                      onExpandQueue: _resetting
                          ? null
                          : () {
                              if (game.progress.upgradeQueue(
                                game.displayedFloor,
                              )) {
                                setState(() {});
                                unawaited(_save());
                              }
                            },
                      onSpeedUpCustomers: _resetting
                          ? null
                          : () {
                              if (game.progress.upgradeArrival(
                                game.displayedFloor,
                              )) {
                                setState(() {});
                                unawaited(_save());
                              }
                            },
                      onSpeedUpTrucks: _resetting
                          ? null
                          : () {
                              if (game.progress.upgradeTruckArrival(
                                game.displayedFloor,
                              )) {
                                setState(() {});
                                unawaited(_save());
                              }
                            },
                      onSpeedUpShips: _resetting
                          ? null
                          : () {
                              if (game.progress.upgradeShipArrival(
                                game.displayedFloor,
                              )) {
                                setState(() {});
                                unawaited(_save());
                              }
                            },
                    ),
                  ),
                  _tabFrame(context, CollectionPage(game.progress)),
                ],
              ),
      ),
    );
  }

  Widget _tabFrame(BuildContext context, Widget child) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.orientationOf(context) == Orientation.landscape
            ? 800
            : 520,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: child,
      ),
    ),
  );

  Widget _loading() {
    if (!_loadFailed) return const CircularProgressIndicator();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _text('Could not load your game.', 'No se pudo abrir la partida.'),
        ),
        TextButton(
          onPressed: () {
            setState(() => _loadFailed = false);
            unawaited(_load());
          },
          child: Text(_text('Retry', 'Reintentar')),
        ),
      ],
    );
  }

  Widget _play(BuildContext context, FactoryGame game) {
    final progress = game.progress;
    final gold = formatCoins(progress.coins);
    final rate = formatCompactMoney(game.wholeCoinsPerSecond);
    final floor = game.displayedFloor;
    final orders = game.displayedCustomers;
    final floorIndex = progress.catalog.floors.indexOf(floor);
    final floorNumber = formatWholeNumber(floorIndex + 1);
    final floorName = floor.name(_spanish);
    final plaqueTextColor = floor.id == 'fruit-shop'
        ? const Color(0xffffe7b3)
        : Colors.white;
    const plaqueShadows = [
      Shadow(color: Color(0xff35170b), blurRadius: 2, offset: Offset(0, 1)),
    ];
    final theme = Theme.of(context);
    final type = theme.textTheme;
    game.visualTheme = theme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final facadeHeight = constraints.maxHeight / 4;
        final headerWidth = math.min(
          constraints.maxWidth,
          facadeHeight * 2.3 + 40,
        );
        final headerHeight = math.max(0.0, (headerWidth - 40) / 4);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (floor.backgroundAsset case final background?) ...[
              Image.asset(
                background,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -.5),
                filterQuality: FilterQuality.none,
                excludeFromSemantics: true,
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 64,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        theme.colorScheme.surface.withValues(alpha: .94),
                        theme.colorScheme.surface.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (orders.isNotEmpty)
              Positioned(
                top: headerHeight,
                height: constraints.maxHeight / 2 - headerHeight,
                left: 12,
                right: 12,
                child: LayoutBuilder(
                  builder: (context, space) {
                    final columns = math.min(5, orders.length);
                    final slotWidth = math.min(74.0, space.maxWidth / columns);
                    final queue = SizedBox(
                      width: slotWidth * columns + .001,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        runSpacing: 4,
                        children: [
                          for (final (index, order) in orders.indexed)
                            Semantics(
                              key: ObjectKey(order),
                              sortKey: OrdinalSortKey(index.toDouble()),
                              child: SizedBox(
                                width: slotWidth,
                                child: CustomerArrival(
                                  order: order,
                                  spanish: _spanish,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                    return Center(
                      child: orders.length > 25
                          ? SingleChildScrollView(child: queue)
                          : FittedBox(fit: BoxFit.scaleDown, child: queue),
                    );
                  },
                ),
              ),
            Column(
              children: [
                SizedBox(
                  width: headerWidth,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: WoodPlaque(
                            child: Text(
                              _text(
                                'Floor $floorNumber: $floorName',
                                'Piso $floorNumber: $floorName',
                              ),
                              style: type.titleMedium?.copyWith(
                                color: plaqueTextColor,
                                shadows: plaqueShadows,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: WoodPlaque(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CoinAmount(
                                  gold,
                                  style: type.titleMedium?.copyWith(
                                    color: plaqueTextColor,
                                    shadows: plaqueShadows,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  iconSize: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$rate/s',
                                  style: type.bodyMedium?.copyWith(
                                    color: plaqueTextColor,
                                    shadows: plaqueShadows,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (progress.arenaLevel > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: _text('Previous floor', 'Piso anterior'),
                        onPressed: floorIndex > 0
                            ? () => game.selectFloor(
                                progress.catalog.floors[floorIndex - 1],
                              )
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: _text('Next floor', 'Piso siguiente'),
                        onPressed: floorIndex + 1 < progress.arenaLevel
                            ? () => game.selectFloor(
                                progress.catalog.floors[floorIndex + 1],
                              )
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                const Expanded(child: SizedBox.shrink()),
                SizedBox(
                  height: constraints.maxHeight / 2,
                  child: _standBeds(game),
                ),
                if (_saveFailed)
                  TextButton(
                    onPressed: () => unawaited(_save()),
                    child: Text(
                      _text(
                        'Save failed · Retry',
                        'Error al guardar · Reintentar',
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _standBeds(FactoryGame game) => LayoutBuilder(
    builder: (context, viewport) {
      final visible = game.displayedArenas;
      final layout = BancalLayout(
        viewport.biggest,
        game.displayedFloor,
        visibleCount: visible.length,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: GameWidget(
              key: ObjectKey(game),
              game: game,
              autofocus: false,
            ),
          ),
          if (layout.hasRoom)
            for (final (index, arena) in visible.indexed) ...[
              Positioned.fromRect(
                rect: layout.plotHeader(layout.plotAt(index)),
                child: _standHeader(game, arena.stand),
              ),
              _standTarget(
                game,
                arena.stand,
                layout.plotBounds(layout.plotAt(index)),
                FruitStandFrame.badgeSizeFor(
                  layout.plotHeader(layout.plotAt(index)).size,
                ),
              ),
            ],
        ],
      );
    },
  );

  Widget _standHeader(FactoryGame game, FruitStand stand) {
    final art = stand.art;
    final progress = game.progress;
    return FruitStandHeader(
      key: ValueKey('fruit-header-${art.id}'),
      art: art,
      price: formatCoins(progress.price(Upgrade.ball, stand: stand)),
      stock: stand.stock,
      paintedCells: progress.paintedCells(art),
      onOpen: () => ArtworkDialog.showStand(context, progress, stand),
    );
  }

  void _buyStandBall(FactoryGame game, FruitStand stand) {
    game.selectStand(stand);
    _buy(Upgrade.ball);
  }

  Widget _standTarget(
    FactoryGame game,
    FruitStand stand,
    Rect bounds,
    Size badgeSize,
  ) {
    return Positioned.fromRect(
      rect: bounds,
      child: Semantics(
        button: true,
        label: _text(
          '${stand.art.name(false)}, buy ball',
          '${stand.art.name(true)}, comprar bola',
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('buy-ball-${stand.art.id}'),
            onTap: _resetting ? null : () => _buyStandBall(game, stand),
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.only(
                  top: bounds.height * .08,
                  right: bounds.width * .06,
                ),
                child: SizedBox.fromSize(
                  size: badgeSize,
                  child: PlotCountBadge(
                    value: stand.fleet.count,
                    label: _text(
                      '${stand.fleet.count} balls, equivalent to ${stand.ballCount}',
                      '${stand.fleet.count} bolas, equivalentes a ${stand.ballCount}',
                    ),
                    textKey: ValueKey('stand-ball-count-${stand.art.id}'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
