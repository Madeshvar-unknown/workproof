import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/file_helper.dart';
import '../../data/models/business_profile_model.dart';
import '../../data/models/photo_model.dart';
import '../../data/models/project_model.dart';
import '../../providers/photo_providers.dart';
import '../../providers/project_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../services/location_service.dart';
import '../../services/pdf_report_service.dart';
import '../../services/photo_stamp_service.dart';
import '../paywall/paywall_sheet.dart';
import '../signature/signature_dialog.dart';
import 'photo_detail_sheet.dart';
import 'photo_grid_item.dart';

/// Screen 2: the Before / During / After photo workspace for one job.
///
/// Capture never waits for the network or for location: the picker returns a
/// file, location resolution is bounded, and the stamping runs in an isolate.
class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key, required this.projectId});

  final String projectId;

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: PhotoStage.values.length,
    vsync: this,
  );
  final ImagePicker _picker = ImagePicker();

  /// Last known job, kept while the project list reloads after a photo edit so
  /// the app bar does not fall back to a "job not found" state.
  ProjectModel? _cachedProject;

  bool _saving = false;
  bool _exporting = false;
  bool _locationRationaleShown = false;

  PhotoStage get _stage => PhotoStage.values[_tabs.index];

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = ref.watch(projectByIdProvider(widget.projectId));
    if (current != null) _cachedProject = current;
    final project = current ?? _cachedProject;

    final photosAsync = ref.watch(photoListProvider(widget.projectId));
    final grouped = ref.watch(groupedPhotosProvider(widget.projectId));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          project?.reportNumber ?? 'Job',
          style: theme.textTheme.titleMedium?.copyWith(
            fontFamily: 'monospace',
            fontFeatures: AppTheme.tabularFigures,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            color: AppColors.accentText,
          ),
        ),
        actions: [
          // While the job is unsigned the dock belongs to the sign-off CTA, so
          // exporting stays reachable from the header.
          if (project != null && !project.isSigned)
            IconButton(
              tooltip: 'Export PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: _exporting || _saving ? null : _export,
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (project != null) _ProjectHeader(project: project),
            if (project != null &&
                project.revisionNumber > 1 &&
                !project.isSigned)
              _RevisionNotice(revision: project.revisionNumber),
            if (_saving) const _ProgressBar(label: 'Stamping photo…'),
            if (_exporting) const _ProgressBar(label: 'Building PDF report…'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                12,
                AppTheme.screenPadding,
                6,
              ),
              child: _StageTabs(
                controller: _tabs,
                counts: {
                  for (final stage in PhotoStage.values)
                    stage: grouped[stage]?.length ?? 0,
                },
              ),
            ),
            Expanded(
              child: photosAsync.when(
                data: (_) => TabBarView(
                  controller: _tabs,
                  children: [
                    for (final stage in PhotoStage.values)
                      _stageGrid(stage, grouped[stage] ?? const []),
                  ],
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _EmptyStage(
                  title: 'Photos could not be loaded',
                  message: '$error',
                  actionLabel: 'Try again',
                  onAction: () => ref
                      .read(photoListProvider(widget.projectId).notifier)
                      .reload(),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _ActionDock(
        signed: project?.isSigned ?? false,
        busy: _saving || _exporting,
        onCapture: _capture,
        onSignOff: _openSignature,
        onExport: _export,
      ),
    );
  }

  Widget _stageGrid(PhotoStage stage, List<PhotoModel> photos) {
    if (photos.isEmpty) {
      return _EmptyStage(
        title: 'No ${stage.label} photos yet',
        message:
            'Document this stage while you are on site. Tap Capture Photo to '
            'shoot. Location is optional and never blocks a save.',
        actionLabel: _saving ? null : 'Add photo',
        onAction: _saving ? null : _capture,
      );
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(photoListProvider(widget.projectId).notifier).reload(),
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.screenPadding,
          10,
          AppTheme.screenPadding,
          24,
        ),
        physics: const AlwaysScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: photos.length,
        itemBuilder: (context, index) {
          final photo = photos[index];
          return PhotoGridItem(
            photo: photo,
            onOpen: () => _openPhoto(photo),
            onToggleStar: (starred) => _setStarred(photo, starred),
          );
        },
      ),
    );
  }

  /// Opens the on-glass acknowledgment. A job needs at least one photo before
  /// the client can sign it off; the repository enforces the rest.
  Future<void> _openSignature() async {
    final project = _cachedProject;
    if (project == null || project.isSigned) return;

    final photos = ref.read(photoListProvider(widget.projectId)).value;
    if (photos == null) {
      _snack('Photos are still loading. Try again in a moment.');
      return;
    }
    if (photos.isEmpty) {
      _snack('Add at least one photo before the client acknowledgment.');
      return;
    }

    final signed = await SignatureDialog.show(
      context,
      projectId: widget.projectId,
    );
    if (!mounted || signed != true) return;
    _snack('Client acknowledgment saved. ${project.reportNumber} is complete.');
  }

  /// Renders the PDF on device, writes it under the job, then hands the file to
  /// the native share sheet. The file stays on disk, so a share that the user
  /// cancels can be repeated from the same report.
  Future<void> _export() async {
    final project = _cachedProject;
    if (project == null || _exporting || _saving) return;

    final photos = ref.read(photoListProvider(widget.projectId)).value;
    if (photos == null) {
      _snack('Photos are still loading. Try again in a moment.');
      return;
    }
    if (photos.isEmpty) {
      _snack('Add at least one photo before exporting a report.');
      return;
    }

    final subscription = ref.read(subscriptionProvider).value;
    final paywallEnabled =
        subscription?.paywallEnabled ?? AppLimits.paywallEnabled;
    final isPro = subscription?.hasProAccess ?? !paywallEnabled;
    final mode = await _chooseReportMode(
      project,
      photos,
      isPro: isPro,
      paywallEnabled: paywallEnabled,
    );
    if (!mounted || mode == null) return;
    if (paywallEnabled && mode == ReportMode.full && !isPro) {
      await PaywallSheet.show(context, reason: PaywallReason.fullReport);
      return;
    }

    final business =
        ref.read(businessProfileProvider).value ?? BusinessProfileModel.empty;

    setState(() => _exporting = true);
    try {
      final file = await const PdfReportService().export(
        PdfReportData(
          project: project,
          photos: photos,
          business: business,
          mode: mode,
          showExactGps: business.includeGpsOnPdf,
          isPro: isPro,
        ),
      );
      if (!mounted) return;

      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          title: '${project.name} · ${project.clientName} (${project.reportNumber})',
          subject: '${project.name} · ${project.clientName} (${project.reportNumber})',
          text:
              '${mode.label} for ${project.name} — ${project.clientName} (${project.reportNumber}).',
        ),
      );
      if (!mounted) return;
      if (result.status == ShareResultStatus.unavailable) {
        _snack('No app on this device can receive the PDF.');
      }
    } catch (error) {
      debugPrint('PDF export failed: $error');
      if (!mounted) return;
      _snack('Could not build the PDF report. Try again.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<ReportMode?> _chooseReportMode(
    ProjectModel project,
    List<PhotoModel> photos, {
    required bool isPro,
    required bool paywallEnabled,
  }) {
    final starred = quickReportPhotos(photos).length;
    final showProLock = paywallEnabled && !isPro;
    final gpsNote =
        ref.read(businessProfileProvider).value?.includeGpsOnPdf ?? true;
    return showModalBottomSheet<ReportMode>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Export report', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(project.reportLabel, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(ReportMode.quick.label),
                  subtitle: Text(
                    '1 page · $starred of ${AppLimits.quickReportMaxPhotos} '
                    'highlight photos',
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ReportMode.quick),
                ),
                ListTile(
                  leading: Icon(
                    showProLock
                        ? Icons.lock_outline
                        : Icons.collections_outlined,
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          ReportMode.full.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (showProLock) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'PRO',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.onAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    showProLock
                        ? '${photos.length} photos · Upgrade to unlock full '
                              'documentation'
                        : '${photos.length} photos · Before, During and After',
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ReportMode.full),
                ),
                const Divider(height: 24),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    [
                      if (showProLock)
                        'The Quick Summary is free; Full Reports and '
                            'watermark-free PDFs need WorkProof Pro.',
                      if (!project.isSigned)
                        'This job is not signed yet: the report prints blank '
                            'signature lines.',
                      if (starred == 0)
                        'No photos are starred, so the Quick Summary will have '
                            'no highlight photos.',
                      gpsNote
                          ? 'Exact GPS coordinates are included.'
                          : 'Exact coordinates are hidden per your Business '
                                'Profile.',
                    ].join(' '),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPhoto(PhotoModel photo) async {
    final result = await PhotoDetailSheet.show(
      context,
      projectId: widget.projectId,
      photo: photo,
    );
    if (!mounted || result == null) return;

    final revision = result.revokedRevision;
    _snack(revision == null ? result.message : _revokedMessage(revision));
  }

  Future<void> _setStarred(PhotoModel photo, bool starred) async {
    try {
      final changed = await ref
          .read(photoListProvider(widget.projectId).notifier)
          .setStarred(photo.id, starred);
      if (!mounted) return;
      if (!changed) {
        _snack(
          'Quick Report is full (${AppLimits.quickReportMaxPhotos} photos). '
          'Unstar another photo first.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      _snack('Could not update the Quick Report selection: $error');
    }
  }

  /// Camera → bounded location lookup → isolate stamping → database row.
  ///
  /// Any failure after the capture is cleaned up: the three files are deleted
  /// and no row is written, so the grid never shows a broken thumbnail.
  Future<void> _capture() async {
    final project = _cachedProject;
    if (project == null || _saving) return;

    // The stage the user was looking at when they tapped Add photo; the picker
    // can outlive a tab change.
    final stage = _stage;

    if (!_locationRationaleShown &&
        !await LocationService.hasForegroundPermission()) {
      if (!mounted) return;
      _locationRationaleShown = true;
      await _showLocationRationale();
      if (!mounted) return;
    }

    XFile? capture;
    try {
      capture = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 88,
      );
    } catch (error) {
      if (!mounted) return;
      _snack('Camera is not available on this device: $error');
      return;
    }
    if (capture == null) return;

    setState(() => _saving = true);

    final photoId = const Uuid().v4();
    var createdPaths = const <String>[];

    try {
      final bytes = await capture.readAsBytes();
      final fix = await LocationService().resolve(
        projectAddress: project.address,
      );
      final request = await PhotoStampService.prepare(
        photoId: photoId,
        projectId: widget.projectId,
        projectName: project.name,
        stage: stage,
        jobAddress: project.address,
        imageBytes: bytes,
        capturedAtUtc: DateTime.now().toUtc(),
        timezoneOffsetMinutes: DateFormatter.currentOffsetMinutes(),
        address: fix.address,
        addressSource: fix.addressSource,
        locationStatus: fix.status,
        latitude: fix.latitude,
        longitude: fix.longitude,
        accuracyM: fix.accuracyM,
      );
      createdPaths = [
        request.originalPath,
        request.stampedPath,
        request.thumbPath,
      ];

      final output = await const PhotoStampService().process(request);
      final revoked = await ref
          .read(photoListProvider(widget.projectId).notifier)
          .addPhoto(output, request);

      if (!mounted) return;
      _snack(
        revoked == null
            ? '${stage.label} photo saved.'
            : _revokedMessage(revoked),
      );
    } catch (error) {
      debugPrint('Photo capture failed: $error');
      for (final path in createdPaths) {
        try {
          await FileHelper.deleteFileIfExists(path);
        } catch (_) {
          // Best effort: a leftover file is invisible to the grid.
        }
      }
      if (!mounted) return;
      _snack('Could not save the photo. Try again.');
    } finally {
      try {
        await File(capture.path).delete();
      } catch (_) {
        // The picker's cache copy is not needed once we have stored ours.
      }
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Explain why the app asks for location before the system dialog appears.
  /// The photo is saved either way.
  Future<void> _showLocationRationale() => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Add device location to photos?'),
      content: const Text(
        'WorkProof asks for foreground location so each photo can print the '
        'device-reported address and coordinates. Location is optional: if you '
        'decline, photos still save and use the job address you entered.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Continue'),
        ),
      ],
    ),
  );

  String _revokedMessage(int revision) =>
      'Report modified (Rev #$revision). Client acknowledgment was cleared '
      'and must be re-signed.';

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LinearProgressIndicator(minHeight: 3),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

class _RevisionNotice extends StatelessWidget {
  const _RevisionNotice({required this.revision});

  final int revision;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: BoxDecoration(
      color: AppColors.accentTint,
      border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        const Icon(Icons.history, size: 16, color: AppColors.accentText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Revision $revision · the client acknowledgment must be re-signed '
            'after these edits.',
            style: const TextStyle(fontSize: 11.5, color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

class _EmptyStage extends StatelessWidget {
  const _EmptyStage({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 64,
              width: 64,
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.outline),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.photo_camera_outlined,
                size: 28,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 18),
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

/// Job identity above the stage tabs: name, client and acknowledgment state.
class _ProjectHeader extends StatelessWidget {
  const _ProjectHeader({required this.project});

  final ProjectModel project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppTheme.screenPadding,
        2,
        AppTheme.screenPadding,
        14,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.outline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline,
                      size: 13,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        project.clientName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (project.revisionNumber > 1) ...[
                      const SizedBox(width: 8),
                      Text(
                        'REV ${project.revisionNumber}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          color: AppColors.accentText,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _JobStatusBadge(signed: project.isSigned),
        ],
      ),
    );
  }
}

class _JobStatusBadge extends StatelessWidget {
  const _JobStatusBadge({required this.signed});

  final bool signed;

  @override
  Widget build(BuildContext context) {
    final tint = signed ? AppColors.successTint : AppColors.accentTint;
    final color = signed ? AppColors.success : AppColors.accentText;
    final border = signed ? AppColors.success : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint,
        border: Border.all(color: border.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            signed ? Icons.verified_outlined : Icons.circle,
            size: signed ? 13 : 7,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            signed ? 'SIGNED' : 'ACTIVE',
            style: TextStyle(
              fontSize: 9.5,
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

/// Segmented BEFORE / DURING / AFTER control with a count per stage.
class _StageTabs extends StatelessWidget {
  const _StageTabs({required this.controller, required this.counts});

  final TabController controller;
  final Map<PhotoStage, int> counts;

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
      child: TabBar(
        controller: controller,
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.tab,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        indicator: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(10),
        ),
        overlayColor: WidgetStatePropertyAll(
          AppColors.accent.withValues(alpha: 0.08),
        ),
        labelColor: AppColors.onAccent,
        unselectedLabelColor: AppColors.textSecondary,
        labelStyle: theme.textTheme.labelMedium?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
        ),
        unselectedLabelStyle: theme.textTheme.labelMedium?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
        ),
        tabs: [
          for (final stage in PhotoStage.values)
            Tab(
              height: AppTheme.controlHeight - 6,
              child: _StageTabLabel(
                label: stage.label.toUpperCase(),
                count: counts[stage] ?? 0,
              ),
            ),
        ],
      ),
    );
  }
}

class _StageTabLabel extends StatelessWidget {
  const _StageTabLabel({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    // TabBar resolves the selected/unselected label color into the ambient
    // text style, so the count pill inherits the same ink either way.
    final color =
        DefaultTextStyle.of(context).style.color ?? AppColors.textMuted;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, maxLines: 1),
          const SizedBox(width: 5),
          Container(
            constraints: const BoxConstraints(minWidth: 18),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: Text(
              '$count',
              style: TextStyle(
                fontFeatures: AppTheme.tabularFigures,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Docked action bar: capture is primary, sign-off or export is secondary.
class _ActionDock extends StatelessWidget {
  const _ActionDock({
    required this.signed,
    required this.busy,
    required this.onCapture,
    required this.onSignOff,
    required this.onExport,
  });

  final bool signed;
  final bool busy;
  final VoidCallback onCapture;
  final VoidCallback onSignOff;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.screenPadding,
          10,
          AppTheme.screenPadding,
          12,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.outline)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: OutlinedButton.icon(
                onPressed: busy ? null : (signed ? onExport : onSignOff),
                icon: Icon(
                  signed ? Icons.picture_as_pdf_outlined : Icons.draw_outlined,
                  size: 18,
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(signed ? 'Export PDF' : 'Sign Off', maxLines: 1),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: FilledButton.icon(
                onPressed: busy ? null : onCapture,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(busy ? 'Working…' : 'Capture Photo', maxLines: 1),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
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
