import 'package:bounce_ball/shared/widgets/dialogs/bounce_dialog.dart';
import 'package:bounce_ball/shared/widgets/wood_plaque_text_form_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final screenWidth in [360.0, 390.0, 412.0]) {
    testWidgets('name plaque fits a $screenWidth dp phone dialog', (
      tester,
    ) async {
      tester.view.physicalSize = Size(screenWidth * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: BounceAlertDialog(
                title: const Text('Perfil'),
                maxWidth: 430,
                scrollable: true,
                content: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: WoodPlaqueTextFormField(
                      fieldKey: const ValueKey('name'),
                      controller: TextEditingController(text: 'Player'),
                      plaqueType: WoodPlaqueTextFormFieldType.longRectangle,
                      decoration: const InputDecoration(
                        helperText: 'Los demás jugadores podrán verlo.',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
