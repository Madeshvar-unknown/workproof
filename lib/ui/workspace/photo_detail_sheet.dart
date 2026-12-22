import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/photo_model.dart';
import '../../providers/photo_providers.dart';

/// What the sheet did, so the workspace can announce it after the sheet closes
/// (a SnackBar inside a modal bottom sheet would be hidden behind it).
class PhotoSheetResult {
  const PhotoSheetResult({required this.message, this.revokedRevision});

  final String message;
  final int? revokedRevision;
}

/// Full-height viewer for one photo: stamped or original image, the metadata
/// that was burned into it, its note, and a delete action.
class PhotoDetailSheet extends ConsumerStatefulWidget {
  const PhotoDetailSheet({
    super.key,
    required this.projectId,
    required this.photo,
  });

  final String projectId;
  final PhotoModel photo;

  static Future<PhotoSheetResult?> show(
    BuildContext context, {
    required String projectId,
    required PhotoModel photo,
  }) => showModalBottomSheet<PhotoSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: PhotoDetailSheet(projectId: projectId, photo: photo),
    ),
  );

  @override
  ConsumerState<PhotoDetailSheet> createState() => _PhotoDetailSheetState();
}

class _PhotoDetailSheetState extends ConsumerState<PhotoDetailSheet> {
  late final TextEditingController _note = TextEditingController(
    text: widget.photo.note ?? '',
  );
  late String _savedNote = widget.photo.note ?? '';
  bool _showOriginal = false;
  bool _noteDirty = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _note.addListener(_onNoteChanged);
  }

  @override
  void dispose() {
    _note
      ..removeListener(_onNoteChanged)
      ..dispose();
    super.dispose();
  }

  void _onNoteChanged() {
    final dirty = _note.text.trim() != _savedNote;
    if (dirty != _noteDirty) setState(() => _noteDirty = dirty);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = widget.photo;
    final stageColor = AppColors.forStage(photo.stage);
    final stageTextColor = photo.stage == PhotoStage.before
        ? AppColors.accentText
        : stageColor;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardOpen = viewInsetsBottom > 0;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showFullPreview = !keyboardOpen;
          final showCompactPreview =
              keyboardOpen && constraints.maxHeight >= 360;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: photo.stage == PhotoStage.before
                            ? AppColors.accentTint
                            : stageColor.withValues(alpha: 0.14),
                        border: Border.all(
                          color: stageColor.withValues(alpha: 0.45),
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        photo.stage.label.toUpperCase(),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: stageTextColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        DateFormatter.friendlyDateTime(
                          photo.capturedAt,
                          photo.timezoneOffsetMinutes,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              if (showFullPreview || showCompactPreview) ...[
                if (showFullPreview)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceRaised,
                        border: Border.all(color: AppColors.outline),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusCard,
                        ),
                      ),
                      child: InteractiveViewer(
                        maxScale: 4,
                        child: Image.file(
                          File(
                            _showOriginal
                                ? photo.originalPath
                                : photo.stampedPath,
                          ),
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (context, _, _) => const Center(
                            child: Text(
                              'Photo file is missing on this device.',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    height: 92,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceRaised,
                      border: Border.all(color: AppColors.outline),
                      borderRadius: BorderRadius.circular(
                        AppTheme.radiusControl,
                      ),
                    ),
                    child: Image.file(
                      File(
                        _showOriginal ? photo.originalPath : photo.stampedPath,
                      ),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (context, _, _) => const Center(
                        child: Text(
                          'Photo file is missing on this device.',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: SegmentedButton<bool>(
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Stamped'),
                        icon: Icon(Icons.verified_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Original'),
                        icon: Icon(Icons.image_outlined, size: 16),
                      ),
                    ],
                    selected: {_showOriginal},
                    onSelectionChanged: (selection) =>
                        setState(() => _showOriginal = selection.first),
                  ),
                ),
              ],
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.screenPadding,
                    12,
                    AppTheme.screenPadding,
                    16,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceRaised,
                        border: Border.all(color: AppColors.outline),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusControl,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _MetaLine(
                            icon: Icons.place_outlined,
                            text: photo.address ?? 'Address not recorded',
                          ),
                          const SizedBox(height: 7),
                          _MetaLine(
                            icon: Icons.my_location,
                            text: _locationText(photo),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _note,
                      minLines: 2,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Photo note',
                        hintText: 'What does this photo show?',
                        helperText: 'Printed under the photo in the report.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_error != null) ...[
                      Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.danger,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: _busy ? null : _delete,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Delete photo'),
                        ),
                        FilledButton(
                          onPressed: _busy || !_noteDirty ? null : _saveNote,
                          child: Text(_busy ? 'Saving…' : 'Save note'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// `Device location: 34.0522 N, 118.2437 W (±8m)` or why it is missing.
  static String _locationText(PhotoModel photo) {
    if (!photo.hasCoordinates) {
      return photo.locationStatus == LocationStatus.denied
          ? 'Device location: permission denied'
          : 'Device location: unavailable (indoor or offline)';
    }

    final latitude = photo.latitude!;
    final longitude = photo.longitude!;
    final lat =
        '${latitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
        '${latitude < 0 ? 'S' : 'N'}';
    final lng =
        '${longitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
        '${longitude < 0 ? 'W' : 'E'}';
    final accuracy = photo.locationAccuracyM;
    final tolerance = accuracy == null ? '' : ' (±${accuracy.round()}m)';

    return 'Device location: $lat, $lng$tolerance';
  }

  Future<void> _saveNote() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final revoked = await ref
          .read(photoListProvider(widget.projectId).notifier)
          .updateNote(widget.photo.id, _note.text);
      if (!mounted) return;
      _savedNote = _note.text.trim();
      Navigator.of(context).pop(
        PhotoSheetResult(
          message: 'Photo note saved.',
          revokedRevision: revoked,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not save the note: $error';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this photo?'),
        content: const Text(
          'The original, the stamped copy and the thumbnail are removed from '
          'this device. This cannot be undone.',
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
            child: const Text('Delete photo'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final revoked = await ref
          .read(photoListProvider(widget.projectId).notifier)
          .deletePhoto(widget.photo.id);
      if (!mounted) return;
      Navigator.of(context).pop(
        PhotoSheetResult(message: 'Photo deleted.', revokedRevision: revoked),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete the photo: $error';
      });
    }
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 15, color: AppColors.textMuted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppColors.textSecondary),
        ),
      ),
    ],
  );
}
