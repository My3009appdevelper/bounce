import 'dart:async';
import 'package:flutter/material.dart';
import '../../progress.dart';
import '../../artwork_panel.dart';
import '../../factory_chrome.dart';
import '../../fruit_palette.dart';
import 'community_arena.dart';
import 'community_inventory.dart';
import 'community_loan_dialog.dart';
import '../../core/services/server_clock_service.dart';
import 'community_repository.dart';
import 'community_room_card.dart';
import 'models/community_room.dart';
import 'models/community_member.dart';

class CommunityRoomScreen extends StatefulWidget {
  const CommunityRoomScreen({
    super.key,
    required this.roomId,
    required this.inventory,
    required this.repository,
    this.initialRoom,
    this.initialMyBalls,
  });
  final String roomId;
  final CommunityInventory inventory;
  final CommunityRoom? initialRoom;
  final int? initialMyBalls;
  final CommunityRepository repository;
  @override
  State<CommunityRoomScreen> createState() => _CommunityRoomScreenState();
}

class _CommunityRoomScreenState extends State<CommunityRoomScreen> {
  final _clock = ServerClockService();
  CommunityRoom? _room;
  List<CommunityMember> _leaders = [];
  Timer? _timer;
  bool _busy = false, _failed = false;
  int _ticks = 0;
  int? _myBalls;
  bool get es => Localizations.localeOf(context).languageCode == 'es';
  String t(String en, String sp) => es ? sp : en;
  @override
  void initState() {
    super.initState();
    _room = widget.initialRoom;
    _myBalls = widget.initialMyBalls;
    if (_room?.serverTime != null) _clock.synchronize(_room!.serverTime!);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (++_ticks % 15 == 0 && (ModalRoute.of(context)?.isCurrent ?? false)) {
        _load();
      }
    });
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      try {
        await widget.inventory.reconcile();
      } catch (e) {
        debugPrint('[COMMUNITY] Reconcile: $e');
      }
      final room = await widget.repository.room(widget.roomId);
      if (!mounted) return;
      if (room.serverTime != null) _clock.synchronize(room.serverTime!);
      setState(() => _room = room);
      try {
        final counts = await widget.repository.myBallCounts();
        if (mounted) setState(() => _myBalls = counts[widget.roomId] ?? 0);
      } catch (e) {
        debugPrint('[COMMUNITY] Ball counts unavailable: $e');
        // Preserve the last successful count.
      }
      final leaders = await widget.repository.leaderboard(widget.roomId);
      if (mounted) setState(() => _leaders = leaders);
    } catch (error, stackTrace) {
      debugPrint('[ROOM_UI][ERROR] $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final progress =
        room?.progressAt(room.serverTime == null ? null : _clock.now) ?? 0.0;
    return Scaffold(
      body: FactoryGrass(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Tooltip(
                        message: t('Back', 'Regresar'),
                        child: InkWell(
                          onTap: () => Navigator.maybePop(context),
                          child: WoodPlaque(
                            square: true,
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: FactoryPalette.plaqueText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                CommunityRoomCard(
                  room: room ?? CommunityRoom.placeholder(),
                  progress: progress,
                  myBalls: _myBalls,
                ),
                if (_failed)
                  Text(
                    t(
                      'Connection failed; last known data shown.',
                      'Sin conexión; se muestran los últimos datos.',
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(top: 8, bottom: 16),
                    children: [
                      if (room != null) ...[
                        Center(
                          child: SizedBox(
                            width: 190,
                            child: InkWell(
                              onTap:
                                  _busy ||
                                      _failed ||
                                      room.status != 'active' &&
                                          widget.inventory.reservation == null
                                  ? null
                                  : _manageLoan,
                              child: WoodPlaque(
                                child: Text(
                                  widget.inventory.reservation == null
                                      ? t('Add balls', 'Agregar bolas')
                                      : t('Return balls', 'Recuperar bolas'),
                                  style: _textStyle,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        CommunityArena(room: room, serverNow: _clock.now),
                        const SizedBox(height: 12),
                        _heading(t('Leaderboard', 'Clasificación')),
                        if (_leaders.isEmpty)
                          Text(
                            t(
                              'No contributions shown yet',
                              'Sin aportaciones visibles todavía',
                            ),
                            textAlign: TextAlign.center,
                            style: _textStyle,
                          ),
                        for (final member in _leaders)
                          ListTile(
                            dense: true,
                            title: Text(
                              '${member.position}. ${member.username}',
                              style: _textStyle,
                            ),
                            trailing: Text(
                              formatWholeNumber(member.contribution.round()),
                              style: _textStyle,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _manageLoan() async {
    try {
      await showCommunityLoanDialog(context, widget.inventory, widget.roomId);
    } finally {
      if (mounted) await _load();
    }
  }

  TextStyle? get _textStyle => Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: FactoryPalette.plaqueText,
    fontWeight: FontWeight.w700,
  );

  Widget _heading(String label) => Center(
    child: SizedBox(
      width: 190,
      child: WoodPlaque(child: Text(label, style: _textStyle)),
    ),
  );

  Widget _stat(IconData icon, String label, String value) {
    return Flexible(
      child: Tooltip(
        message: '$label: $value',
        child: SizedBox(
          width: 62,
          child: WoodPlaque(
            square: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: FactoryPalette.plaqueText),
                Text(
                  value,
                  style: _textStyle?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
