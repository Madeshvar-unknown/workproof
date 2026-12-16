import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Create (or edit) a job. Owns its own validation and write so a failed save
/// keeps the typed input on screen instead of closing the dialog.
class NewProjectDialog extends ConsumerStatefulWidget {
  const NewProjectDialog({super.key, this.project});

  /// Null creates a new job; non-null edits that job.
  final ProjectModel? project;

  static Future<ProjectEditOutcome?> show(
    BuildContext context, {
    ProjectModel? project,
  }) => showDialog<ProjectEditOutcome>(
    context: context,
    builder: (context) => NewProjectDialog(project: project),
  );

  @override
  ConsumerState<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends ConsumerState<NewProjectDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _clientName;
  late final TextEditingController _clientPhone;
  late final TextEditingController _address;
  late final TextEditingController _workOrder;
  late final TextEditingController _notes;

  bool _saving = false;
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

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      title: Row(
        children: [
          Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.14),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.4),
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _isEditing ? Icons.edit_outlined : Icons.add_a_photo_outlined,
              size: 17,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(child: Text(_isEditing ? 'Edit job' : 'New job')),
          if (project != null) _ReportBadge(label: project.reportLabel),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (project != null && project.isSigned)
                  _RevisionWarning(revisionNumber: project.revisionNumber + 1),
                if (!_isEditing)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      border: Border.all(color: AppColors.outline),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.tag,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'A report number such as WP-0001 is assigned '
                            'automatically.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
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
                  _clientPhone,
                  label: 'Client phone',
                  hint: 'Optional — used for the report header',
                  keyboardType: TextInputType.phone,
                ),
                _field(
                  _address,
                  label: 'Job address',
                  hint: '142 Elm St, Unit 4B',
                  required: true,
                  capitalization: TextCapitalization.words,
                  helper: 'Printed on photos when GPS is unavailable.',
                ),
                _field(
                  _workOrder,
                  label: 'Work order / invoice #',
                  hint: 'Optional reference',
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
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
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
      actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onAccent,
                  ),
                )
              : Text(_isEditing ? 'Save changes' : 'Create job'),
        ),
      ],
    );
  }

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
          : TextInputAction.next,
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

class _ReportBadge extends StatelessWidget {
  const _ReportBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.surfaceRaised,
      border: Border.all(color: AppColors.outline),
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
        color: AppColors.accent,
      ),
    ),
  );
}

class _RevisionWarning extends StatelessWidget {
  const _RevisionWarning({required this.revisionNumber});

  final int revisionNumber;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0x1AF59E0B),
      border: Border.all(color: const Color(0x66F59E0B)),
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
