import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../data/models/photo_model.dart';

/// One best-effort location lookup for a single photo.
///
/// [address] is never null: when the device cannot resolve a street address the
/// job's manually entered address is carried through, marked with
/// [AddressSource.projectFallback].
class LocationFix {
  const LocationFix({
    required this.status,
    required this.address,
    required this.addressSource,
    this.latitude,
    this.longitude,
    this.accuracyM,
  });

  final LocationStatus status;
  final double? latitude;
  final double? longitude;
  final double? accuracyM;
  final String address;
  final AddressSource addressSource;

  bool get hasCoordinates =>
      status.hasCoordinates && latitude != null && longitude != null;
}

/// Foreground location for job photos.
///
/// A photo is evidence, not a tracking feature: the lookup is bounded, runs only
/// while the contractor is snapping, and every failure path returns a
/// [LocationFix] instead of throwing (AGENTS.md §2.2). A stale fix from a
/// previous job is deliberately never used — [LocationStatus.unavailable] is the
/// honest answer for an indoor or timed-out capture.
class LocationService {
  LocationService();

  final Geocoding _geocoding = Geocoding();

  /// How long the device may spend finding a fix before the photo is saved
  /// without coordinates.
  static const Duration gpsTimeout = Duration(seconds: 5);

  /// How long reverse geocoding may take before the job address is used.
  static const Duration geocodeTimeout = Duration(seconds: 3);

  /// Accuracy in metres at or below which an unlabelled permission level is
  /// still reported as a precise fix.
  static const double _preciseAccuracyM = 100;

  /// True when the app already holds a foreground (or better) location grant.
  /// Used by the UI to show its rationale before the system dialog appears.
  static Future<bool> hasForegroundPermission() async {
    try {
      return switch (await Geolocator.checkPermission()) {
        LocationPermission.whileInUse || LocationPermission.always => true,
        _ => false,
      };
    } catch (error) {
      debugPrint('Location permission check failed: $error');
      return false;
    }
  }

  /// Resolves the photo's location, or explains why it could not be resolved.
  ///
  /// Never throws. [projectAddress] is the job's manual address and is the
  /// fallback for every failure path.
  Future<LocationFix> resolve({required String projectAddress}) async {
    final fallback = LocationFix(
      status: LocationStatus.unavailable,
      address: projectAddress,
      addressSource: AddressSource.projectFallback,
    );

    switch (await _foregroundPermission()) {
      case _Permission.denied:
        return LocationFix(
          status: LocationStatus.denied,
          address: projectAddress,
          addressSource: AddressSource.projectFallback,
        );
      case _Permission.unavailable:
        return fallback;
      case _Permission.granted:
        break;
    }

    // A granted permission still cannot produce a fix with location turned off.
    if (!await _isLocationServiceEnabled()) return fallback;

    final position = await _currentPosition();
    if (position == null) return fallback;

    final status = await _statusFor(position);
    final address = await _reverseGeocode(
      position.latitude,
      position.longitude,
    );

    return LocationFix(
      status: status,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyM: position.accuracy,
      address: address ?? projectAddress,
      addressSource: address == null
          ? AddressSource.projectFallback
          : AddressSource.geocoder,
    );
  }

  Future<bool> _isLocationServiceEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (error) {
      // No location hardware, no plugin, or a platform error: treat it as off.
      debugPrint('Location service check failed: $error');
      return false;
    }
  }

  Future<_Permission> _foregroundPermission() async {
    try {
      final current = await Geolocator.checkPermission();
      if (current == LocationPermission.deniedForever) {
        return _Permission.denied;
      }
      if (current == LocationPermission.whileInUse ||
          current == LocationPermission.always) {
        return _Permission.granted;
      }

      final requested = await Geolocator.requestPermission();
      return switch (requested) {
        LocationPermission.whileInUse ||
        LocationPermission.always => _Permission.granted,
        LocationPermission.denied ||
        LocationPermission.deniedForever => _Permission.denied,
        _ => _Permission.unavailable,
      };
    } catch (error) {
      debugPrint('Location permission request failed: $error');
      return _Permission.unavailable;
    }
  }

  Future<Position?> _currentPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: gpsTimeout,
        ),
      );
    } on TimeoutException {
      return null;
    } catch (error) {
      debugPrint('Location fix failed: $error');
      return null;
    }
  }

  /// Whether the fix counts as precise or approximate.
  ///
  /// Android 12+ reports the permission level the user actually chose, which is
  /// the definition Google Play uses. Older platform paths report `unknown`;
  /// there the accuracy radius decides.
  Future<LocationStatus> _statusFor(Position position) async {
    try {
      switch (await Geolocator.getLocationAccuracy()) {
        case LocationAccuracyStatus.reduced:
          return LocationStatus.approximate;
        case LocationAccuracyStatus.precise:
          return LocationStatus.precise;
        case LocationAccuracyStatus.unknown:
          break;
      }
    } catch (error) {
      debugPrint('Location accuracy check failed: $error');
    }

    return position.accuracy <= _preciseAccuracyM
        ? LocationStatus.precise
        : LocationStatus.approximate;
  }

  Future<String?> _reverseGeocode(double latitude, double longitude) async {
    try {
      final placemarks = await _geocoding
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(geocodeTimeout);
      if (placemarks.isEmpty) return null;
      return _formatPlacemark(placemarks.first);
    } catch (error) {
      // Offline, rate limited, or timed out: the job address is used instead.
      debugPrint('Reverse geocoding failed: $error');
      return null;
    }
  }

  /// `142 Elm St, Unit 4B, Springfield, 62704` from the parts that exist.
  static String? _formatPlacemark(Placemark placemark) {
    final street = _firstNonEmpty([
      placemark.street,
      [
        placemark.subThoroughfare,
        placemark.thoroughfare,
      ].whereType<String>().join(' ').trim(),
    ]);

    final parts =
        [
              street,
              _firstNonEmpty([placemark.subLocality, placemark.locality]),
              placemark.administrativeArea,
              placemark.postalCode,
            ]
            .whereType<String>()
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty);

    final address = parts.join(', ');
    return address.isEmpty ? null : address;
  }

  static String? _firstNonEmpty(List<String?> candidates) {
    for (final candidate in candidates) {
      final trimmed = candidate?.trim();
      if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }
}

/// Outcome of the permission step, kept separate from the public status enum so
/// "the plugin could not answer" is not reported as a denial.
enum _Permission { granted, denied, unavailable }
