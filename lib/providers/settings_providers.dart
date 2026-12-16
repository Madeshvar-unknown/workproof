import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/models/business_profile_model.dart';
import '../data/repositories/settings_repository.dart';
import '../services/branding_service.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(AppDatabase.instance),
);

final brandingServiceProvider = Provider<BrandingService>(
  (ref) => const BrandingService(),
);

/// The saved branding + PDF preferences. Loads once, then every mutation
/// publishes the value it just persisted instead of reloading the table.
final businessProfileProvider =
    AsyncNotifierProvider<BusinessProfileNotifier, BusinessProfileModel>(
      BusinessProfileNotifier.new,
    );

class BusinessProfileNotifier extends AsyncNotifier<BusinessProfileModel> {
  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);
  BrandingService get _branding => ref.read(brandingServiceProvider);

  @override
  Future<BusinessProfileModel> build() => _repository.loadBusinessProfile();

  /// Persists [profile]. On failure the previous value stays published, so the
  /// form can keep the user's input on screen.
  Future<void> save(BusinessProfileModel profile) async {
    // Store and publish the same normalised values, so the form never shows a
    // subtly different profile from the one the next launch will load.
    final normalised = profile.copyWith(
      businessName: profile.businessName.trim(),
      phone: profile.phone.trim(),
      email: profile.email.trim(),
      licenseNumber: profile.licenseNumber.trim(),
    );
    await _repository.saveBusinessProfile(normalised);
    state = AsyncValue.data(normalised);
  }

  /// Re-encodes the picked image into `branding/business_logo.png` and stores
  /// the new path. Does nothing while the profile is still loading.
  Future<void> setLogo(Uint8List bytes) async {
    final current = state.value;
    if (current == null) return;

    final path = await _branding.saveLogo(bytes);
    final updated = current.copyWith(logoPath: path);
    await _repository.saveBusinessProfile(updated);
    state = AsyncValue.data(updated);
  }

  /// Deletes the logo file and clears the stored path. [copyWith] cannot clear
  /// a value, hence [BusinessProfileModel.withoutLogo]. The stored path is
  /// passed along in case it differs from the canonical location.
  Future<void> clearLogo() async {
    final current = state.value;
    if (current == null) return;

    await _branding.deleteLogo(current.logoPath);
    final updated = current.withoutLogo();
    await _repository.saveBusinessProfile(updated);
    state = AsyncValue.data(updated);
  }

  Future<void> setIncludeGpsOnPdf(bool value) async {
    final current = state.value;
    if (current == null) return;
    await save(current.copyWith(includeGpsOnPdf: value));
  }
}
