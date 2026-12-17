@Skip('Defense está en pausa')
library;

import 'dart:convert';
import 'dart:io';

import 'package:bounce_ball/features/factory/domain/progress.dart';
import 'package:bounce_ball/features/rebote/data/rebote_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la defensa gasta los diamantes de la partida', () async {
    final folder = await Directory.systemTemp.createTemp('wallet');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}${Platform.pathSeparator}rebote.json');
    await file.writeAsString(jsonEncode({'sparks': 40, 'best': 3}));
    final progress = Progress()..diamonds = 100;
    var saves = 0;

    final rebote = ReboteProgress(
      folder,
      wallet: progress,
      onWalletChanged: () => saves++,
    );
    await rebote.load();
    // Los que ya tenía la defensa se suman una sola vez.
    expect(progress.diamonds, 140);
    await rebote.load();
    expect(progress.diamonds, 140);

    await rebote.buy(ReboteUpgrade.strength);
    expect(progress.diamonds, 120);
    await rebote.finishRun(reward: 30, cleared: 5);
    expect(progress.diamonds, 150);
    expect(saves, 3);
  });
}
