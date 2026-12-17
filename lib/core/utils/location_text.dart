import '../constants/app_limits.dart';

/// One formatting rule for device-reported coordinates, shared by the burned-in
/// photo banner and the PDF so the two can never disagree.
///
/// These are OS-provided positions, never a survey measurement: the app calls
/// them "device-reported location", never certified coordinates.
abstract final class LocationText {
  /// `34.0522 N, 118.2437 W (+/- 8m)` — accuracy is omitted when unknown.
  static String coordinates(
    double latitude,
    double longitude, {
    double? accuracyM,
  }) {
    final lat =
        '${latitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
        '${latitude < 0 ? 'S' : 'N'}';
    final lng =
        '${longitude.abs().toStringAsFixed(AppLimits.coordinateDecimals)} '
        '${longitude < 0 ? 'W' : 'E'}';
    final tolerance = accuracyM == null ? '' : ' (+/- ${accuracyM.round()}m)';
    return '$lat, $lng$tolerance';
  }

  /// Tap target printed in the PDF when the user allowed exact coordinates.
  static String mapsUrl(double latitude, double longitude) =>
      'https://maps.google.com/?q=$latitude,$longitude';
}
