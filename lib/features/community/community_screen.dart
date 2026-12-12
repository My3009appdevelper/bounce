import 'dart:async';
import '../../core/services/server_clock_service.dart';
import 'package:flutter/material.dart';
import '../../home_simulation.dart';
import 'community_inventory.dart';
import '../../factory_chrome.dart';
import 'community_controller.dart';
import 'community_repository.dart';
import 'community_room_card.dart';
import 'community_room_screen.dart';
import 'models/community_room.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({
    super.key,
    required this.home,
    required this.persist,
    required this.tabs,
  });
  final TabController tabs;
  final HomeSimulation home;
  final Future<void> Function() persist;
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _loaded = false;
  final _controller = CommunityController();
  late final _inventory = CommunityInventory(widget.home, widget.persist);
  final _clock = ServerClockService();
  Timer? _timer;
  int _ticks = 0;
  final _rooms = <CommunityRoom>[];
  bool _busy = false, _more = true;
  Object? _error;
  Map<String, int>? _myBalls;
  bool get es => Localizations.localeOf(context).languageCode == 'es';
  String t(String en, String sp) => es ? sp : en;
  @override
  void initState() {
    super.initState();
    widget.tabs.addListener(_tabChanged);
    _rooms.addAll(CommunityRepository.cachedFirstPage);
    _load(reset: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          widget.tabs.index != widget.tabs.length - 1 ||
          !(ModalRoute.of(context)?.isCurrent ?? false))
        return;
      setState(() {});
      if (++_ticks % 30 == 0) _load(reset: true);
    });
  }

  void _tabChanged() {
    if (widget.tabs.index == widget.tabs.length - 1 &&
        !widget.tabs.indexIsChanging)
      _load(reset: true);
  }

  @override
  void dispose() {
    widget.tabs.removeListener(_tabChanged);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      try {
        await _inventory.reconcile();
      } catch (e) {
        debugPrint('[COMMUNITY] Reconcile: $e');
      }
      final page = await _controller.load(offset: reset ? 0 : _rooms.length);
      Map<String, int>? counts;
      try {
        counts = await _controller.repository.myBallCounts();
      } catch (e) {
        debugPrint('[COMMUNITY] Ball counts unavailable: $e');
      }
      if (!mounted) return;
      setState(() {
        if (counts != null) _myBalls = counts;
        if (page.isNotEmpty && page.first.serverTime != null)
          _clock.synchronize(page.first.serverTime!);
        _loaded = true;
        if (reset) _rooms.clear();
        _rooms.addAll(page);
        _more = page.length == 20;
      });
    } catch (e, stackTrace) {
      debugPrint('[COMMUNITY_UI][ERROR] $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _error = e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FactoryGrass(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t('Community constructions', 'Construcciones comunitarias'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (_error != null) ...[
            Text(
              t(
                'Could not connect. Home is still available.',
                'No se pudo conectar. Hogar sigue disponible.',
              ),
            ),
            TextButton(
              onPressed: _busy ? null : () => _load(reset: true),
              child: Text(t('Retry', 'Reintentar')),
            ),
          ],
          if (_rooms.isEmpty && !_loaded)
            CommunityRoomCard(
              room: CommunityRoom.placeholder(),
              progress: 0,
              myBalls: null,
            ),
          for (final room in _rooms)
            CommunityRoomCard(
              room: room,
              progress: room.progressAt(_clock.now),
              myBalls: _myBalls == null ? null : (_myBalls![room.id] ?? 0),
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommunityRoomScreen(
                      roomId: room.id,
                      inventory: _inventory,
                      repository: _controller.repository,
                      initialRoom: room,
                      initialMyBalls: _myBalls == null
                          ? null
                          : (_myBalls![room.id] ?? 0),
                    ),
                  ),
                );
                if (mounted) await _load(reset: true);
              },
            ),
          if (_loaded && !_busy && _error == null && _rooms.isEmpty)
            Text(t('No rooms available', 'No hay salas disponibles')),
          if (!_busy && _more && _rooms.isNotEmpty)
            TextButton(
              onPressed: () => _load(),
              child: Text(t('Load more', 'Cargar más')),
            ),
        ],
      ),
    );
  }
}
