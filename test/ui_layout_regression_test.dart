import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workproof/core/theme/app_theme.dart';
import 'package:workproof/data/models/photo_model.dart';
import 'package:workproof/data/models/project_model.dart';
import 'package:workproof/providers/photo_providers.dart';
import 'package:workproof/providers/project_providers.dart';
import 'package:workproof/providers/subscription_providers.dart';
import 'package:workproof/ui/dashboard/dashboard_screen.dart';
import 'package:workproof/ui/paywall/paywall_sheet.dart';
import 'package:workproof/ui/workspace/photo_detail_sheet.dart';
import 'package:workproof/ui/workspace/workspace_screen.dart';

class _FakeProjects extends ProjectListNotifier {
  _FakeProjects(this.projects);

  final List<ProjectModel> projects;

  @override
  Future<List<ProjectModel>> build() async => projects;
}

class _FakePhotos extends PhotoListNotifier {
  _FakePhotos(super.projectId, this.photos);

  final List<PhotoModel> photos;

  @override
  Future<List<PhotoModel>> build() async => photos;
}

class _FakeSubscription extends SubscriptionNotifier {
  _FakeSubscription(this.initial);

  final SubscriptionState initial;

  @override
  Future<SubscriptionState> build() async => initial;
}

ProjectModel _sampleProject({int revision = 12, String number = 'WP-10002'}) =>
    ProjectModel(
      id: 'job-1',
      reportNumber: number,
      name: 'Unit 4B bathroom leak repair',
      clientName: 'Dana Whitfield',
      address: '142 Elm St, Unit 4B',
      status: ProjectStatus.active,
      revisionNumber: revision,
      photoCount: 14,
      createdAtUtc: 0,
      updatedAtUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
    );

PhotoModel _samplePhoto() => const PhotoModel(
  id: 'photo-1',
  projectId: 'job-1',
  stage: PhotoStage.before,
  originalPath: 'missing_orig.jpg',
  stampedPath: 'missing_stamped.jpg',
  thumbPath: 'missing_thumb.jpg',
  capturedAtUtc: 1700000000000,
  timezoneOffsetMinutes: 0,
  address: '142 Elm St, Unit 4B',
);

void main() {
  testWidgets(
    'dashboard handles 360px layout, revision badge, and clear filters',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectListProvider.overrideWith(
              () => _FakeProjects([_sampleProject()]),
            ),
            subscriptionProvider.overrideWith(
              () => _FakeSubscription(const SubscriptionState()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('WP-10002'), findsOneWidget);
      expect(find.text('REV 12'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'no-match-query');
      await tester.pumpAndSettle();

      expect(find.text('No matching jobs'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();

      expect(find.text('WP-10002'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('workspace tabs and action dock fit cleanly at 360px width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectListProvider.overrideWith(
            () => _FakeProjects([_sampleProject()]),
          ),
          photoListProvider('job-1').overrideWith(
            () => _FakePhotos('job-1', [_samplePhoto()]),
          ),
          subscriptionProvider.overrideWith(
            () => _FakeSubscription(const SubscriptionState()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const WorkspaceScreen(projectId: 'job-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final tabBar = find.byType(TabBar);
    expect(
      find.descendant(of: tabBar, matching: find.text('BEFORE')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tabBar, matching: find.text('DURING')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tabBar, matching: find.text('AFTER')),
      findsOneWidget,
    );
    expect(find.text('Sign Off'), findsOneWidget);
    expect(find.text('Capture Photo'), findsOneWidget);
  });

  testWidgets('photo detail sheet stays usable with keyboard open at 360px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => PhotoDetailSheet.show(
                    context,
                    projectId: 'job-1',
                    photo: _samplePhoto(),
                  ),
                  child: const Text('open photo'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open photo'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Photo note'), findsOneWidget);
    final sheetScrollable = find
        .descendant(
          of: find.descendant(
            of: find.byType(PhotoDetailSheet),
            matching: find.byType(ListView),
          ),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Save note'),
      120,
      scrollable: sheetScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Save note'), findsOneWidget);
    expect(find.text('Delete photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paywall fits cleanly at 360px width', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          subscriptionProvider.overrideWith(
            () => _FakeSubscription(const SubscriptionState()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: PaywallSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Unlock WorkProof Pro'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('hides paywall UI and unlocks jobs when paywallEnabled is false', (
    tester,
  ) async {
    final projects = [
      for (var i = 1; i <= 3; i++)
        ProjectModel(
          id: 'job-$i',
          reportNumber: 'WP-000$i',
          name: 'Job $i',
          clientName: 'Client $i',
          address: '$i Elm St',
          status: ProjectStatus.active,
          revisionNumber: 1,
          createdAtUtc: 0,
          updatedAtUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectListProvider.overrideWith(() => _FakeProjects(projects)),
          subscriptionProvider.overrideWith(
            () => _FakeSubscription(
              const SubscriptionState(paywallEnabled: false),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Free Jobs Used'), findsNothing);
    expect(find.textContaining('FREE'), findsNothing);
    expect(find.text('PRO'), findsNothing);

    await tester.tap(find.text('New Job'));
    await tester.pumpAndSettle();

    expect(find.text('New job'), findsOneWidget);
    expect(find.text('Unlock WorkProof Pro'), findsNothing);
  });
}
