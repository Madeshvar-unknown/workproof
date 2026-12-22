import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/photo_model.dart';

/// One thumbnail tile in the workspace grid.
///
/// The tile is deliberately cheap: the thumbnail is decoded at its own width,
/// the stamped/original files are only read by the detail sheet.
class PhotoGridItem extends StatelessWidget {
  const PhotoGridItem({
    super.key,
    required this.photo,
    required this.onOpen,
    required this.onToggleStar,
  });

  final PhotoModel photo;
  final VoidCallback onOpen;
  final ValueChanged<bool> onToggleStar;

  @override
  Widget build(BuildContext context) {
    final stageColor = AppColors.forStage(photo.stage);

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        side: const BorderSide(color: AppColors.outline),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(photo.thumbPath),
            fit: BoxFit.cover,
            cacheWidth: 300,
            gaplessPlayback: true,
            errorBuilder: (context, _, _) => Container(
              color: AppColors.surfaceRaised,
              alignment: Alignment.center,
              child: const Icon(
                Icons.broken_image_outlined,
                color: AppColors.textMuted,
              ),
            ),
          ),
          // Keeps the stage chip and timestamp legible over bright photos.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xB3000000),
                ],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: _StageChip(
                            label: photo.stage.label,
                            color: stageColor,
                          ),
                        ),
                        const Spacer(),
                        // Keep the 32px badge crisp while giving the corner a
                        // slightly larger touch area for field use.
                        _StarButton(
                          starred: photo.includeInQuickReport,
                          onPressed: () =>
                              onToggleStar(!photo.includeInQuickReport),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        if (photo.note != null) ...[
                          _NoteBadge(note: photo.note!),
                          const SizedBox(width: 6),
                        ],
                        Icon(
                          Icons.schedule,
                          size: 12,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          DateFormatter.clockTime(
                            photo.capturedAt,
                            photo.timezoneOffsetMinutes,
                          ),
                          style: const TextStyle(
                            fontFeatures: AppTheme.tabularFigures,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: AppColors.onAccent,
      ),
    ),
  );
}

class _NoteBadge extends StatelessWidget {
  const _NoteBadge({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: note,
    child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(5),
      ),
      child: const Icon(Icons.notes, size: 11, color: Colors.white),
    ),
  );
}

class _StarButton extends StatelessWidget {
  const _StarButton({required this.starred, required this.onPressed});

  final bool starred;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: starred ? 'Remove from Quick Report' : 'Include in Quick Report',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, bottom: 8),
        child: Material(
          color: starred
              ? AppColors.accent.withValues(alpha: 0.92)
              : Colors.black.withValues(alpha: 0.45),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: 32,
              width: 32,
              child: Icon(
                starred ? Icons.star_rounded : Icons.star_border_rounded,
                size: 18,
                color: starred ? AppColors.onAccent : Colors.white,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
