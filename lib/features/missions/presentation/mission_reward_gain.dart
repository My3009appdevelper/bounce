import 'package:flutter/material.dart';

import '../../../core/formatting/coin_amount.dart';
import '../../factory/catalog/floor_catalog.dart';
import '../../factory/domain/progress.dart';
import '../../gacha/presentation/gacha_machine.dart';
import '../../materials/domain/home_material.dart';
import '../../market/presentation/customer_arrival.dart';
import '../domain/mission.dart';
import 'mission_board.dart';

/// Lo que se ganó con una misión, con su cantidad, saliendo de [context]: sube y
/// se desvanece, como al recoger el material de una mascota. Va por encima del
/// diálogo. Se llama antes de cobrar, para tomar el oro que se va a dar.
void showMissionGain(
  BuildContext context,
  Progress progress,
  FloorDefinition floor,
  Mission mission,
) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final box = context.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(
    box.size.center(Offset.zero),
    ancestor: overlay.context.findRenderObject(),
  );

  Widget image(String asset) => Image.asset(
    asset,
    width: 24,
    height: 24,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );
  final gains = <(String?, Widget)>[
    if (mission.unlocks case final kind?)
      (null, image(marketOrderSprite(kind))),
    if (mission.givesGold)
      (
        '+${formatCoins(progress.missionGold(floor, mission))}',
        image(GoldCoinIcon.asset),
      ),
    if (mission.diamonds > 0)
      ('+${mission.diamonds}', image(HomeMaterial.diamante.asset)),
    if (mission.building case final id?)
      ('+1', image(missionBuildingAsset(id))),
    if (mission.ticket) ('+1', const TicketIcon(size: 28)),
  ];

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: origin.dx,
      top: origin.dy,
      child: IgnorePointer(
        child: FractionalTranslation(
          translation: const Offset(-.5, -.5),
          child: _RisingGain(
            gains: gains,
            onDone: () => entry
              ..remove()
              ..dispose(),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
}

class _RisingGain extends StatelessWidget {
  const _RisingGain({required this.gains, required this.onDone});

  final List<(String?, Widget)> gains;
  final VoidCallback onDone;

  static const _duration = Duration(milliseconds: 1100);
  static const _rise = 60.0;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: _duration,
    onEnd: onDone,
    builder: (context, t, child) => Opacity(
      opacity: t < .6 ? 1 : (1 - (t - .6) / .4).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -Curves.easeOut.transform(t) * _rise),
        child: child,
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (amount, picture) in gains)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (amount != null) ...[
                  Text(
                    amount,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFF6E0),
                      shadows: [
                        Shadow(
                          color: Color(0xFF3B2A18),
                          blurRadius: 3,
                          offset: Offset(0, 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 3),
                ],
                picture,
              ],
            ),
        ],
      ),
    ),
  );
}
