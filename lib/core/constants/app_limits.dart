/// Fixed product limits.
///
/// These are compile-time constants on purpose: the tier table and the
/// Quick Report layout are part of the product contract, not configuration.
abstract final class AppLimits {
  /// Free tier: maximum number of stored jobs (PLAN.md §6).
  static const int freeMaxProjects = 3;

  /// A Quick (1-page) report shows at most four starred photos.
  static const int quickReportMaxPhotos = 4;

  /// Auto-starring takes at most this many photos per Before/After stage,
  /// which is what keeps the automatic selection inside [quickReportMaxPhotos].
  static const int quickReportPerStage = 2;

  /// Decimal places used when printing device-reported coordinates.
  static const int coordinateDecimals = 4;

  /// Controls whether subscription gates, paywall UI, and free-tier PDF
  /// watermarks are enforced. Defaults to `false` during testing so every
  /// feature can be evaluated without a paid plan; pass
  /// `--dart-define=ENABLE_PAYWALL=true` (or change the default) to re-enable.
  static const bool paywallEnabled = bool.fromEnvironment(
    'ENABLE_PAYWALL',
    defaultValue: false,
  );
}
