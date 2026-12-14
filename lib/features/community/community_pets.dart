import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../shared/widgets/emblems/pet_emblem.dart';
import '../../shared/widgets/progress/factory_progress_bar.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../pets/catalog/pet_catalog.dart';
import '../factory/domain/progress.dart';
import 'community_inventory.dart';
import 'community_room_card.dart' show formatCommunityRate;
import 'models/community_pet.dart';

class CommunityWorkingPets extends StatelessWidget {
  const CommunityWorkingPets({super.key, required this.counts});

  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    if (counts.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final pet in homePets)
          if (counts[pet.id] case final int count when count > 0)
            Tooltip(
              message: '${spanish ? pet.nameEs : pet.nameEn} ×$count',
              child: SizedBox.square(
                dimension: 58,
                child: WoodPlaque(
                  size: WoodPlaqueSize.medium,
                  square: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PetPortrait(pet),
                      if (count > 1)
                        Text(
                          '×${formatCompactQuantity(count)}',
                          style: const TextStyle(
                            color: FactoryPalette.plaqueText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

Future<void> showCommunityPets(
  BuildContext context, {
  required CommunityInventory inventory,
  required String roomId,
  required CommunityPetSettings settings,
  required VoidCallback onChanged,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _PetAssignmentDialog(
    inventory: inventory,
    roomId: roomId,
    settings: settings,
    onChanged: onChanged,
  ),
);

class _PetAssignmentDialog extends StatefulWidget {
  const _PetAssignmentDialog({
    required this.inventory,
    required this.roomId,
    required this.settings,
    required this.onChanged,
  });

  final CommunityInventory inventory;
  final String roomId;
  final CommunityPetSettings settings;
  final VoidCallback onChanged;

  @override
  State<_PetAssignmentDialog> createState() => _PetAssignmentDialogState();
}

class _PetAssignmentDialogState extends State<_PetAssignmentDialog> {
  static const _dialogWidth = 360.0;
  static const _dialogHeight = 520.0;
  static const _petEmblemSize = 72.0;
  static const _petGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 3,
    mainAxisExtent: 124,
    crossAxisSpacing: 4,
    mainAxisSpacing: 4,
  );

  final _selected = <String>{};
  Timer? _countdownTimer;
  bool _busy = false, _failed = false;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String en, String es) => _spanish ? es : en;
  String _name(PetDefinition pet) => _spanish ? pet.nameEs : pet.nameEn;
  TextStyle get _label => const TextStyle(color: FactoryPalette.plaqueText);

  @override
  void initState() {
    super.initState();
    widget.inventory.workingPetIds.addListener(_refreshWorkingPets);
    _scheduleCountdownUpdate();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    widget.inventory.workingPetIds.removeListener(_refreshWorkingPets);
    super.dispose();
  }

  void _refreshWorkingPets() {
    if (!mounted) return;
    setState(() {});
    _scheduleCountdownUpdate();
  }

  void _scheduleCountdownUpdate() {
    _countdownTimer?.cancel();
    final assignments = widget.inventory.petsInRoom(widget.roomId);
    if (assignments.isEmpty) return;

    final now = widget.inventory.serverNow ?? DateTime.now().toUtc();
    const oneHour = Duration(hours: 1);
    const oneMinute = Duration(minutes: 1);
    var delay = oneMinute;
    for (final assignment in assignments) {
      final remaining = assignment.returnAt.difference(now);
      if (remaining <= Duration.zero) continue;
      if (remaining <= oneHour) {
        delay = const Duration(seconds: 1);
        break;
      }
      final untilSeconds = remaining - oneHour;
      if (untilSeconds < delay) delay = untilSeconds;
    }

    _countdownTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleCountdownUpdate();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    var failed = false;
    try {
      await action();
    } catch (error) {
      failed = true;
      debugPrint('[COMMUNITY] Pet assignment: $error');
      // The request may have reached the server before the connection dropped.
      try {
        await widget.inventory.reconcile();
      } catch (error) {
        debugPrint('[COMMUNITY] Pet assignment refresh: $error');
      }
    }
    if (!mounted) return;
    final availableIds = widget.inventory.availablePetLevels.keys.map(
      (pet) => pet.id,
    );
    setState(() {
      _selected.retainAll(availableIds);
      _failed = failed;
      _busy = false;
    });
    _scheduleCountdownUpdate();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.inventory.availablePetLevels;
    final working = widget.inventory.petsInRoom(widget.roomId).toList();
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(_dialogWidth, viewport.width - 32).toDouble();
    final dialogHeight = math
        .min(_dialogHeight, viewport.height - 48)
        .toDouble();
    final selectionRate = available.entries
        .where((entry) => _selected.contains(entry.key.id))
        .fold(
          0.0,
          (rate, entry) => rate + widget.settings.rateForLevel(entry.value),
        );
    final canAssign = !_busy && selectionRate > 0;

    return PopScope<void>(
      canPop: !_busy,
      child: BounceDialog(
        maxWidth: dialogWidth,
        maxHeight: dialogHeight,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        padding: EdgeInsets.zero,
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Center(
                            child: SizedBox(
                              width: 190,
                              child: WoodPlaque(
                                size: WoodPlaqueSize.medium,
                                child: Text(
                                  _text('Manage pets', 'Gestionar mascotas'),
                                  style: _label.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 42),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          if (working.isNotEmpty) ...[
                            _heading(_text('Working here', 'Trabajando aquí')),
                            GridView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                                vertical: 4,
                              ),
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: working.length,
                              gridDelegate: _petGridDelegate,
                              itemBuilder: (context, index) =>
                                  _workingPetEmblem(working[index]),
                            ),
                          ],
                          if (available.isNotEmpty) ...[
                            _heading(_text('Available', 'Disponibles')),
                            GridView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                                vertical: 4,
                              ),
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: available.length,
                              gridDelegate: _petGridDelegate,
                              itemBuilder: (context, index) {
                                final entry = available.entries.elementAt(
                                  index,
                                );
                                return _availablePetEmblem(
                                  entry.key,
                                  entry.value,
                                );
                              },
                            ),
                          ],
                          if (available.isEmpty && working.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                widget.inventory.activePets.isEmpty
                                    ? _text(
                                        'Finish building a pet in Home to assign it here.',
                                        'Termina de construir una mascota en Hogar para asignarla aquí.',
                                      )
                                    : _text(
                                        'Your unlocked pets are working in other rooms.',
                                        'Tus mascotas desbloqueadas están trabajando en otras salas.',
                                      ),
                                textAlign: TextAlign.center,
                                style: _label,
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 34,
                      child: _failed
                          ? Center(
                              child: Text(
                                _text(
                                  'The operation could not be confirmed. Check your connection and try again.',
                                  'No se pudo confirmar la operación. Revisa tu conexión e inténtalo de nuevo.',
                                ),
                                textAlign: TextAlign.center,
                                style: _label.copyWith(fontSize: 11),
                              ),
                            )
                          : null,
                    ),
                    if (available.isNotEmpty)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _text(
                              'Assignments last up to ${widget.settings.maxHours} h',
                              'Las asignaciones duran hasta ${widget.settings.maxHours} h',
                            ),
                            textAlign: TextAlign.center,
                            style: _label.copyWith(fontSize: 11),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 190,
                            child: WoodPlaqueButton(
                              onPressed: canAssign
                                  ? () => _run(
                                      () => widget.inventory.assignPets(
                                        widget.roomId,
                                        Set<String>.of(_selected),
                                      ),
                                    )
                                  : null,
                              size: WoodPlaqueSize.medium,
                              child: Text(
                                selectionRate > 0
                                    ? _text(
                                        'Assign · ${formatCommunityRate(selectionRate)} px/s',
                                        'Asignar · ${formatCommunityRate(selectionRate)} px/s',
                                      )
                                    : _text('Assign', 'Asignar'),
                                style: _label.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: WoodPlaqueButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  size: WoodPlaqueSize.small,
                  square: true,
                  tooltip: _text('Close', 'Cerrar'),
                  child: const Icon(
                    Icons.close_rounded,
                    color: FactoryPalette.plaqueText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Text(title, style: _label.copyWith(fontWeight: FontWeight.w800)),
  );

  Widget _availablePetEmblem(PetDefinition pet, int level) {
    final selected = _selected.contains(pet.id);
    final rate = widget.settings.rateForLevel(level);
    return Tooltip(
      message: '${_name(pet)} · ${_levelAndRate(level, rate)}',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          _petEmblemFrame(
            pet,
            selected: selected,
            onTap: () {
              if (_busy) return;
              setState(() {
                if (selected) {
                  _selected.remove(pet.id);
                } else {
                  _selected.add(pet.id);
                }
              });
            },
          ),
          const SizedBox(height: 2),
          Text(
            _name(pet),
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: _label.copyWith(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          Text(
            '${formatCommunityRate(rate)} px/s',
            maxLines: 1,
            textAlign: TextAlign.center,
            style: _label.copyWith(fontSize: 11, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _workingPetEmblem(CommunityPetAssignment assignment) {
    final pet = petForId(assignment.petId);
    if (pet == null) return _unknownWorkingPet(assignment);

    final name = _name(pet);
    return Tooltip(
      message: '$name · ${_levelAndRate(assignment.level, assignment.rate)}',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          _petEmblemFrame(
            pet,
            actionTooltip: _text('Return $name', 'Regresar a $name'),
            workingAssignment: assignment,
          ),
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: _label.copyWith(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          Text(
            '${formatCommunityRate(assignment.rate)} px/s',
            maxLines: 1,
            textAlign: TextAlign.center,
            style: _label.copyWith(fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _unknownWorkingPet(CommunityPetAssignment assignment) => Column(
    mainAxisAlignment: MainAxisAlignment.start,
    children: [
      SizedBox.square(
        dimension: _petEmblemSize,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(assignment.petId, style: _label),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: _workingPetReturnButton(
                assignment,
                _text('Return pet', 'Regresar mascota'),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 2),
      Text(
        _levelAndRate(assignment.level, assignment.rate),
        maxLines: 1,
        textAlign: TextAlign.center,
        style: _label.copyWith(fontSize: 9),
      ),
    ],
  );

  Widget _petEmblemFrame(
    PetDefinition pet, {
    bool selected = false,
    VoidCallback? onTap,
    String? actionTooltip,
    VoidCallback? onAction,
    CommunityPetAssignment? workingAssignment,
  }) {
    final emblem = PetEmblem(
      pet: pet,
      construction: widget.inventory.home.constructionFor(pet),
      available: true,
      size: _petEmblemSize,
      onTap: onTap ?? () {},
    );

    return SizedBox.square(
      dimension: _petEmblemSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (onTap == null) IgnorePointer(child: emblem) else emblem,
          if (selected)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFFD76A),
                      width: 3,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0xAA59351F), blurRadius: 5),
                    ],
                  ),
                ),
              ),
            ),
          if (selected)
            Positioned(
              top: -1,
              right: -1,
              child: IgnorePointer(
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: Color(0xFF59351F),
                    shape: BoxShape.circle,
                    border: Border.fromBorderSide(
                      BorderSide(color: Color(0xFFFFD76A), width: 1.5),
                    ),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: Color(0xFFFFD76A),
                  ),
                ),
              ),
            ),
          if (actionTooltip != null)
            Positioned(
              top: 0,
              right: 0,
              child: workingAssignment == null
                  ? WoodPlaqueButton(
                      onPressed: onAction,
                      size: WoodPlaqueSize.small,
                      square: true,
                      tooltip: actionTooltip,
                      child: const Icon(
                        Icons.undo_rounded,
                        size: 16,
                        color: FactoryPalette.plaqueText,
                      ),
                    )
                  : _workingPetReturnButton(workingAssignment, actionTooltip),
            ),
        ],
      ),
    );
  }

  Widget _workingPetReturnButton(
    CommunityPetAssignment assignment,
    String actionTooltip,
  ) => WoodPlaqueButton(
    onPressed: _busy
        ? null
        : () => _run(() => widget.inventory.recallPet(assignment.id)),
    size: WoodPlaqueSize.small,
    square: true,
    fitChild: false,
    tooltip: actionTooltip,
    child: _PetReturnProgress(
      returnAt: assignment.returnAt,
      maxDuration: Duration(hours: math.max(1, widget.settings.maxHours)),
      spanish: _spanish,
      now: widget.inventory.serverNow ?? DateTime.now().toUtc(),
    ),
  );

  String _levelAndRate(int level, double rate) {
    final label = _text('Level $level', 'Nivel $level');
    return '$label · ${formatCommunityRate(rate)} px/s';
  }
}

class _PetReturnProgress extends StatelessWidget {
  const _PetReturnProgress({
    required this.returnAt,
    required this.maxDuration,
    required this.spanish,
    required this.now,
  });

  final DateTime returnAt;
  final Duration maxDuration;
  final bool spanish;
  final DateTime now;

  Duration get _remaining {
    final value = returnAt.difference(now);
    return value.isNegative ? Duration.zero : value;
  }

  String _timeText(Duration remaining) {
    if (remaining >= const Duration(hours: 1)) {
      return '${remaining.inHours}h${remaining.inMinutes % 60}m';
    }
    if (remaining >= const Duration(minutes: 1)) {
      return '${remaining.inMinutes}m${remaining.inSeconds % 60}s';
    }
    return '${remaining.inSeconds}s';
  }

  String _timeSemantics(Duration remaining) {
    if (remaining >= const Duration(hours: 1)) {
      final hours = remaining.inHours;
      final minutes = remaining.inMinutes % 60;
      final hour = spanish
          ? (hours == 1 ? 'hora' : 'horas')
          : (hours == 1 ? 'hour' : 'hours');
      final minute = spanish
          ? (minutes == 1 ? 'minuto' : 'minutos')
          : (minutes == 1 ? 'minute' : 'minutes');
      return spanish
          ? 'Regresa en $hours $hour y $minutes $minute'
          : 'Returns in $hours $hour and $minutes $minute';
    }
    if (remaining >= const Duration(minutes: 1)) {
      final minutes = remaining.inMinutes;
      final seconds = remaining.inSeconds % 60;
      final minute = spanish
          ? (minutes == 1 ? 'minuto' : 'minutos')
          : (minutes == 1 ? 'minute' : 'minutes');
      final second = spanish
          ? (seconds == 1 ? 'segundo' : 'segundos')
          : (seconds == 1 ? 'second' : 'seconds');
      return spanish
          ? 'Regresa en $minutes $minute y $seconds $second'
          : 'Returns in $minutes $minute and $seconds $second';
    }
    final seconds = remaining.inSeconds;
    final unit = spanish
        ? (seconds == 1 ? 'segundo' : 'segundos')
        : (seconds == 1 ? 'second' : 'seconds');
    return spanish ? 'Regresa en $seconds $unit' : 'Returns in $seconds $unit';
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remaining;
    final totalMilliseconds = maxDuration.inMilliseconds;
    final progress = totalMilliseconds <= 0
        ? 0.0
        : (remaining.inMilliseconds / totalMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble();

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.undo_rounded,
          size: 8,
          color: FactoryPalette.plaqueText,
        ),
        const SizedBox(height: 1),
        Semantics(
          label: _timeSemantics(remaining),
          child: SizedBox(
            height: 8,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _timeText(remaining),
                maxLines: 1,
                style: const TextStyle(
                  color: FactoryPalette.plaqueText,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 1),
        FactoryProgressBar(value: progress, height: 3, showPercentage: false),
      ],
    );
  }
}

class _PetPortrait extends StatelessWidget {
  const _PetPortrait(this.pet);
  final PetDefinition pet;

  @override
  Widget build(BuildContext context) => Image.asset(
    pet.constructionAsset,
    width: 32,
    height: 32,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
    excludeFromSemantics: true,
  );
}
