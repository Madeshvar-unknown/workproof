import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/business_profile_model.dart';
import '../../providers/settings_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../services/branding_service.dart';

/// Business identity printed on every report header, plus the default PDF
/// location preference. Everything is stored on the device.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(businessProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: profile.when(
          data: (value) => _BusinessProfileForm(profile: value),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Settings could not be loaded',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$error',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => ref.invalidate(businessProfileProvider),
                    child: const Text('Try again'),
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

/// The stored company logo preview.
///
/// The image is saved to a fixed path, so Flutter would keep serving the cached
/// bitmap for that path after a replacement. The key carries the file's stamp on
/// disk, which makes every overwrite decode again.
class CompanyLogoPreview extends StatelessWidget {
  const CompanyLogoPreview({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => Container(
    height: 96,
    width: 108,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.outline),
      borderRadius: BorderRadius.circular(AppTheme.radiusControl),
    ),
    child: Image.file(
      File(path),
      key: ValueKey(BrandingService.imageKey(path)),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Center(
        child: Text(
          'Logo file is missing',
          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
        ),
      ),
    ),
  );
}

class _BusinessProfileForm extends ConsumerStatefulWidget {
  const _BusinessProfileForm({required this.profile});

  final BusinessProfileModel profile;

  @override
  ConsumerState<_BusinessProfileForm> createState() =>
      _BusinessProfileFormState();
}

class _BusinessProfileFormState extends ConsumerState<_BusinessProfileForm> {
  late final TextEditingController _businessName = TextEditingController(
    text: widget.profile.businessName,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.profile.phone,
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.profile.email,
  );
  late final TextEditingController _license = TextEditingController(
    text: widget.profile.licenseNumber,
  );

  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  bool _saving = false;
  bool _logoBusy = false;
  String? _error;

  @override
  void dispose() {
    _businessName.dispose();
    _phone.dispose();
    _email.dispose();
    _license.dispose();
    super.dispose();
  }

  bool get _busy => _saving || _logoBusy;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // Read the live profile rather than the widget's copy: a logo removal
      // publishes a new value, and saving must never write the old path back.
      final current = ref.read(businessProfileProvider).value ?? widget.profile;
      await ref
          .read(businessProfileProvider.notifier)
          .save(
            current.copyWith(
              businessName: _businessName.text,
              phone: _phone.text,
              email: _email.text,
              licenseNumber: _license.text,
            ),
          );
      if (!mounted) return;
      _snack('Business profile saved.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not save the profile. $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Gallery only: no camera or storage permission is needed because the
  /// system picker hands back one file.
  Future<void> _pickLogo() async {
    if (_logoBusy) return;
    setState(() {
      _logoBusy = true;
      _error = null;
    });

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (picked == null) return;

      await ref
          .read(businessProfileProvider.notifier)
          .setLogo(await picked.readAsBytes());
      if (!mounted) return;
      _snack('Company logo updated.');
    } catch (error) {
      if (!mounted) return;
      _snack('Could not set the logo: $error');
    } finally {
      if (mounted) setState(() => _logoBusy = false);
    }
  }

  Future<void> _clearLogo() async {
    if (_logoBusy) return;
    setState(() => _logoBusy = true);

    try {
      await ref.read(businessProfileProvider.notifier).clearLogo();
      if (!mounted) return;
      _snack('Company logo removed.');
    } catch (error) {
      if (!mounted) return;
      _snack('Could not remove the logo: $error');
    } finally {
      if (mounted) setState(() => _logoBusy = false);
    }
  }

  Future<void> _setIncludeGps(bool value) async {
    if (_busy) return;
    try {
      await ref
          .read(businessProfileProvider.notifier)
          .setIncludeGpsOnPdf(value);
    } catch (error) {
      if (!mounted) return;
      _snack('Could not save the PDF preference: $error');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final logoPath = widget.profile.logoPath;

    return Column(
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                10,
                AppTheme.screenPadding,
                24,
              ),
              children: [
                const _SectionHeader(
                  icon: Icons.business_center_outlined,
                  title: 'BUSINESS PROFILE',
                  detail:
                      'Printed in the report header, next to the timestamped job '
                      'photos and the client acknowledgment.',
                ),
                const SizedBox(height: 12),
                _field(
                  _businessName,
                  label: 'Business name',
                  hint: 'Elm Handyman Services',
                  required: true,
                  capitalization: TextCapitalization.words,
                ),
                _field(
                  _phone,
                  label: 'Phone',
                  hint: 'Optional',
                  keyboardType: TextInputType.phone,
                  capitalization: TextCapitalization.none,
                ),
                _field(
                  _email,
                  label: 'Email',
                  hint: 'Optional',
                  keyboardType: TextInputType.emailAddress,
                  capitalization: TextCapitalization.none,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return null;
                    return text.contains('@')
                        ? null
                        : 'Enter a valid email address';
                  },
                ),
                _field(
                  _license,
                  label: 'License / registration number',
                  hint: 'Optional — printed under the business name',
                  capitalization: TextCapitalization.characters,
                  isLast: true,
                ),
                const SizedBox(height: 18),
                _LogoUploadArea(
                  logoPath: logoPath,
                  busy: _logoBusy,
                  onPick: _busy ? null : _pickLogo,
                  onClear: _busy ? null : _clearLogo,
                ),
                const SizedBox(height: 22),
                const _SectionHeader(
                  icon: Icons.picture_as_pdf_outlined,
                  title: 'PDF PREFERENCES',
                  detail:
                      'What the generated Job Report prints about where the work '
                      'happened.',
                ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile(
                    value: widget.profile.includeGpsOnPdf,
                    onChanged: _busy ? null : _setIncludeGps,
                    activeThumbColor: AppColors.accent,
                    secondary: const Icon(Icons.my_location, size: 20),
                    title: const Text('Include exact GPS on PDF'),
                    subtitle: const Text(
                      'On by default. The report prints the device-reported '
                      'coordinates; when off, only the address is printed.',
                    ),
                  ),
                ),
                if (kDebugMode && AppLimits.paywallEnabled) ...[
                  const SizedBox(height: 22),
                  const _SectionHeader(
                    icon: Icons.science_outlined,
                    title: 'DEVELOPER',
                    detail:
                        'Debug builds only. Never shipped to the Play Store.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      value:
                          ref
                              .watch(subscriptionProvider)
                              .value
                              ?.debugOverride ??
                          false,
                      onChanged: (value) => ref
                          .read(subscriptionProvider.notifier)
                          .setDebugPro(value),
                      activeThumbColor: AppColors.accent,
                      secondary: const Icon(Icons.science_outlined, size: 20),
                      title: const Text('Demo Pro entitlement'),
                      subtitle: const Text(
                        'Debug builds only. Unlocks unlimited jobs, Full Reports and '
                        'watermark-free PDFs without a Play Store purchase.',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        _SaveBar(saving: _saving, error: _error, onSave: _busy ? null : _save),
      ],
    );
  }

  Widget _field(
    TextEditingController controller, {
    required String label,
    String? hint,
    bool required = false,
    bool isLast = false,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.sentences,
    String? Function(String?)? validator,
  }) => Padding(
    padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        hintText: hint,
      ),
      validator:
          validator ??
          (required
              ? (value) => (value == null || value.trim().isEmpty)
                    ? '$label is required'
                    : null
              : null),
    ),
  );
}

/// Small-caps section heading with a rule and a one-line promise of what the
/// section controls.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: AppColors.accent),
            const SizedBox(width: 7),
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                letterSpacing: 1.1,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(detail, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// One dashed drop target: the preview and the "choose logo" affordance are the
/// same control, so the screen never asks the user to look in two places.
class _LogoUploadArea extends StatelessWidget {
  const _LogoUploadArea({
    required this.logoPath,
    required this.busy,
    required this.onPick,
    required this.onClear,
  });

  final String? logoPath;
  final bool busy;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = logoPath;

    return Semantics(
      button: true,
      label: path == null ? 'Choose company logo' : 'Change company logo',
      child: CustomPaint(
        foregroundPainter: const _DashedBorderPainter(
          color: AppColors.outline,
          radius: AppTheme.radiusControl,
        ),
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusControl),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPick,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
              child: Row(
                children: [
                  if (path == null)
                    Container(
                      height: 96,
                      width: 108,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceRaised,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 24,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'NO LOGO',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    CompanyLogoPreview(path: path),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Company logo', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 3),
                        Text(
                          'PNG or JPEG · printed on every report.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (busy)
                              const SizedBox(
                                height: 14,
                                width: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              const Icon(
                                Icons.image_outlined,
                                size: 16,
                                color: AppColors.accentText,
                              ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                path == null ? 'Choose logo' : 'Change logo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontSize: 12.5,
                                  color: AppColors.accentText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (path != null)
                    IconButton(
                      tooltip: 'Remove logo',
                      onPressed: onClear,
                      iconSize: 18,
                      color: AppColors.textMuted,
                      icon: const Icon(Icons.close),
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

/// Rounded dashed hairline. Drawn in the foreground so the container fill
/// cannot paint over the inside half of the stroke.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const double _dash = 5;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += _dash + _gap) {
        canvas.drawPath(metric.extractPath(start, start + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// Pinned save action, so "Save settings" is reachable without scrolling.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.saving,
    required this.error,
    required this.onSave,
  });

  final bool saving;
  final String? error;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null) ...[
                Text(
                  error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: onSave,
                child: saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onAccent,
                        ),
                      )
                    : const Text('Save settings'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
