import 'package:material_ui/material_ui.dart';

import '../../data/models/photo_model.dart';

/// Neutral field-service palette: a light canvas, white cards, hairline borders
/// and one industrial accent reserved for primary actions and active states.
///
/// Every color the app paints is defined here so the theme, the sheets and the
/// photo stage badges cannot drift apart.
abstract final class AppColors {
  /// App canvas — crisp neutral, no blue cast.
  static const Color background = Color(0xFFF7F8FA);

  /// Cards, sheets and the app bar surface.
  static const Color surface = Color(0xFFFFFFFF);

  /// Inset fills: text fields, chips, quiet panels.
  static const Color surfaceRaised = Color(0xFFF1F3F5);

  /// Hairlines and borders. One pixel, never a nested box.
  static const Color outline = Color(0xFFE4E7EC);

  /// Primary industrial accent — safety orange. Primary CTAs, active
  /// indicators and the report number only.
  static const Color accent = Color(0xFFEA580C);

  /// Darker safety orange for small text and icons sitting on light or tinted
  /// surfaces (WCAG AA contrast >= 4.5:1 on [surface] and [accentTint]).
  static const Color accentText = Color(0xFFC2410C);

  /// Text/icon color that sits on top of [accent].
  static const Color onAccent = Color(0xFFFFFFFF);

  /// Pale accent wash for tints and revision notices.
  static const Color accentTint = Color(0xFFFDEEE4);

  static const Color textPrimary = Color(0xFF18181B);
  static const Color textSecondary = Color(0xFF52525B);
  static const Color textMuted = Color(0xFF71717A);

  /// Signed / verified states — deep emerald so it reads on white.
  static const Color success = Color(0xFF047857);
  static const Color successTint = Color(0xFFE6F5EF);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerTint = Color(0xFFFDECEC);
  static const Color info = Color(0xFF2563EB);

  /// Ink for the client signature: dark enough to scan, never the canvas.
  static const Color ink = Color(0xFF111827);

  /// Soft card lift, used instead of a second border.
  static const Color shadow = Color(0x14101828);

  /// Before / During / After stage badges.
  static const Color stageBefore = Color(0xFFEA580C);
  static const Color stageDuring = Color(0xFF2563EB);
  static const Color stageAfter = Color(0xFF047857);

  /// Badge color for a photo's Before/During/After stage.
  static Color forStage(PhotoStage stage) => switch (stage) {
    PhotoStage.before => stageBefore,
    PhotoStage.during => stageDuring,
    PhotoStage.after => stageAfter,
  };
}
