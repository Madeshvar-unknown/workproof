import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/project_model.dart';
import '../../providers/project_providers.dart';

/// What a create/edit submission produced, so the dashboard can announce a
/// revoked acknowledgment.
class ProjectEditOutcome {
  const ProjectEditOutcome({required this.project, this.revokedRevision});

  final ProjectModel project;
  final int? revokedRevision;
}

/// Create (or edit) a job on its own full-screen route.
///
/// A sheet would fight the keyboard on a small phone: the required fields come
/// first, the optional ones fold away, and the primary action stays pinned to
/// the bottom edge. The screen owns its validation and write so a failed save
/// keeps the typed input instead of dismissing.
class NewProjectScreen extends ConsumerStatefulWidget {
  const NewProjectScreen({super.key, this.project});

  /// Null creates a new job; non-null edits that job.
  final ProjectModel? project;

  static Future<ProjectEditOutcome?> show(
    BuildContext context, {
    ProjectModel? project,
  }) => Navigator.of(context).push<ProjectEditOutcome>(
    MaterialPageRoute<ProjectEditOutcome>(
      fullscreenDialog: true,
      builder: (_) => NewProjectScreen(project: project),
    ),
  );

  @override
  ConsumerState<NewProjectScreen> createState() => _NewProjectScreenState();
}

class _NewProjectScreenState extends ConsumerState<NewProjectScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _clientName;
  late final TextEditingController _clientPhone;
  late final TextEditingController _address;
  late final TextEditingController _workOrder;
  late final TextEditingController _notes;

  bool _saving = false;
  bool _showOptional = false;
  String? _error;

  bool get _isEditing => widget.project != null;

  @override
  void initState() {
    super.initState();
    final project = widget.project;
    _name = TextEditingController(text: project?.name ?? '');
    _clientName = TextEditingController(text: project?.clientName ?? '');
    _clientPhone = TextEditingController(text: project?.clientPhone ?? '');
    _address = TextEditingController(text: project?.address ?? '');
    _workOrder = TextEditingController(text: project?.workOrder ?? '');
    _notes = TextEditingController(text: project?.notes ?? '');
    // An existing job usually already carries optional detail worth seeing.
    _showOptional = [
      _clientPhone,
      _workOrder,
      _notes,
    ].any((controller) => controller.text.trim().isNotEmpty);
  }

  @override
  void dispose() {
    _name.dispose();
    _clientName.dispose();
    _clientPhone.dispose();
    _address.dispose();
    _workOrder.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final notifier = ref.read(projectListProvider.notifier);
    try {
      final ProjectEditOutcome outcome;
      final current = widget.project;

      if (current == null) {
        final created = await notifier.createProject(
          name: _name.text,
          clientName: _clientName.text,
          address: _address.text,
          clientPhone: _clientPhone.text,
          workOrder: _workOrder.text,
          notes: _notes.text,
        );
        outcome = ProjectEditOutcome(project: created);
      } else {
        final result = await notifier.updateProject(
          current.copyWith(
            name: _name.text.trim(),
            clientName: _clientName.text.trim(),
            clientPhone: _clientPhone.text.trim(),
            address: _address.text.trim(),
            workOrder: _workOrder.text.trim(),
            notes: _notes.text.trim(),
          ),
        );
        outcome = ProjectEditOutcome(
          project: result.project,
          revokedRevision: result.revokedRevision,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(outcome);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save the job. $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: _saving ? null : _cancel),
        title: Text(_isEditing ? 'Edit job' : 'New job'),
        actions: [
          if (project != null) ...[
            _ReportBadge(label: project.reportLabel),
            const SizedBox(width: AppTheme.screenPadding),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.screenPadding,
                    4,
                    AppTheme.screenPadding,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (project != null && project.isSigned)
                        _RevisionWarning(
                          revisionNumber: project.revisionNumber + 1,
                        ),
                      if (!_isEditing)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            'A report number such as WP-0001 is assigned '
                            'automatically.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      _field(
                        _name,
                        label: 'Job name',
                        hint: 'Unit 4B bathroom leak repair',
                        required: true,
                        autofocus: !_isEditing,
                        capitalization: TextCapitalization.words,
                      ),
                      _field(
                        _clientName,
                        label: 'Client name',
                        hint: 'Dana Whitfield',
                        required: true,
                        capitalization: TextCapitalization.words,
                      ),
                      _field(
                        _address,
                        label: 'Job address',
                        hint: '142 Elm St, Unit 4B',
                        required: true,
                        capitalization: TextCapitalization.words,
                        helper: 'Printed on photos when GPS is unavailable.',
                        isLast: !_showOptional,
                      ),
                      const SizedBox(height: 20),
                      _OptionalDetailsToggle(
                        expanded: _showOptional,
                        filledCount: [
                          _clientPhone,
                          _workOrder,
                          _notes,
                        ].where((c) => c.text.trim().isNotEmpty).length,
                        onTap: () =>
                            setState(() => _showOptional = !_showOptional),
                      ),
                      if (_showOptional) ...[
                        const SizedBox(height: 14),
                        _field(
                          _clientPhone,
                          label: 'Client phone',
                          hint: 'Used for the report header',
                          keyboardType: TextInputType.phone,
                        ),
                        _field(
                          _workOrder,
                          label: 'Work order / invoice #',
                          hint: 'Reference from your own paperwork',
                          capitalization: TextCapitalization.characters,
                        ),
                        _field(
                          _notes,
                          label: 'Work completed summary',
                          hint: 'What was repaired, replaced or cleaned.',
                          capitalization: TextCapitalization.sentences,
                          maxLines: 4,
                          isLast: true,
                        ),
                      ],
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            _SubmitBar(
              saving: _saving,
              label: _isEditing ? 'Save changes' : 'Create job',
              onSubmit: _submit,
              onCancel: _cancel,
            ),
          ],
        ),
      ),
    );
  }

  void _cancel() => Navigator.of(context).pop();

  Widget _field(
    TextEditingController controller, {
    required String label,
    String? hint,
    String? helper,
    bool required = false,
    bool autofocus = false,
    bool isLast = false,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.sentences,
  }) => Padding(
    padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
    child: TextFormField(
      controller: controller,
      autofocus: autofocus,
      maxLines: maxLines,
      keyboardType:
          keyboardType ?? (maxLines > 1 ? TextInputType.multiline : null),
      textCapitalization: capitalization,
      textInputAction: maxLines > 1
          ? TextInputAction.newline
          : (isLast ? TextInputAction.done : TextInputAction.next),
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
      ),
      validator: required
          ? (value) => (value == null || value.trim().isEmpty)
                ? '$label is required'
                : null
          : null,
    ),
  );
}

/// Folded section for the three fields a job can ship without.
class _OptionalDetailsToggle extends StatelessWidget {
  const _OptionalDetailsToggle({
    required this.expanded,
    required this.filledCount,
    required this.onTap,
  });

  final bool expanded;
  final int filledCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusControl),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Optional details',
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (filledCount > 0 && !expanded) ...[
              const SizedBox(width: 8),
              Text(
                '$filledCount added',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pinned primary action. Stays above the keyboard and never scrolls away.
class _SubmitBar extends StatelessWidget {
  const _SubmitBar({
    required this.saving,
    required this.label,
    required this.onSubmit,
    required this.onCancel,
  });

  final bool saving;
  final String label;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.outline)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.screenPadding,
          10,
          AppTheme.screenPadding,
          10,
        ),
        child: Row(
          children: [
            TextButton(
              onPressed: saving ? null : onCancel,
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: saving ? null : onSubmit,
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onAccent,
                        ),
                      )
                    : Text(label),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReportBadge extends StatelessWidget {
  const _ReportBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.surfaceRaised,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontFeatures: AppTheme.tabularFigures,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
        color: AppColors.accentText,
      ),
    ),
  );
}

class _RevisionWarning extends StatelessWidget {
  const _RevisionWarning({required this.revisionNumber});

  final int revisionNumber;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.accentTint,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.edit_note, size: 18, color: AppColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'This job is signed. Saving changes clears the client '
            'acknowledgment and creates Rev $revisionNumber.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}
