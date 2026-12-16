import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workproof/main.dart';

/// Smoke test: the root widget builds with the industrial theme and shows the
/// dashboard shell. The job list itself needs the sqflite plugin, so it lands in
/// its error state here — which is the intended offline-safe fallback.
void main() {
  testWidgets('dashboard shell renders without a database', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: WorkProofApp()));
    await tester.pump();

    expect(find.text('WorkProof'), findsOneWidget);
    expect(find.text('New Job'), findsOneWidget);
    expect(find.text('Search jobs, clients, WP-0001'), findsOneWidget);

    // No sqflite plugin in the test VM, so the list must degrade gracefully.
    await tester.pump();
    expect(find.text('Jobs could not be loaded'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
