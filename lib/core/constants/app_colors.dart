import 'package:material_ui/material_ui.dart';

import '../../data/models/photo_model.dart';

/// Industrial, high-contrast dark palette.
///
/// Every color the app paints is defined here so the theme, the PDF preview and
/// the photo stage badges cannot drift apart.
abstract final class AppColors {
  /// App canvas — near-black steel.
  static const Color background = Color(0xFF0F141A);

  /// Cards, sheets and list surfaces.
  static const Color surface = Color(0xFF18202A);

  /// Raised surfaces: dialogs, menus, text fields.
  static const Color surfaceRaised = Color(0xFF202A36);

  /// Hairlines and borders.
  static const Color outline = Color(0xFF263240);

  /// Primary industrial accent — safety amber. Primary CTAs and active states
  /// only.
  static const Color accent = Color(0xFFF59E0B);

  /// Text/icon color that sits on top of [accent].
  static const Color onAccent = Color(0xFF0F141A);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  /// Signed / verified states — emerald.
  static const Color success = Color(0xFF10B981);
  static const Color danger = Color(0xFFEF4444);
  static const Color info = Color(0xFF38BDF8);

  /// Before / During / After stage badges.
  static const Color stageBefore = Color(0xFFF59E0B);
  static const Color stageDuring = Color(0xFF38BDF8);
  static const Color stageAfter = Color(0xFF10B981);

  /// Badge color for a photo's Before/During/After stage.
  static Color forStage(PhotoStage stage) => switch (stage) {
    PhotoStage.before => stageBefore,
    PhotoStage.during => stageDuring,
    PhotoStage.after => stageAfter,
  };
}
