import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/artwork/fruit_palette.dart';
import '../../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../factory/domain/progress.dart';
import '../data/gacha_machine_layout_repository.dart';
import '../domain/gacha.dart';
import 'gacha_machine.dart';
import 'gacha_reward.dart';

/// Botón de Mascotas con los boletos que hay para abrir.
class GachaButton extends StatelessWidget {
  const GachaButton({required this.tickets, required this.onTap, super.key});

  final int tickets;
  final VoidCallback onTap;

  static const size = Size(64, 36);

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return Tooltip(
      message: spanish ? 'Boletos' : 'Tickets',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: size,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TicketIcon(size: 36),
                const SizedBox(width: 2),
                Text(
                  '$tickets',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: FactoryPalette.plaqueText,
                    fontWeight: FontWeight.w800,
                    shadows: const [
                      Shadow(color: FactoryPalette.woodShadow, blurRadius: 3),
                      Shadow(color: FactoryPalette.woodShadow, blurRadius: 3),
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
}

/// Abre boletos de uno en uno. [progress] se pide cada vez porque la partida
/// puede cambiar con el diálogo abierto, y [onOpen] gasta el boleto y guarda.
Future<void> showGachaDialog(
  BuildContext context, {
  required Progress Function() progress,
  required GachaPull? Function() onOpen,
}) => showDialog<void>(
  context: context,
  builder: (context) => _GachaDialog(progress: progress, onOpen: onOpen),
);

class _GachaDialog extends StatefulWidget {
  const _GachaDialog({required this.progress, required this.onOpen});

  final Progress Function() progress;
  final GachaPull? Function() onOpen;

  @override
  State<_GachaDialog> createState() => _GachaDialogState();
}

class _GachaDialogState extends State<_GachaDialog> {
  /// El boleto que se está abriendo.
  GachaPull? _pull;
  var _opened = 0;

  /// Cuántos boletos se pidieron abrir.
  var _count = 1;

  void _open(int count) {
    final pull = widget.onOpen();
    if (pull == null) return;
    setState(() {
      _pull = pull;
      _count = count;
      _opened++;
    });
  }

  /// Al terminar la máquina sale una sola pantalla con todo lo ganado.
  Future<void> _reveal(GachaPull first) async {
    if (_count == 1) {
      await showGachaReward(context, progress: widget.progress(), pull: first);
    } else {
      final pulls = [first];
      while (pulls.length < _count) {
        // `null` si ya todas quedaron al máximo.
        final pull = widget.onOpen();
        if (pull == null) break;
        pulls.add(pull);
      }
      setState(() {});
      await showGachaSummary(context, pulls);
    }
    if (mounted) setState(() => _pull = null);
  }

  Widget _openButton(int count, int tickets, bool spanish, Key key) =>
      WoodPlaqueDialogButton(
        key: key,
        label: '${spanish ? 'Abrir' : 'Open'} $count',
        onPressed: tickets >= count && _pull == null
            ? () => _open(count)
            : null,
      );

  @override
  Widget build(BuildContext context) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final tickets = widget.progress().availableTickets;
    final pull = _pull;
    final style = (Theme.of(context).textTheme.titleMedium ?? const TextStyle())
        .copyWith(
          color: FactoryPalette.plaqueText,
          fontWeight: FontWeight.w800,
        );

    // La perilla gira y sale la cápsula de su rareza.
    final layout = GachaMachineLayoutRepository.instance.layout.value;
    const machine = 180.0;

    return BounceAlertDialog(
      maxWidth: 360,
      title: Text(spanish ? 'Boletos' : 'Tickets'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tickets > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TicketIcon(size: 28),
                const SizedBox(width: 4),
                Text('×$tickets', style: style),
              ],
            )
          else
            Text(
              spanish
                  ? 'Completa frutas y misiones para ganar más.'
                  : 'Complete fruits and missions to earn more.',
              textAlign: TextAlign.center,
              style: style.copyWith(fontSize: 13),
            ),
          const SizedBox(height: 8),
          if (pull == null)
            GachaMachine(layout: layout, width: machine)
          else
            TweenAnimationBuilder<double>(
              key: ValueKey(_opened),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1700),
              onEnd: () => unawaited(_reveal(pull)),
              builder: (context, t, _) {
                // Las curvas no aceptan ni un pelo fuera de 0 a 1.
                final spin = (t / .65).clamp(0.0, 1.0);
                final out = ((t - .65) / .25).clamp(0.0, 1.0);
                return GachaMachine(
                  layout: layout,
                  width: machine,
                  turns: Curves.easeInOut.transform(spin) * 2,
                  shake: spin < 1 ? math.sin(spin * math.pi) : 0,
                  prize: out > 0 ? GachaBalance.rarityOf(pull.pet) : null,
                  prizeScale: Curves.easeOutBack.transform(out),
                );
              },
            ),
        ],
      ),
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _openButton(1, tickets, spanish, const ValueKey('gacha-open')),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _openButton(
                  5,
                  tickets,
                  spanish,
                  const ValueKey('gacha-open-5'),
                ),
                const SizedBox(width: 8),
                _openButton(
                  10,
                  tickets,
                  spanish,
                  const ValueKey('gacha-open-10'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
