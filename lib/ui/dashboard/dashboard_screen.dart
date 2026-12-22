import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/project_model.dart';
import '../../providers/project_providers.dart';
import '../../providers/subscription_providers.dart';
import '../paywall/paywall_sheet.dart';
import '../settings/settings_screen.dart';
import '../workspace/workspace_screen.dart';
import 'new_project_screen.dart';

/// Dashboard list filter.
enum _JobFilter {
  all('All'),
  active('Active'),
  signed('Signed');

  const _JobFilter(this.label);

  final String label;

  bool matches(ProjectModel project) => switch (this) {
    _JobFilter.all => true,
    _JobFilter.active => !project.isSigned,
    _JobFilter.signed => project.isSigned,
  };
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
    final subscription = ref.watch(subscriptionProvider).value;
    final paywallEnabled =
        subscription?.paywallEnabled ?? AppLimits.paywallEnabled;
    final isPro = subscription?.hasProAccess ?? !paywallEnabled;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: AppTheme.screenPadding,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('WorkProof'),
            const SizedBox(height: 3),
            Text(
              'Job photo & completion reports',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          if (paywallEnabled)
            _PlanChip(
              used: projects.length,
              limit: AppLimits.freeMaxProjects,
              isPro: isPro,
              onTap: _openPaywall,
            ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
          const SizedBox(width: 4),
        ],
      ),
      // The empty state already offers "Create your first job", so the FAB is
      // only shown once there is something to add to — or when the list failed
      // to load and the empty state cannot speak for the account.
      floatingActionButton: projectsAsync.hasValue && projects.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openEditor,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('New Job'),
            ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                8,
                AppTheme.screenPadding,
                0,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppTheme.controlHeight,
                ),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: 'Search jobs, clients, WP-0001',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    prefixIcon: const Icon(Icons.search, size: 20),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 42,
                      minHeight: 42,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 42,
                      minHeight: 42,
                    ),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close, size: 18),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(32, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                AppTheme.cardGap,
                AppTheme.screenPadding,
                0,
              ),
              child: _FilterTabs(
                counts: {
                  for (final filter in _JobFilter.values)
                    filter: projects.where(filter.matches).length,
                },
                selected: _filter,
                onChanged: (filter) => setState(() => _filter = filter),
              ),
            ),
            // Pro users see their plan in the header chip; free users only get a
            // banner once they are one job away from the limit.
            if (paywallEnabled &&
                projectsAsync.hasValue &&
                !isPro &&
                projects.length >= AppLimits.freeMaxProjects - 1)
              _FreeUsageNotice(
                used: projects.length,
                limit: AppLimits.freeMaxProjects,
                onUpgrade: _openPaywall,
              ),
            Expanded(child: _body(projectsAsync, projects)),
          ],
        ),
      ),
    );
  }

  Future<void> _openPaywall() async {
    final subscription = ref.read(subscriptionProvider).value;
    final paywallEnabled =
        subscription?.paywallEnabled ?? AppLimits.paywallEnabled;
    if (!paywallEnabled) return;
    if (subscription?.hasProAccess ?? false) return;
    final used = ref.read(projectListProvider).value?.length ?? 0;
    await PaywallSheet.show(
      context,
      reason: used >= AppLimits.freeMaxProjects
          ? PaywallReason.jobLimit
          : PaywallReason.generic,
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
        return _EmptyState(
          icon: Icons.search_off,
          title: 'No matching jobs',
          message: 'Try a different client name, address or report number.',
          actionLabel: 'Clear filters',
          onAction: () => setState(() {
            _search.clear();
            _filter = _JobFilter.all;
          }),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.screenPadding,
          14,
          AppTheme.screenPadding,
          108,
        ),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppTheme.cardGap),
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

  bool _matchesFilter(ProjectModel project) => _filter.matches(project);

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
      final subscription = ref.read(subscriptionProvider).value;
      final paywallEnabled =
          subscription?.paywallEnabled ?? AppLimits.paywallEnabled;
      final isPro = subscription?.hasProAccess ?? !paywallEnabled;
      final used = ref.read(projectListProvider).value?.length ?? 0;
      if (paywallEnabled && !isPro && used >= AppLimits.freeMaxProjects) {
        await PaywallSheet.show(context, reason: PaywallReason.jobLimit);
        return;
      }
    }

    final outcome = await NewProjectScreen.show(context, project: project);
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

/// Compact free-tier warning that appears only when the next job is the last
/// one (or it is already used). The large always-on meter is gone; the header
/// chip carries the standing `n/3 FREE` state.
class _FreeUsageNotice extends StatelessWidget {
  const _FreeUsageNotice({
    required this.used,
    required this.limit,
    required this.onUpgrade,
  });

  final int used;
  final int limit;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final atLimit = used >= limit;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.screenPadding,
        12,
        AppTheme.screenPadding,
        0,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
        decoration: BoxDecoration(
          color: AppColors.accentTint,
          borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  atLimit ? Icons.lock_outline : Icons.bolt_outlined,
                  size: 16,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$used of $limit Free Jobs Used',
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: onUpgrade,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(atLimit ? 'Unlock more' : 'Upgrade'),
                ),
              ],
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (used / limit).clamp(0.0, 1.0),
                minHeight: 3,
                backgroundColor: AppColors.surface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterTabs extends StatelessWidget {
  const _FilterTabs({
    required this.counts,
    required this.selected,
    required this.onChanged,
  });

  final Map<_JobFilter, int> counts;
  final _JobFilter selected;
  final ValueChanged<_JobFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: const BoxConstraints(minHeight: AppTheme.controlHeight),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            for (final filter in _JobFilter.values)
              Expanded(
                child: InkWell(
                  onTap: () => onChanged(filter),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOut,
                    constraints: const BoxConstraints(
                      minHeight: AppTheme.controlHeight - 6,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: filter == selected
                          ? AppColors.accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            filter.label,
                            maxLines: 1,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: filter == selected
                                  ? AppColors.onAccent
                                  : AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${counts[filter] ?? 0}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 11.5,
                              color: filter == selected
                                  ? AppColors.onAccent.withValues(alpha: 0.8)
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlanChip extends StatelessWidget {
  const _PlanChip({
    required this.used,
    required this.limit,
    required this.isPro,
    required this.onTap,
  });

  final int used;
  final int limit;
  final bool isPro;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isPro ? AppColors.accentText : AppColors.textSecondary;
    final label = isPro ? 'PRO' : '$used/$limit FREE';

    return Semantics(
      button: !isPro,
      label: isPro ? 'WorkProof Pro plan' : 'Free plan, upgrade',
      child: InkWell(
        onTap: isPro ? null : onTap,
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isPro ? AppColors.accentTint : Colors.transparent,
                border: Border.all(
                  color: isPro ? AppColors.accent : AppColors.outline,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPro ? Icons.workspace_premium : Icons.person_outline,
                    size: 13,
                    color: color,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _ReportNumber(number: project.reportNumber),
                        if (project.revisionNumber > 1)
                          _RevisionTag(revision: project.revisionNumber),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(signed: project.isSigned),
                  PopupMenuButton<_CardAction>(
                    tooltip: 'Job actions',
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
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
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  project.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  children: [
                    _IconLine(
                      icon: Icons.person_outline,
                      text: project.clientName,
                    ),
                    const SizedBox(height: 5),
                    _IconLine(
                      icon: Icons.place_outlined,
                      text: project.address,
                    ),
                    if (workOrder != null) ...[
                      const SizedBox(height: 5),
                      _IconLine(icon: Icons.tag, text: 'WO $workOrder'),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _PhotoCountPill(count: project.photoCount),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        'Updated ${DateFormatter.relative(project.updatedAt)}',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoCountPill extends StatelessWidget {
  const _PhotoCountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = count == 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        border: Border.all(color: AppColors.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            empty ? Icons.photo_camera_outlined : Icons.photo_library_outlined,
            size: 13,
            color: empty ? AppColors.textMuted : AppColors.textSecondary,
          ),
          const SizedBox(width: 5),
          Text(
            empty ? 'No photos' : '$count ${count == 1 ? 'photo' : 'photos'}',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.3,
              color: empty ? AppColors.textMuted : AppColors.textSecondary,
            ),
          ),
        ],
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
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      number,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontFeatures: AppTheme.tabularFigures,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: AppColors.accentText,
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
      color: AppColors.accentTint,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      'REV $revision',
      style: const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: AppColors.accentText,
      ),
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.signed});

  final bool signed;

  @override
  Widget build(BuildContext context) {
    final tint = signed ? AppColors.successTint : AppColors.accentTint;
    final color = signed ? AppColors.success : AppColors.accentText;
    final border = signed ? AppColors.success : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        border: Border.all(color: border.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(999),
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
            _EmptyIllustration(icon: icon),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 22),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A stacked set of tool tiles instead of a lone grey icon.
class _EmptyIllustration extends StatelessWidget {
  const _EmptyIllustration({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 104,
    width: 128,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          height: 88,
          width: 88,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.outline),
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        Icon(icon, size: 34, color: AppColors.accent),
        Positioned(
          left: 0,
          top: 8,
          child: _IllustrationBadge(
            icon: Icons.add_a_photo_outlined,
            color: AppColors.accent,
          ),
        ),
        Positioned(
          right: 0,
          bottom: 8,
          child: _IllustrationBadge(
            icon: Icons.check_rounded,
            color: AppColors.success,
          ),
        ),
        Positioned(
          right: 10,
          top: 0,
          child: _IllustrationBadge(
            icon: Icons.timer_outlined,
            color: AppColors.info,
            small: true,
          ),
        ),
      ],
    ),
  );
}

class _IllustrationBadge extends StatelessWidget {
  const _IllustrationBadge({
    required this.icon,
    required this.color,
    this.small = false,
  });

  final IconData icon;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    height: small ? 24 : 30,
    width: small ? 24 : 30,
    decoration: BoxDecoration(
      color: AppColors.surfaceRaised,
      border: Border.all(color: color.withValues(alpha: 0.45)),
      borderRadius: BorderRadius.circular(9),
      boxShadow: const [
        BoxShadow(color: AppColors.shadow, blurRadius: 6, offset: Offset(0, 1)),
      ],
    ),
    child: Icon(icon, size: small ? 13 : 16, color: color),
  );
}
