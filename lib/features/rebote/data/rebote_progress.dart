import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;

import '../../factory/domain/progress.dart';
import '../domain/rebote_run.dart';

enum ReboteUpgrade {
  strength(base: 20, growth: 1.3, max: 99),
  life(base: 60, growth: 2, max: 3),
  ball(base: 90, growth: 2.2, max: 3),
  frame(base: 200, growth: 2.5, max: 3);

  const ReboteUpgrade({
    required this.base,
    required this.growth,
    required this.max,
  });

  final int base;
  final double growth;
  final int max;

  int cost(int owned) => (base * math.pow(growth, owned)).round();
}

/// Lo que queda entre corridas: diamantes, récord, mejoras y compañera. Se
/// guarda solo en este teléfono.
class ReboteProgress {
  /// Sin [directory] vive solo mientras la app esté abierta. Con [wallet], los
  /// diamantes son los de la partida (los mismos que dan las mascotas) y
  /// [onWalletChanged] avisa para guardarla.
  ReboteProgress(Directory? directory, {this.wallet, this.onWalletChanged})
    : _file = directory == null
          ? null
          : File('${directory.path}${Platform.pathSeparator}rebote.json');

  final File? _file;
  final Progress? wallet;
  final void Function()? onWalletChanged;
  int _ownDiamonds = 0;
  int get diamonds => wallet?.diamonds ?? _ownDiamonds;
  set diamonds(int value) {
    final wallet = this.wallet;
    if (wallet == null) {
      _ownDiamonds = value;
      return;
    }
    wallet.diamonds = value;
    onWalletChanged?.call();
  }

  int best = 0;
  String? companionId;
  final _owned = <ReboteUpgrade, int>{};

  int owned(ReboteUpgrade upgrade) => _owned[upgrade] ?? 0;

  /// Niveles comprados de cada carta de piso, encima del primero.
  final _cards = <(ReboteBlock, ReboteSlot), int>{};

  int cardLevel(ReboteBlock block, ReboteSlot slot) =>
      1 + (_cards[(block, slot)] ?? 0);

  /// Lo que cuesta subir del nivel [level] al siguiente.
  static int cardCost(ReboteSlot slot, int level) =>
      (slot.cost * math.pow(1.35, level - 1)).round();

  bool canBuyCard(ReboteBlock block, ReboteSlot slot) {
    final level = cardLevel(block, slot);
    return level < ReboteCardStats.maxLevel &&
        diamonds >= cardCost(slot, level);
  }

  Future<void> buyCard(ReboteBlock block, ReboteSlot slot) async {
    if (!canBuyCard(block, slot)) return;
    final level = cardLevel(block, slot);
    diamonds -= cardCost(slot, level);
    _cards[(block, slot)] = level;
    await _save();
  }

  static String _cardKey(ReboteBlock block, ReboteSlot slot) =>
      '${block.name}.${slot.name}';

  ReboteUpgrades get upgrades => ReboteUpgrades(
    strength: owned(ReboteUpgrade.strength),
    life: owned(ReboteUpgrade.life),
    ball: owned(ReboteUpgrade.ball),
    frame: owned(ReboteUpgrade.frame),
    cards: {for (final key in _cards.keys) key: cardLevel(key.$1, key.$2)},
  );

  bool canBuy(ReboteUpgrade upgrade) =>
      owned(upgrade) < upgrade.max && diamonds >= upgrade.cost(owned(upgrade));

  Future<void> buy(ReboteUpgrade upgrade) async {
    if (!canBuy(upgrade)) return;
    diamonds -= upgrade.cost(owned(upgrade));
    _owned[upgrade] = owned(upgrade) + 1;
    await _save();
  }

  Future<void> finishRun({required int reward, required int cleared}) async {
    diamonds += reward;
    best = math.max(best, cleared);
    await _save();
  }

  Future<void> chooseCompanion(String id) async {
    companionId = id;
    await _save();
  }

  Future<void> load() async {
    final file = _file;
    if (file == null) return;
    try {
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map) return;
      // Antes se llamaban chispas; la clave se queda para no perder lo ganado.
      final saved = data['sparks'] as int? ?? 0;
      best = data['best'] as int? ?? 0;
      companionId = data['companion'] as String?;
      for (final upgrade in ReboteUpgrade.values) {
        _owned[upgrade] = data[upgrade.name] as int? ?? 0;
      }
      if (data['cards'] case final Map<String, dynamic> cards) {
        for (final block in ReboteBlock.values) {
          for (final slot in ReboteSlot.values) {
            if (cards[_cardKey(block, slot)] case final int bought) {
              _cards[(block, slot)] = bought;
            }
          }
        }
      }
      if (wallet == null) {
        _ownDiamonds = saved;
      } else if (saved > 0) {
        // Los ganados antes se pasan una sola vez a la partida.
        diamonds += saved;
        await _save();
      }
    } on Exception catch (error) {
      debugPrint('[REBOTE][PROGRESS] $error');
    }
  }

  Future<void> _save() async {
    try {
      await _file?.writeAsString(
        jsonEncode({
          'sparks': wallet == null ? diamonds : 0,
          'best': best,
          'companion': companionId,
          for (final upgrade in ReboteUpgrade.values)
            upgrade.name: owned(upgrade),
          'cards': {
            for (final MapEntry(:key, :value) in _cards.entries)
              _cardKey(key.$1, key.$2): value,
          },
        }),
      );
    } on FileSystemException catch (error) {
      debugPrint('[REBOTE][PROGRESS] $error');
    }
  }
}
