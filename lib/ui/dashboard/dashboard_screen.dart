import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/project_model.dart';
import '../../providers/project_providers.dart';
import '../../providers/subscription_providers.dart';
import '../paywall/paywall_sheet.dart';
import '../settings/settings_screen.dart';
import '../workspace/workspace_screen.dart';
import 'new_project_dialog.dart';

/// Dashboard list filter.
enum _JobFilter {
  all('All'),
  active('Active'),
  signed('Signed');

  const _JobFilter(this.label);

  final String label;
}

enum _CardAction { edit, delete }

/// Screen 1: every stored job, its report number, its acknowledgment state and
/// the free-tier job budget.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final TextEditingController _search = TextEditingController();
  _JobFilter _filter = _JobFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectListProvider);
    final projects = projectsAsync.value ?? const <ProjectModel>[];
    final isPro = ref.watch(subscriptionProvider).value?.isPro ?? false;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 70,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('WorkProof'),
            const SizedBox(height: 2),
            Text(
              'Job photo & completion reports',
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openEditor,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('New Job'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search jobs, clients, WP-0001',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SegmentedButton<_JobFilter>(
                expandedInsets: EdgeInsets.zero,
                showSelectedIcon: false,
                segments: [
                  for (final filter in _JobFilter.values)
                    ButtonSegment(value: filter, label: Text(filter.label)),
                ],
                selected: {_filter},
                onSelectionChanged: (selection) =>
                    setState(() => _filter = selection.first),
              ),
            ),
            if (projectsAsync.hasValue)
              _UsageMeter(used: projects.length, isPro: isPro),
            Expanded(child: _body(projectsAsync, projects)),
          ],
        ),
      ),
    );
  }

  Widget _body(
    AsyncValue<List<ProjectModel>> asyncProjects,
    List<ProjectModel> projects,
  ) => asyncProjects.when(
    data: (_) {
      final visible = _visible(projects);
      if (projects.isEmpty) {
        return _EmptyState(
          icon: Icons.photo_camera_outlined,
          title: 'No jobs yet',
          message:
              'Document a job with Before, During and After photos, then '
              'attach the PDF to your invoice.',
          actionLabel: 'Create your first job',
          onAction: _openEditor,
        );
      }
      if (visible.isEmpty) {
        return const _EmptyState(
          icon: Icons.search_off,
          title: 'No matching jobs',
          message: 'Try a different client name, address or report number.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 108),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final project = visible[index];
          return _ProjectCard(
            project: project,
            onOpen: () => _openWorkspace(project),
            onEdit: () => _openEditor(project: project),
            onDelete: () => _confirmDelete(project),
          );
        },
      );
    },
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (error, _) => _EmptyState(
      icon: Icons.error_outline,
      title: 'Jobs could not be loaded',
      message: '$error',
      actionLabel: 'Try again',
      onAction: () => ref.invalidate(projectListProvider),
    ),
  );

  List<ProjectModel> _visible(List<ProjectModel> projects) {
    final query = _search.text.trim().toLowerCase();
    return [
      for (final project in projects)
        if (_matchesFilter(project) && _matchesQuery(project, query)) project,
    ];
  }

  bool _matchesFilter(ProjectModel project) => switch (_filter) {
    _JobFilter.all => true,
    _JobFilter.active => !project.isSigned,
    _JobFilter.signed => project.isSigned,
  };

  bool _matchesQuery(ProjectModel project, String query) {
    if (query.isEmpty) return true;
    return [
      project.reportNumber,
      project.name,
      project.clientName,
      project.address,
      project.workOrder ?? '',
      project.notes ?? '',
    ].any((field) => field.toLowerCase().contains(query));
  }

  Future<void> _openWorkspace(ProjectModel project) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkspaceScreen(projectId: project.id),
      ),
    );
  }

  Future<void> _openSettings() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  Future<void> _openEditor({ProjectModel? project}) async {
    if (project == null) {
      final isPro = ref.read(subscriptionProvider).value?.isPro ?? false;
      final used = ref.read(projectListProvider).value?.length ?? 0;
      if (!isPro && used >= AppLimits.freeMaxProjects) {
        await PaywallSheet.show(context, reason: PaywallReason.jobLimit);
        return;
      }
    }

    final outcome = await NewProjectDialog.show(context, project: project);
    if (outcome == null || !mounted) return;

    final revision = outcome.revokedRevision;
    if (revision != null) {
      _snack(
        'Report modified (Rev #$revision). Client acknowledgment was cleared '
        'and must be re-signed.',
      );
      return;
    }
    _snack(
      project == null
          ? 'Job ${outcome.project.reportNumber} created.'
          : 'Job ${outcome.project.reportNumber} updated.',
    );
  }

  Future<void> _confirmDelete(ProjectModel project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${project.reportNumber}?'),
        content: Text(
          '"${project.name}" and all of its photos, stamped copies and client '
          'acknowledgment are removed from this device. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete job'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await ref.read(projectListProvider.notifier).deleteProject(project.id);
      if (!mounted) return;
      _snack('Job ${project.reportNumber} deleted.');
    } catch (error) {
      if (!mounted) return;
      _snack('Could not delete the job: $error');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _UsageMeter extends StatelessWidget {
  const _UsageMeter({required this.used, required this.isPro});

  final int used;
  final bool isPro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = AppLimits.freeMaxProjects;
    final remaining = limit - used;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.outline),
          borderRadius: BorderRadius.circular(10),
        ),
        child: isPro
            ? Row(
                children: [
                  const Icon(
                    Icons.workspace_premium,
                    size: 16,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'WorkProof Pro',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text('Unlimited jobs', style: theme.textTheme.labelSmall),
                ],
              )
            : Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '$used of $limit Free Jobs Used',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        remaining > 0 ? '$remaining left' : 'Free limit reached',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (used / limit).clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor: AppColors.surfaceRaised,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final ProjectModel project;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final workOrder = project.workOrder;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ReportNumber(number: project.reportNumber),
                  if (project.revisionNumber > 1) ...[
                    const SizedBox(width: 6),
                    _RevisionTag(revision: project.revisionNumber),
                  ],
                  const Spacer(),
                  _StatusBadge(signed: project.isSigned),
                  PopupMenuButton<_CardAction>(
                    tooltip: 'Job actions',
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    splashRadius: 18,
                    icon: const Icon(Icons.more_vert),
                    onSelected: (action) => switch (action) {
                      _CardAction.edit => onEdit(),
                      _CardAction.delete => onDelete(),
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _CardAction.edit,
                        child: _MenuRow(
                          icon: Icons.edit_outlined,
                          label: 'Edit job',
                        ),
                      ),
                      const PopupMenuItem(
                        value: _CardAction.delete,
                        child: _MenuRow(
                          icon: Icons.delete_outline,
                          label: 'Delete job',
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  project.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 8),
              _IconLine(icon: Icons.person_outline, text: project.clientName),
              const SizedBox(height: 3),
              _IconLine(icon: Icons.place_outlined, text: project.address),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.schedule,
                    size: 13,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Updated ${DateFormatter.relative(project.updatedAt)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (workOrder != null) ...[
                    const Spacer(),
                    Flexible(
                      child: Text(
                        'WO $workOrder',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportNumber extends StatelessWidget {
  const _ReportNumber({required this.number});

  final String number;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.surfaceRaised,
      border: Border.all(color: AppColors.outline),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      number,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: AppColors.accent,
      ),
    ),
  );
}

class _RevisionTag extends StatelessWidget {
  const _RevisionTag({required this.revision});

  final int revision;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0x1AF59E0B),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      'REV $revision',
      style: const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: AppColors.accent,
      ),
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.signed});

  final bool signed;

  @override
  Widget build(BuildContext context) {
    final color = signed ? AppColors.success : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 6,
            width: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            signed ? 'SIGNED' : 'ACTIVE',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: color ?? AppColors.textSecondary),
      const SizedBox(width: 10),
      Text(label, style: TextStyle(color: color)),
    ],
  );
}

class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 14, color: AppColors.textMuted),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.outline),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 26, color: AppColors.accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
