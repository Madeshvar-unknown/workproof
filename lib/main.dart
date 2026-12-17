import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'ui/dashboard/dashboard_screen.dart';

void main() {
  runApp(const ProviderScope(child: WorkProofApp()));
}

/// Root widget: theme plus the dashboard. All data logic lives in
/// `lib/data`, `lib/services` and `lib/providers`.
class WorkProofApp extends StatelessWidget {
  const WorkProofApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'WorkProof',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: const DashboardScreen(),
  );
}
