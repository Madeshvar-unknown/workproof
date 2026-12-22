import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signature/signature.dart';
import 'package:workproof/core/constants/app_colors.dart';
import 'package:workproof/core/theme/app_theme.dart';
import 'package:workproof/ui/signature/signature_dialog.dart';

/// The acknowledgment copy, ink visibility, validation gates, and compact
/// viewport layout. Submission is not exercised here because it needs sqflite.
void main() {
  Future<void> pumpDialog(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const SignatureDialog(projectId: 'project-1'),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the exact acknowledgment text and required inputs', (
    tester,
  ) async {
    await pumpDialog(tester);

    expect(
      find.text(
        'I acknowledge that the work documented in this report was inspected '
        'and completed as described',
      ),
      findsOneWidget,
    );
    expect(find.text('Printed name *'), findsOneWidget);
    expect(find.byType(Signature), findsOneWidget);
    expect(find.text('Homeowner'), findsOneWidget);
    expect(find.text('Property Manager'), findsOneWidget);
    expect(find.text('Tenant'), findsOneWidget);
  });

  testWidgets('signature pen and exported ink contrast strongly with canvas', (
    tester,
  ) async {
    await pumpDialog(tester);

    final signature = tester.widget<Signature>(find.byType(Signature));
    final canvasLum = signature.backgroundColor.computeLuminance();
    final penLum = signature.controller.penColor.computeLuminance();
    final exportLum = (signature.controller.exportPenColor ??
            signature.controller.penColor)
        .computeLuminance();

    double contrastRatio(double l1, double l2) {
      final hi = l1 > l2 ? l1 : l2;
      final lo = l1 > l2 ? l2 : l1;
      return (hi + 0.05) / (lo + 0.05);
    }

    expect(signature.controller.penColor, AppColors.ink);
    expect(signature.controller.exportPenColor, AppColors.ink);
    expect(contrastRatio(canvasLum, penLum), greaterThan(7.0));
    expect(contrastRatio(canvasLum, exportLum), greaterThan(7.0));
    expect(signature.controller.strokeCap, StrokeCap.round);
    expect(signature.controller.strokeJoin, StrokeJoin.round);
  });

  testWidgets('refuses a signature without a printed name', (tester) async {
    await pumpDialog(tester);

    await tester.tap(find.text('Sign & Complete Job'));
    await tester.pump();

    expect(find.text('Printed name is required'), findsOneWidget);
  });

  testWidgets('refuses a printed name without a signature', (tester) async {
    await pumpDialog(tester);

    await tester.enterText(find.byType(TextFormField), 'Dana Whitfield');
    await tester.tap(find.text('Sign & Complete Job'));
    await tester.pump();

    expect(find.text('A signature is required.'), findsOneWidget);
  });

  testWidgets('drawing clears validation error and enables Clear button', (
    tester,
  ) async {
    await pumpDialog(tester, size: const Size(390, 844));

    final clearFinder = find.ancestor(
      of: find.text('Clear'),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    expect(
      tester.widget<ButtonStyleButton>(clearFinder).onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextFormField), 'Dana Whitfield');
    await tester.tap(find.text('Sign & Complete Job'));
    await tester.pump();
    expect(find.text('A signature is required.'), findsOneWidget);

    final pad = find.byType(Signature);
    final rect = tester.getRect(pad);
    final gesture = await tester.startGesture(rect.center - const Offset(30, 0));
    await gesture.moveTo(rect.center + const Offset(30, 10));
    await gesture.up();
    await tester.pump();

    expect(find.text('A signature is required.'), findsNothing);
    expect(
      tester.widget<ButtonStyleButton>(clearFinder).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(
      tester.widget<ButtonStyleButton>(clearFinder).onPressed,
      isNull,
    );
    expect(tester.widget<Signature>(pad).controller.isEmpty, isTrue);
  });

  testWidgets('renders cleanly on compact keyboard-height viewports', (
    tester,
  ) async {
    await pumpDialog(tester, size: const Size(360, 360));
    expect(tester.takeException(), isNull);
    expect(find.byType(Signature), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('Sign & Complete Job'), findsOneWidget);
  });

  testWidgets('gives a spacious signature pad on a standard portrait phone', (
    tester,
  ) async {
    await pumpDialog(tester, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    final padSize = tester.getSize(find.byType(Signature));
    expect(padSize.height, greaterThanOrEqualTo(300));
  });

  testWidgets('selected signer role chip uses white checkmark on accent fill', (
    tester,
  ) async {
    await pumpDialog(tester);

    final chipTheme = AppTheme.light.chipTheme;
    expect(chipTheme.checkmarkColor, AppColors.onAccent);
    expect(chipTheme.secondarySelectedColor, AppColors.accent);
  });
}
