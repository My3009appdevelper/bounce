import 'package:bounce_ball/features/gacha/domain/floor_orbs.dart';
import 'package:bounce_ball/features/gacha/domain/gacha.dart';
import 'package:bounce_ball/features/gacha/presentation/orb_dialog.dart';
import 'package:bounce_ball/features/home/domain/home_simulation.dart';
import 'package:bounce_ball/shared/widgets/wood_plaque_text_form_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lo que hace queda centrado aunque quepa en un renglón', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = .4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final ball = HomeSpecialBall(
      floorId: 'fruit-shop',
      level: 1,
      orb: OrbPull(definition: floorOrbById('fruit-shop')!, copies: 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOrbDetails(context, ball),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    // Sin el dibujo cargado, la placa no tiene tamaño.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pumpAndSettle();

    final field = find.byType(WoodPlaqueTextFormField);
    final text = tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    final boxes = text.renderEditable.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: text.textEditingValue.text.length,
      ),
    );
    final middle = text.renderEditable
        .localToGlobal(Offset(0, (boxes.first.top + boxes.last.bottom) / 2))
        .dy;
    final plaque = tester.getCenter(
      find.descendant(of: field, matching: find.byType(Image)),
    );

    expect(middle, closeTo(plaque.dy, 2));
  });
}
