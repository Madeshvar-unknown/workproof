import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signature/signature.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/project_providers.dart';

/// Full-screen capture of the client's on-glass acknowledgment.
///
/// Returns `true` once the job has been marked completed, or `null`/`false`
/// when the contractor backs out. The dialog owns validation and the PNG export;
/// the repository owns the revision-numbered filename and the row transition.
class SignatureDialog extends ConsumerStatefulWidget {
  const SignatureDialog({super.key, required this.projectId});

  final String projectId;

  static Future<bool?> show(
    BuildContext context, {
    required String projectId,
  }) => Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => SignatureDialog(projectId: projectId),
    ),
  );

  @override
  ConsumerState<SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends ConsumerState<SignatureDialog> {
  static const List<String> _roles = [
    'Homeowner',
    'Property Manager',
    'Tenant',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _signature = SignatureController(
    penColor: AppColors.background,
    exportPenColor: AppColors.background,
    penStrokeWidth: 3,
  );

  String? _role;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _signature.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_signature.isEmpty) {
      setState(() => _error = 'A signature is required.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final png = await _signature.toPngBytes();
      if (png == null) {
        throw StateError('The signature could not be captured.');
      }

      await ref
          .read(projectListProvider.notifier)
          .signProject(
            projectId: widget.projectId,
            signerName: _name.text,
            signerRole: _role,
            signaturePng: png,
            signedAtUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
          );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not save the acknowledgment. $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Client Acknowledgment'),
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The fields scroll; the pad and the actions stay pinned so the
            // signature is always reachable while the keyboard is open.
            final padHeight = (constraints.maxHeight - 210)
                .clamp(96.0, 210.0)
                .toDouble();

            return Form(
              key: _formKey,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              border: Border.all(color: AppColors.outline),
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusControl,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.gavel_outlined,
                                      size: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      'CLIENT ACKNOWLEDGMENT',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 9.5,
                                            letterSpacing: 1,
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  'I acknowledge that the work documented in '
                                  'this report was inspected and completed as '
                                  'described',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              labelText: 'Printed name *',
                              hintText: 'Full legal name of the signer',
                            ),
                            validator: (value) =>
                                (value == null || value.trim().isEmpty)
                                ? 'Printed name is required'
                                : null,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'SIGNER ROLE (OPTIONAL)',
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final role in _roles)
                                ChoiceChip(
                                  label: Text(role),
                                  selected: _role == role,
                                  onSelected: _busy
                                      ? null
                                      : (selected) => setState(
                                          () => _role = selected ? role : null,
                                        ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Text(
                                'SIGNATURE *',
                                style: theme.textTheme.labelSmall,
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _signature.clear(),
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('Clear'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Container(
                      height: padHeight,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: _error != null
                              ? AppColors.danger
                              : AppColors.outline,
                          width: _error != null ? 1.6 : 1,
                        ),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusControl,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x40000000),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Signature(
                              controller: _signature,
                              height: padHeight,
                              backgroundColor: Colors.white,
                            ),
                          ),
                          // Baseline and hint make the pad read as a paper
                          // sign-off card; both ignore touches.
                          Positioned(
                            left: 18,
                            right: 18,
                            bottom: 32,
                            child: IgnorePointer(
                              child: Container(
                                height: 1,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 18,
                            bottom: 12,
                            child: IgnorePointer(
                              child: Text(
                                'Sign above line',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 9.5,
                                  letterSpacing: 0.6,
                                  color: const Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 14,
                            bottom: 10,
                            child: IgnorePointer(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 11,
                                    color: const Color(0xFF94A3B8),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Use a finger or stylus',
                                    style: theme.textTheme.labelSmall
                                        ?.copyWith(
                                          fontSize: 9.5,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.onAccent,
                                    ),
                                  )
                                : const Text('Sign & Complete Job'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
