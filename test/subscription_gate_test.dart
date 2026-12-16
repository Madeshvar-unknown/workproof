import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workproof/core/constants/app_limits.dart';
import 'package:workproof/core/theme/app_theme.dart';
import 'package:workproof/data/models/project_model.dart';
import 'package:workproof/providers/project_providers.dart';
import 'package:workproof/providers/subscription_providers.dart';
import 'package:workproof/services/subscription_service.dart';
import 'package:workproof/ui/dashboard/dashboard_screen.dart';
import 'package:workproof/ui/paywall/paywall_sheet.dart';

class _FakeProjects extends ProjectListNotifier {
  _FakeProjects(this.projects);

  final List<ProjectModel> projects;

  @override
  Future<List<ProjectModel>> build() async => projects;
}

class _FakeSubscription extends SubscriptionNotifier {
  _FakeSubscription(this.initial);

  final SubscriptionState initial;

  @override
  Future<SubscriptionState> build() async => initial;
}

ProjectModel _project(int index) => ProjectModel(
  id: 'job-$index',
  reportNumber: 'WP-000$index',
  name: 'Job $index',
  clientName: 'Client $index',
  address: '$index Elm St',
  status: ProjectStatus.active,
  revisionNumber: 1,
  createdAtUtc: 0,
  updatedAtUtc: 0,
);

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required int jobs,
  required bool isPro,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        projectListProvider.overrideWith(
          () => _FakeProjects([for (var i = 1; i <= jobs; i++) _project(i)]),
        ),
        subscriptionProvider.overrideWith(
          () => _FakeSubscription(
            SubscriptionState(
              purchasedPro: isPro,
              purchasesConfigured: true,
            ),
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const DashboardScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a free user at the 3-job limit gets the paywall', (tester) async {
    await _pumpDashboard(
      tester,
      jobs: AppLimits.freeMaxProjects,
      isPro: false,
    );

    expect(find.text('3 of 3 Free Jobs Used'), findsOneWidget);

    await tester.tap(find.text('New Job'));
    await tester.pumpAndSettle();

    expect(find.text('Unlock WorkProof Pro'), findsOneWidget);
    expect(
      find.textContaining('used all 3 free jobs'),
      findsOneWidget,
    );
    // The create dialog must never open behind the paywall.
    expect(find.text('New job'), findsNothing);
  });

  testWidgets('Pro users see the badge and can create another job', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      jobs: AppLimits.freeMaxProjects,
      isPro: true,
    );

    expect(find.text('WorkProof Pro'), findsOneWidget);
    expect(find.textContaining('Free Jobs Used'), findsNothing);

    await tester.tap(find.text('New Job'));
    await tester.pumpAndSettle();

    expect(find.text('New job'), findsOneWidget);
    expect(find.text('Unlock WorkProof Pro'), findsNothing);
  });

  testWidgets('the paywall lists both plans and degrades without billing', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          subscriptionProvider.overrideWith(
            () => _FakeSubscription(const SubscriptionState()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => PaywallSheet.show(context),
                  child: const Text('open paywall'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open paywall'));
    await tester.pumpAndSettle();

    expect(find.text('Unlock WorkProof Pro'), findsOneWidget);
    expect(find.text(r'$39.99'), findsOneWidget);
    expect(find.text(r'$4.99'), findsOneWidget);
    expect(find.textContaining('Save 33%'), findsOneWidget);
    expect(find.text('Restore Purchases'), findsOneWidget);

    final restore = find.text('Restore Purchases');
    await tester.ensureVisible(restore);
    await tester.pumpAndSettle();
    await tester.tap(restore);
    await tester.pumpAndSettle();

    expect(
      find.text(SubscriptionService.unavailableMessage),
      findsOneWidget,
    );
  });
}
