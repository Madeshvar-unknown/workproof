import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signature/signature.dart';
import 'package:workproof/core/theme/app_theme.dart';
import 'package:workproof/ui/signature/signature_dialog.dart';

/// The acknowledgment copy and the two required inputs. Submission is not
/// exercised here because it would need sqflite; the validation gates are.
void main() {
  Future<void> pumpDialog(WidgetTester tester) async {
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
}
