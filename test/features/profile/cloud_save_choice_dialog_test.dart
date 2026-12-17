import 'package:bounce_ball/features/profile/presentation/cloud_save_choice_dialog.dart';
import 'package:bounce_ball/shared/widgets/dialogs/bounce_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(void Function(String?) onResult) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            final choice = await showDialog<String>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const CloudSaveChoiceDialog(
                spanish: true,
                deviceCoins: '1.2k',
                deviceArtworks: 3,
                cloudCoins: '91.5k',
                cloudArtworks: 15,
              ),
            );
            onResult(choice);
          },
          child: const Text('abrir'),
        ),
      ),
    ),
  ),
);

void main() {
  for (final screenWidth in [360.0, 390.0, 412.0]) {
    testWidgets('choice dialog fits a $screenWidth dp phone', (tester) async {
      tester.view.physicalSize = Size(screenWidth * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_host((_) {}));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Guardado local'), findsOneWidget);
      expect(find.text('Progreso de la nube'), findsOneWidget);
    });
  }

  testWidgets('cannot be closed without choosing', (tester) async {
    String? result = 'unset';
    await tester.pumpWidget(_host((value) => result = value));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.byType(BounceDialogCloseButton), findsNothing);
    expect(find.textContaining('91.5k'), findsOneWidget);
    expect(find.textContaining('15'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CloudSaveChoiceDialog), findsOneWidget);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(CloudSaveChoiceDialog), findsOneWidget);
    expect(result, 'unset');
  });

  testWidgets('returns the chosen save', (tester) async {
    String? result;
    await tester.pumpWidget(_host((value) => result = value));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progreso de la nube'));
    await tester.pumpAndSettle();
    expect(result, CloudSaveChoiceDialog.keepCloud);

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardado local'));
    await tester.pumpAndSettle();
    expect(result, CloudSaveChoiceDialog.keepLocal);
  });
}
