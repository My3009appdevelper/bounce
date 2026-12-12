import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'artwork_panel.dart';
import 'balance_editor.dart';
import 'bancal_layout.dart';
import 'bounce_theme.dart';
import 'fruit_palette.dart';
import 'core/services/auth_service.dart';
import 'core/services/supabase_service.dart';
import 'customer_arrival.dart';
import 'boost_banner.dart';
import 'customer_market.dart' show CustomerOrder;
import 'factory_chrome.dart';
import 'factory_game.dart';
import 'home_simulation.dart';
import 'factory_home.dart';
import 'floor_catalog.dart' show FloorDefinition;
import 'game_balance.dart';
import 'pixel_art.dart';
import 'progress.dart';
import 'save_store.dart';
import 'upgrade_page.dart';
import 'features/community/community_screen.dart';
import 'features/community/community_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  debugPrint('========== BOUNCE FACTORY ==========');
  debugPrint('[BOOT] Starting application');
  debugPrint('[ENV] URL configured: ${url.isNotEmpty}');
  debugPrint('[ENV] Key configured: ${key.isNotEmpty}');
  debugPrint('[ENV] URL length: ${url.length}');
  debugPrint('[ENV] Key length: ${key.length}');
  debugPrint('[ENV] Valid HTTPS: ${url.startsWith('https://')}');
  debugPrint('[ENV] Publishable key: ${key.startsWith('sb_publishable_')}');
  debugPrint('====================================');

  runApp(const BounceBall());
}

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

enum _GameTab { building, home, community }

class _FactoryScreenState extends State<FactoryScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final TabController _tabs;
  _GameTab _selectedTab = _GameTab.building;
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
  bool _communitySignedOut = false;
  bool _signingOut = false;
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
      unawaited(CommunityRepository.preload());
      if (progress.language case final String language) {
        widget.onLanguage(language);
      }
      widget.onAppearance(progress.appearance);
      _autosave = Timer.periodic(const Duration(seconds: 15), (_) {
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
    _game?.disposeArrivalClock();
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
      _selectedTab == _GameTab.building &&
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
    if (_game!.progress.communityReservation != null) return;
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
    setState(() => _active = active);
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
    _game?.disposeArrivalClock();
    unawaited(_save());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return FactoryGrass(
      child: Scaffold(
        onDrawerChanged: (open) {
          setState(() => _drawerOpen = open);
          _scheduleCompletion();
        },
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: factoryPlaqueText,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          titleSpacing: 0,
          title: game == null ? null : _factoryHud(game),
          bottom: game == null
              ? null
              : TabBar(
                  controller: _tabs,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  labelColor: factoryPlaqueText,
                  unselectedLabelColor: FactoryPalette.plaqueMuted,
                  dividerColor: Colors.transparent,
                  indicator: const UnderlineTabIndicator(
                    borderSide: BorderSide(color: factoryPlaqueText, width: 2),
                    insets: EdgeInsets.symmetric(horizontal: 20),
                  ),
                  tabs: [
                    FactoryPlaqueTab(_text('Building', 'Edificio')),
                    FactoryPlaqueTab(_text('Home', 'Hogar')),
                    FactoryPlaqueTab(_text('Community', 'Comunidad')),
                  ],
                ),
        ),
        drawer: Drawer(
          clipBehavior: Clip.antiAlias,
          child: FactoryGrass(
            shaded: true,
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _drawerOption(
                    _text('Profile', 'Perfil'),
                    Icons.person_outline,
                    () {
                      Navigator.pop(context);
                      _showProfile();
                    },
                  ),
                  _drawerHeading(_text('Appearance', 'Apariencia')),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final appearance in Appearance.values)
                        _drawerSquare(
                          switch (appearance) {
                            Appearance.system => _text('System', 'Sistema'),
                            Appearance.light => _text('Light', 'Claro'),
                            Appearance.dark => _text('Dark', 'Oscuro'),
                          },
                          Icon(
                            switch (appearance) {
                              Appearance.system => Icons.settings_brightness,
                              Appearance.light => Icons.light_mode,
                              Appearance.dark => Icons.dark_mode,
                            },
                            color: factoryPlaqueText,
                            size: 25,
                          ),
                          game?.progress.appearance == appearance,
                          game == null || _resetting
                              ? null
                              : () {
                                  setState(
                                    () => game.progress.appearance = appearance,
                                  );
                                  widget.onAppearance(appearance);
                                  unawaited(_save());
                                },
                        ),
                    ],
                  ),
                  _drawerHeading(_text('Language', 'Idioma')),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final language in ['en', 'es'])
                        _drawerSquare(
                          language == 'es' ? 'Español' : 'English',
                          Text(
                            language == 'es' ? '🇲🇽' : '🇺🇸',
                            style: const TextStyle(fontSize: 25),
                          ),
                          Localizations.localeOf(context).languageCode ==
                              language,
                          game == null || _resetting
                              ? null
                              : () {
                                  game.progress.language = language;
                                  widget.onLanguage(language);
                                  unawaited(_save());
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _drawerSquare(
                        _text('Game settings', 'Ajustes'),
                        const Icon(Icons.tune, color: factoryPlaqueText),
                        null,
                        game == null || _resetting
                            ? null
                            : () {
                                Navigator.pop(context);
                                unawaited(_editBalance(game));
                              },
                      ),
                      _drawerSquare(
                        _text('Sign out', 'Cerrar sesión'),
                        const Icon(Icons.logout, color: factoryPlaqueText),
                        null,
                        _signingOut || _communitySignedOut
                            ? null
                            : () {
                                Navigator.pop(context);
                                unawaited(_signOut());
                              },
                      ),
                      _drawerSquare(
                        _text('Reset progress', 'Reiniciar partida'),
                        const Icon(Icons.restart_alt, color: factoryPlaqueText),
                        null,
                        game == null || _resetting
                            ? null
                            : () {
                                Navigator.pop(context);
                                unawaited(_reset());
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: game == null
              ? _tabFrame(context, _loading())
              : LayoutBuilder(
                  builder: (context, bounds) {
                    game.home.area = HomeSimulation.corralArea(bounds.biggest);
                    return TabBarView(
                      controller: _tabs,
                      children: [
                        _KeepAliveGame(child: _play(context, game)),
                        FactoryHome(
                          game.progress,
                          simulation: game.home,
                          key: ObjectKey(game),
                          pageAnimation: _tabs.animation,
                          active: _active && _routeVisible && !_drawerOpen,
                        ),
                        _communitySignedOut
                            ? Center(
                                child: FilledButton(
                                  onPressed: _signingOut
                                      ? null
                                      : () => setState(
                                          () => _communitySignedOut = false,
                                        ),
                                  child: Text(
                                    _text(
                                      'Connect to Community',
                                      'Conectar a Comunidad',
                                    ),
                                  ),
                                ),
                              )
                            : CommunityScreen(
                                key: ObjectKey(game),
                                tabs: _tabs,
                                home: game.home,
                                persist: () => _store!.save(game.progress),
                              ),
                      ],
                    );
                  },
                ),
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

  Widget _factoryHud(FactoryGame game) {
    final floor = game.displayedFloor;
    final number = formatWholeNumber(
      game.progress.catalog.floors.indexOf(floor) + 1,
    );
    return FactoryHud(
      floorTitle: _text(
        'Floor $number: ${floor.name(false)}',
        'Piso $number: ${floor.name(true)}',
      ),
      gold: formatCoins(game.progress.coins),
      incomeRate: formatCompactMoney(game.wholeCoinsPerSecond),
    );
  }

  Widget _play(BuildContext context, FactoryGame game) {
    final progress = game.progress;
    final floor = game.displayedFloor;
    final floorIndex = progress.catalog.floors.indexOf(floor);
    final orders = game.displayedCustomers;
    game.visualTheme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, viewport) {
        final contentWidth = math.min(viewport.maxWidth, 520.0);
        return Center(
          child: SizedBox(
            width: contentWidth,
            child: Column(
              children: [
                if (floor.backgroundAsset != null &&
                    floor.entranceAspectRatio != null)
                  _entrance(game, floor, contentWidth, viewport.maxHeight),
                Expanded(
                  child: SingleChildScrollView(
                    key: const PageStorageKey('play-scroll'),
                    child: Column(
                      children: [
                        if (progress.arenaLevel > 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: _text(
                                  'Previous floor',
                                  'Piso anterior',
                                ),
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
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: LayoutBuilder(
                            builder: (context, bounds) => _customerQueue(
                              game,
                              orders,
                              bounds.maxWidth,
                              customerCapacity: progress.queueCapacity(floor),
                              floor: floor,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _marketTiles(game, floor, lockedOnly: true),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: BancalLayout.scrollHeight(
                            contentWidth,
                            floor.columnCount,
                            game.displayedArenas.length,
                          ),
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

                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _entrance(
    FactoryGame game,
    FloorDefinition floor,
    double width,
    double viewportHeight,
  ) {
    final ratio = floor.entranceAspectRatio!;
    final entranceWidth = math.min(width, viewportHeight * .32 * ratio);
    return SizedBox(
      key: const ValueKey('fixed-entrance'),
      width: entranceWidth,
      height: entranceWidth / ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            floor.backgroundAsset!,
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.none,
            excludeFromSemantics: true,
          ),
          BoostBanner(
            manager: game.boosts,
            spanish: _spanish,
            onClaim: (kind) {
              game.claimBoost(kind);
              unawaited(_save());
            },
            onDismiss: game.dismissBoost,
          ),
        ],
      ),
    );
  }

  Widget _customerQueue(
    FactoryGame game,
    List<CustomerOrder> orders,
    double width, {
    required int customerCapacity,
    required FloorDefinition floor,
  }) {
    const columns = 5;
    final kinds = MarketOrderKind.values
        .where((k) => game.progress.marketUnlocked(floor, k))
        .toList()
        .reversed
        .toList();
    final rows = kinds.length;
    final positions = <int, CustomerOrder>{};
    for (final (row, kind) in kinds.indexed) {
      for (final (index, order)
          in orders.where((o) => o.kind == kind).take(4).indexed) {
        positions[row * columns + index] = order;
      }
    }
    final slotWidth = math.min(74.0, (width / columns).floorToDouble());
    const chipSpace = 18.0;
    final slotHeight = slotWidth + chipSpace;
    const rowGap = 4.0;
    final markerSize = math.max(0.0, math.min(slotWidth, slotHeight) - 4);
    final colors = Theme.of(context).colorScheme;

    Widget place(int slot, Widget child, {Key? key}) => Positioned(
      key: key,
      left: (slot % columns) * slotWidth,
      top: (slot ~/ columns) * (slotHeight + rowGap),
      width: slotWidth,
      height: slotHeight,
      child: Semantics(sortKey: OrdinalSortKey(slot.toDouble()), child: child),
    );

    return Center(
      child: SizedBox(
        key: const ValueKey('customer-queue-space'),
        width: slotWidth * columns,
        height: slotHeight * rows + rowGap * (rows - 1),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var slot = 0; slot < rows * columns; slot++)
              if (slot % columns < 4)
                place(
                  slot,
                  Padding(
                    padding: const EdgeInsets.only(bottom: chipSpace),
                    child: Center(
                      child: SizedBox.square(
                        dimension: markerSize,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.onSurface.withValues(alpha: .07),
                            border: Border.all(
                              color: colors.onSurface.withValues(alpha: .24),
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  key: ValueKey('market-slot-$slot'),
                ),
            for (final (row, kind) in kinds.indexed)
              place(
                row * columns + 4,
                Padding(
                  padding: const EdgeInsets.only(bottom: chipSpace),
                  child: _marketTiles(game, floor, onlyKind: kind),
                ),
              ),
            for (final entry in positions.entries)
              place(
                entry.key,
                ValueListenableBuilder<int>(
                  valueListenable: game.arrivalClock,
                  builder: (context, value, child) {
                    return CustomerArrival(
                      order: entry.value,
                      spanish: _spanish,
                      onExpress: () {
                        game.claimExpress(entry.value);
                        unawaited(_save());
                      },
                    );
                  },
                ),
                key: ObjectKey(entry.value),
              ),
          ],
        ),
      ),
    );
  }

  Widget _marketTiles(
    FactoryGame game,
    FloorDefinition floor, {
    MarketOrderKind? onlyKind,
    bool lockedOnly = false,
  }) => MarketUpgrades(
    game.progress,
    floor: floor,
    arrivalClock: game.arrivalClock,
    arrivalProgress: game.arrivalProgress,
    onlyKind: onlyKind,
    lockedOnly: lockedOnly,
    onSpeedUpCustomers: _marketUpgrade(floor, game.progress.upgradeArrival),
    onSpeedUpTrucks: _marketUpgrade(floor, game.progress.upgradeTruckArrival),
    onSpeedUpShips: _marketUpgrade(floor, game.progress.upgradeShipArrival),
    onExtra: (kind) =>
        _marketUpgrade(floor, (f) => game.progress.upgradeExtra(f, kind)),
  );

  VoidCallback? _marketUpgrade(
    FloorDefinition floor,
    bool Function(FloorDefinition) buy,
  ) => _resetting
      ? null
      : () {
          final game = _game!;
          final previous = {
            for (final k in MarketOrderKind.values.skip(3))
              k: game.progress.marketUnlocked(floor, k),
          };
          final hadTrucks = game.progress.truckArrivalUnlocked(floor);
          final hadShips = game.progress.shipArrivalUnlocked(floor);
          if (!buy(floor)) return;
          for (final k in previous.keys) {
            if (!previous[k]! && game.progress.marketUnlocked(floor, k)) {
              game.prepareFirstArrival(floor, k);
            }
          }
          if (!hadTrucks && game.progress.truckArrivalUnlocked(floor)) {
            game.prepareFirstArrival(floor, MarketOrderKind.truck);
          }
          if (!hadShips && game.progress.shipArrivalUnlocked(floor)) {
            game.prepareFirstArrival(floor, MarketOrderKind.ship);
          }
          setState(() {});
          unawaited(_save());
        };

  Widget _drawerHeading(String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Center(
      child: SizedBox(
        width: 150,
        child: WoodPlaque(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: factoryPlaqueText),
          ),
        ),
      ),
    ),
  );

  Widget _drawerSquare(
    String label,
    Widget icon,
    bool? selected,
    VoidCallback? onTap,
  ) => Padding(
    padding: const EdgeInsets.all(3),
    child: Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        enabled: onTap != null,
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null || selected == false ? .55 : 1,
            child: SizedBox(
              width: 48,
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: selected == true
                      ? [
                          BoxShadow(
                            color: FactoryPalette.purchaseGlow.withValues(
                              alpha: .3,
                            ),
                            blurRadius: 5,
                          ),
                        ]
                      : [],
                ),
                child: WoodPlaque(square: true, child: icon),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _signOut() async {
    if (_game?.progress.communityReservation != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_text('Sign out?', '¿Cerrar sesión?')),
        content: Text(
          _text(
            'Guest accounts cannot be recovered after signing out. Local progress is kept.',
            'Las cuentas invitadas no se pueden recuperar después de cerrar sesión. Se conserva la partida local.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_text('Cancel', 'Cancelar')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_text('Sign out', 'Cerrar sesión')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _signingOut = true;
      _communitySignedOut = true;
    });
    try {
      await AuthService.ensureSession();
      await SupabaseService.client.auth.signOut();
    } catch (e, stack) {
      debugPrint('[AUTH][SIGNOUT] $e');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        setState(() => _communitySignedOut = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_text('Sign out failed', 'No se pudo cerrar sesión')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Widget _drawerOption(String label, IconData icon, VoidCallback? onTap) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Center(
          child: SizedBox(
            width: 210,
            child: Semantics(
              button: true,
              enabled: onTap != null,
              child: GestureDetector(
                onTap: onTap,
                child: Opacity(
                  opacity: onTap == null ? .5 : 1,
                  child: WoodPlaque(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: factoryPlaqueText, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: factoryPlaqueText),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  void _showProfile() {
    if (_communitySignedOut) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_text('Profile', 'Perfil')),
          content: Text(
            _text(
              'You are signed out. Connect from Community.',
              'Sesión cerrada. Conéctate desde Comunidad.',
            ),
          ),
        ),
      );
      return;
    }
    final future = AuthService.ensureSession().timeout(
      const Duration(seconds: 20),
    );
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_text('Profile', 'Perfil')),
        content: FutureBuilder<void>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                heightFactor: 1,
                child: CircularProgressIndicator(),
              );
            }
            if (snapshot.hasError)
              return Text(
                _text(
                  'Profile unavailable. Check your connection.',
                  'Perfil no disponible. Revisa tu conexión.',
                ),
              );
            final user = SupabaseService.client.auth.currentUser;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user?.isAnonymous == true
                      ? _text('Guest player', 'Jugador invitado')
                      : _text('Player', 'Jugador'),
                ),
                const SizedBox(height: 8),
                SelectableText(user?.id ?? '—'),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_text('Close', 'Cerrar')),
          ),
        ],
      ),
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
              ),
              _standBallBadge(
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
      canBuy: !_resetting && progress.canBuy(Upgrade.ball, stand: stand),
      stock: stand.stock,
      paintedCells: progress.paintedCells(art),
      onOpen: () => ArtworkDialog.showStand(context, progress, stand),
    );
  }

  void _buyStandBall(FactoryGame game, FruitStand stand) {
    game.selectStand(stand);
    _buy(Upgrade.ball);
  }

  Widget _standTarget(FactoryGame game, FruitStand stand, Rect bounds) {
    bool canBuy() =>
        mounted &&
        identical(_game, game) &&
        !_resetting &&
        _active &&
        !_drawerOpen &&
        _routeVisible &&
        _selectedTab == _GameTab.building &&
        game.progress.canBuy(Upgrade.ball, stand: stand);
    return Positioned.fromRect(
      rect: bounds,
      child: _HoldToBuy(
        key: ValueKey('buy-ball-${stand.art.id}'),
        enabled: canBuy(),
        canBuy: canBuy,
        buy: () => _buyStandBall(game, stand),
        label: _text(
          '${stand.art.name(false)}, buy ball',
          '${stand.art.name(true)}, comprar bola',
        ),
      ),
    );
  }

  Widget _standBallBadge(FruitStand stand, Rect bounds, Size badgeSize) {
    final count = stand.ballCount;
    return Positioned.fromRect(
      rect: Rect.fromLTWH(
        bounds.right - bounds.width * .06 - badgeSize.width,
        bounds.top - badgeSize.height - 2,
        badgeSize.width,
        badgeSize.height,
      ),
      child: PlotCountBadge(
        value: count,
        label: _text('$count equivalent balls', '$count bolas equivalentes'),
        textKey: ValueKey('stand-ball-count-${stand.art.id}'),
      ),
    );
  }
}

// A normal tap buys once. A continuous hold starts repeating after two seconds.
class _HoldToBuy extends StatefulWidget {
  const _HoldToBuy({
    required this.enabled,
    required this.canBuy,
    required this.buy,
    required this.label,
    super.key,
  });
  final bool enabled;
  final bool Function() canBuy;
  final VoidCallback buy;
  final String label;
  @override
  State<_HoldToBuy> createState() => _HoldToBuyState();
}

class _HoldToBuyState extends State<_HoldToBuy> {
  Timer? _timer;
  bool _repeated = false;
  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _start() {
    _stop();
    _repeated = false;
    if (!widget.canBuy()) return;
    _timer = Timer(const Duration(seconds: 2), () {
      _repeated = true;
      if (!widget.canBuy()) return;
      widget.buy();
      _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
        if (!widget.canBuy()) {
          _stop();
          return;
        }
        widget.buy();
      });
    });
  }

  @override
  void didUpdateWidget(covariant _HoldToBuy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.enabled,
    label: widget.label,
    onTap: widget.enabled ? widget.buy : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: (_) => _start(),
      onTapUp: (_) => _stop(),
      onTapCancel: _stop,
      onTap: () {
        if (!_repeated && widget.canBuy()) widget.buy();
      },
      child: ColoredBox(
        color: widget.enabled ? Colors.transparent : const Color(0x20000000),
        child: const SizedBox.expand(),
      ),
    ),
  );
}
