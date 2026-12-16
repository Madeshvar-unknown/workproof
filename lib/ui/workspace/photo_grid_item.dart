import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/photo_model.dart';

/// One 300px thumbnail in the workspace grid.
///
/// The card is deliberately cheap: the thumbnail is decoded at its own width,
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
    final theme = Theme.of(context);
    final stageColor = AppColors.forStage(photo.stage);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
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
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: stageColor.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        photo.stage.label,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: AppColors.onAccent,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: _StarButton(
                      starred: photo.includeInQuickReport,
                      onPressed: () =>
                          onToggleStar(!photo.includeInQuickReport),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule,
                    size: 12,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    DateFormatter.clockTime(
                      photo.capturedAt,
                      photo.timezoneOffsetMinutes,
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (photo.note != null) ...[
                    const Spacer(),
                    const Icon(
                      Icons.notes,
                      size: 13,
                      color: AppColors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarButton extends StatelessWidget {
  const _StarButton({required this.starred, required this.onPressed});

  final bool starred;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: starred ? 'Remove from Quick Report' : 'Include in Quick Report',
    onPressed: onPressed,
    iconSize: 20,
    visualDensity: VisualDensity.compact,
    style: IconButton.styleFrom(
      backgroundColor: AppColors.background.withValues(alpha: 0.55),
      foregroundColor: starred ? AppColors.accent : Colors.white,
    ),
    icon: Icon(starred ? Icons.star_rounded : Icons.star_border_rounded),
  );
}
