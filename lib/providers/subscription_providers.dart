import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../core/constants/app_limits.dart';
import '../data/repositories/settings_repository.dart';
import '../services/subscription_service.dart';
import 'settings_providers.dart';

final subscriptionServiceProvider = Provider<SubscriptionService>(
  (ref) => const SubscriptionService(),
);

/// Entitlement state for the whole app.
///
/// Evaluates to the free tier whenever RevenueCat, the settings table or the
/// network cannot answer, so the app never fails closed on monetization.
final subscriptionProvider =
    AsyncNotifierProvider<SubscriptionNotifier, SubscriptionState>(
      SubscriptionNotifier.new,
    );

class SubscriptionState {
  const SubscriptionState({
    this.purchasedPro = false,
    this.debugOverride = false,
    this.purchasesConfigured = false,
    this.paywallEnabled = true,
  });

  /// The `pro` entitlement reported by RevenueCat.
  final bool purchasedPro;

  /// Debug-only switch from Settings. Ignored in release builds.
  final bool debugOverride;

  /// Whether a real RevenueCat key is baked into this build.
  final bool purchasesConfigured;

  /// Whether subscription gates and paywall UI are active in this build.
  /// Defaults to `true` so tests and future launch builds exercise gating.
  final bool paywallEnabled;

  bool get isPro => purchasedPro || debugOverride;

  /// Effective feature access: unlocked while [paywallEnabled] is `false`.
  bool get hasProAccess => !paywallEnabled || isPro;

  SubscriptionState copyWith({
    bool? purchasedPro,
    bool? debugOverride,
    bool? purchasesConfigured,
    bool? paywallEnabled,
  }) => SubscriptionState(
    purchasedPro: purchasedPro ?? this.purchasedPro,
    debugOverride: debugOverride ?? this.debugOverride,
    purchasesConfigured: purchasesConfigured ?? this.purchasesConfigured,
    paywallEnabled: paywallEnabled ?? this.paywallEnabled,
  );
}

class SubscriptionNotifier extends AsyncNotifier<SubscriptionState> {
  /// Persisted under the `settings` table so the demo unlock survives a
  /// restart while testing on device.
  static const String debugOverrideKey = 'subscription.debug_pro';

  SubscriptionService get _service => ref.read(subscriptionServiceProvider);
  SettingsRepository get _settings => ref.read(settingsRepositoryProvider);

  @override
  Future<SubscriptionState> build() async {
    if (!AppLimits.paywallEnabled) {
      return const SubscriptionState(paywallEnabled: false);
    }

    final debugOverride = await _readDebugOverride();
    final configured = await _service.ensureConfigured();
    final purchasedPro = configured && await _service.isPro();

    return SubscriptionState(
      purchasedPro: purchasedPro,
      debugOverride: debugOverride,
      purchasesConfigured: configured,
      paywallEnabled: true,
    );
  }

  /// Starts the Google Play purchase flow. The paywall prints the returned
  /// message when billing is unavailable.
  Future<PurchaseOutcome> purchase(Package package) async {
    final outcome = await _service.purchase(package);
    if (outcome.isPro) _publishPro();
    return outcome;
  }

  Future<PurchaseOutcome> restore() async {
    final outcome = await _service.restore();
    if (outcome.isPro) _publishPro();
    return outcome;
  }

  /// Debug-only demo unlock, surfaced in Settings under `kDebugMode`.
  Future<void> setDebugPro(bool value) async {
    if (!kDebugMode) return;

    try {
      await _settings.write(debugOverrideKey, value ? '1' : null);
    } catch (error) {
      debugPrint('Could not persist the demo Pro flag. $error');
    }

    final current = state.value ?? const SubscriptionState();
    state = AsyncData(current.copyWith(debugOverride: value));
  }

  void _publishPro() {
    final current = state.value ?? const SubscriptionState();
    state = AsyncData(current.copyWith(purchasedPro: true));
  }

  Future<bool> _readDebugOverride() async {
    if (!kDebugMode) return false;

    try {
      return await _settings.read(debugOverrideKey) == '1';
    } catch (error) {
      // No database (fresh install before init, or a widget test): free tier.
      debugPrint('Could not read the demo Pro flag. $error');
      return false;
    }
  }
}
