import 'package:flutter_test/flutter_test.dart';
import 'package:workproof/services/subscription_service.dart';

/// The build ships with the placeholder RevenueCat key, so every billing entry
/// point must resolve to the free tier without touching a platform channel.
void main() {
  test('a placeholder key stays on the free tier', () async {
    const service = SubscriptionService();

    expect(SubscriptionService.isConfigured, isFalse);
    expect(await service.ensureConfigured(), isFalse);
    expect(await service.isPro(), isFalse);
    expect(await service.currentOffering(), isNull);
  });

  test('restore explains that billing is not connected', () async {
    const service = SubscriptionService();

    final outcome = await service.restore();

    expect(outcome.status, PurchaseStatus.unavailable);
    expect(outcome.isPro, isFalse);
    expect(outcome.message, SubscriptionService.unavailableMessage);
  });
}
