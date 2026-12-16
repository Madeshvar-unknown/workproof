import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:purchases_flutter/purchases_flutter.dart';

/// How a purchase or restore attempt ended.
enum PurchaseStatus { purchased, cancelled, unavailable, notFound, failed }

/// The user-facing result of a purchase or restore attempt.
class PurchaseOutcome {
  const PurchaseOutcome(this.status, [this.message = '']);

  final PurchaseStatus status;

  /// Set for [PurchaseStatus.unavailable], [PurchaseStatus.notFound] and
  /// [PurchaseStatus.failed]; the paywall prints it verbatim.
  final String message;

  bool get isPro => status == PurchaseStatus.purchased;
}

/// RevenueCat wrapper.
///
/// Every call is bounded and caught: a placeholder key, an offline device, or a
/// Play Console project without products must resolve to the free tier, never
/// to an exception. The app stays fully usable without billing.
class SubscriptionService {
  const SubscriptionService();

  /// The RevenueCat entitlement that unlocks Pro.
  static const String proEntitlementId = 'pro';

  /// Product identifiers from PLAN.md §6.
  static const String monthlyProductId = 'workproof_pro_monthly';
  static const String annualProductId = 'workproof_pro_annual';

  /// Set at build time with `--dart-define=RC_ANDROID_KEY=goog_...`.
  ///
  /// The placeholder keeps debug builds startable before the Play Console
  /// products and the RevenueCat entitlement exist.
  static const String androidApiKey = String.fromEnvironment(
    'RC_ANDROID_KEY',
    defaultValue: 'goog_placeholder_key',
  );

  static const String unavailableMessage =
      'Google Play billing is not connected in this build yet. Add your '
      'RevenueCat Android key and Play Console products, then try again.';

  static Future<bool>? _configured;

  /// False when the build has no real RevenueCat Android key baked in.
  static bool get isConfigured =>
      androidApiKey.isNotEmpty && !androidApiKey.startsWith('goog_placeholder');

  /// Configures the SDK once per process.
  ///
  /// A failed attempt is not cached, so a transient failure does not disable
  /// billing until the app is restarted.
  Future<bool> ensureConfigured() async {
    if (!isConfigured) return false;

    final existing = _configured;
    if (existing != null) return existing;

    final attempt = _configure();
    _configured = attempt;
    final ok = await attempt;
    if (!ok) _configured = null;
    return ok;
  }

  static Future<bool> _configure() async {
    try {
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.error);
      await Purchases.configure(PurchasesConfiguration(androidApiKey));
      return true;
    } catch (error) {
      debugPrint('RevenueCat is unavailable; staying on the free tier. $error');
      return false;
    }
  }

  /// The active `pro` entitlement, or false when RevenueCat cannot answer.
  Future<bool> isPro() async {
    if (!await ensureConfigured()) return false;

    try {
      return _hasPro(await Purchases.getCustomerInfo());
    } catch (error) {
      debugPrint('Could not read the CustomerInfo; staying on the free tier. $error');
      return false;
    }
  }

  /// The current offering, or null when billing is not configured/offline.
  /// A null offering is not an error: the paywall then explains the fallback.
  Future<Offering?> currentOffering() async {
    if (!await ensureConfigured()) return null;

    try {
      return (await Purchases.getOfferings()).current;
    } catch (error) {
      debugPrint('Could not load RevenueCat offerings. $error');
      return null;
    }
  }

  Future<PurchaseOutcome> purchase(Package package) async {
    if (!await ensureConfigured()) {
      return const PurchaseOutcome(
        PurchaseStatus.unavailable,
        unavailableMessage,
      );
    }

    try {
      final result = await Purchases.purchase(
        PurchaseParams.package(package),
      );
      if (!_hasPro(result.customerInfo)) {
        return const PurchaseOutcome(PurchaseStatus.failed, _pendingMessage);
      }
      return const PurchaseOutcome(PurchaseStatus.purchased);
    } on PlatformException catch (error) {
      final code = PurchasesErrorHelper.getErrorCode(error);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return const PurchaseOutcome(PurchaseStatus.cancelled);
      }
      debugPrint('Purchase failed ($code): ${error.message}');
      return const PurchaseOutcome(
        PurchaseStatus.failed,
        'The purchase could not be completed. Please try again.',
      );
    } catch (error) {
      debugPrint('Purchase failed: $error');
      return const PurchaseOutcome(
        PurchaseStatus.failed,
        'The purchase could not be completed. Please try again.',
      );
    }
  }

  Future<PurchaseOutcome> restore() async {
    if (!await ensureConfigured()) {
      return const PurchaseOutcome(
        PurchaseStatus.unavailable,
        unavailableMessage,
      );
    }

    try {
      final info = await Purchases.restorePurchases();
      return _hasPro(info)
          ? const PurchaseOutcome(PurchaseStatus.purchased)
          : const PurchaseOutcome(
              PurchaseStatus.notFound,
              'No active WorkProof Pro subscription was found on this Google '
              'Play account.',
            );
    } on PlatformException catch (error) {
      debugPrint('Restore failed: ${error.message}');
      return const PurchaseOutcome(
        PurchaseStatus.failed,
        'Purchases could not be restored. Please try again.',
      );
    } catch (error) {
      debugPrint('Restore failed: $error');
      return const PurchaseOutcome(
        PurchaseStatus.failed,
        'Purchases could not be restored. Please try again.',
      );
    }
  }

  /// Google may still be settling a pending payment. The entitlement arrives
  /// through the next CustomerInfo refresh, so this is not an error.
  static const String _pendingMessage =
      'Your payment is still pending Google Play confirmation. WorkProof Pro '
      'unlocks as soon as the purchase completes.';

  static bool _hasPro(CustomerInfo info) =>
      info.entitlements.active.containsKey(proEntitlementId);
}
