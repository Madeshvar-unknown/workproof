import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../providers/subscription_providers.dart';
import '../../services/subscription_service.dart';

/// Why the paywall opened, so the copy can name the limit the user just hit.
enum PaywallReason { jobLimit, fullReport, generic }

/// The two launch plans from PLAN.md §6.
enum PaywallPlan {
  annual(
    productId: SubscriptionService.annualProductId,
    title: 'Annual',
    launchPrice: r'$39.99',
    cadence: 'per year',
    note: r'$3.33/mo · Save 33%',
    badge: 'BEST VALUE',
  ),
  monthly(
    productId: SubscriptionService.monthlyProductId,
    title: 'Monthly',
    launchPrice: r'$4.99',
    cadence: 'per month',
    note: 'Cancel anytime',
  );

  const PaywallPlan({
    required this.productId,
    required this.title,
    required this.launchPrice,
    required this.cadence,
    required this.note,
    this.badge,
  });

  final String productId;
  final String title;

  /// Shown until RevenueCat returns the localized Play Store price.
  final String launchPrice;
  final String cadence;
  final String note;
  final String? badge;
}

/// Screen 6: the subscription offer.
///
/// Presentational only — the purchase and restore calls live in
/// [SubscriptionNotifier] so every entry point shares one entitlement state.
class PaywallSheet extends ConsumerStatefulWidget {
  const PaywallSheet({super.key, this.reason = PaywallReason.generic});

  final PaywallReason reason;

  static Future<void> show(
    BuildContext context, {
    PaywallReason reason = PaywallReason.generic,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    builder: (_) => PaywallSheet(reason: reason),
  );

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  PaywallPlan _selected = PaywallPlan.annual;
  Offering? _offering;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadOffering();
  }

  Future<void> _loadOffering() async {
    final offering = await ref
        .read(subscriptionServiceProvider)
        .currentOffering();
    if (!mounted) return;
    setState(() => _offering = offering);
  }

  Package? _packageFor(PaywallPlan plan) {
    for (final package in _offering?.availablePackages ?? const <Package>[]) {
      if (package.storeProduct.identifier == plan.productId) return package;
    }
    return null;
  }

  String _price(PaywallPlan plan) =>
      _packageFor(plan)?.storeProduct.priceString ?? plan.launchPrice;

  Future<void> _purchase() async {
    if (_busy) return;

    final package = _packageFor(_selected);
    if (package == null) {
      setState(
        () => _message = SubscriptionService.unavailableMessage,
      );
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await ref
          .read(subscriptionProvider.notifier)
          .purchase(package);
      if (!mounted) return;

      if (outcome.isPro) {
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('WorkProof Pro is active. Thank you!'),
          ),
        );
        return;
      }
      if (outcome.status == PurchaseStatus.cancelled) return;
      setState(() => _message = outcome.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await ref.read(subscriptionProvider.notifier).restore();
      if (!mounted) return;

      if (outcome.isPro) {
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('WorkProof Pro restored.')),
        );
        return;
      }
      if (outcome.status == PurchaseStatus.cancelled) return;
      setState(() => _message = outcome.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _headline => switch (widget.reason) {
    PaywallReason.jobLimit =>
      'You have used all ${AppLimits.freeMaxProjects} free jobs. Upgrade '
          'to keep documenting work.',
    PaywallReason.fullReport =>
      'Full multi-page Job Reports are a WorkProof Pro feature.',
    PaywallReason.generic =>
      'Unlimited jobs, full reports and clean, watermark-free PDFs.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subscription = ref.watch(subscriptionProvider).value;
    final configured = subscription?.purchasesConfigured ?? true;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    height: 44,
                    width: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.workspace_premium,
                      color: AppColors.onAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unlock WorkProof Pro',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(_headline, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const _Benefit(
                icon: Icons.all_inclusive,
                title: 'Unlimited jobs',
                detail:
                    'Free is capped at ${AppLimits.freeMaxProjects} stored '
                    'jobs. Pro has no limit.',
              ),
              const _Benefit(
                icon: Icons.picture_as_pdf_outlined,
                title: 'Full multi-page Job Reports',
                detail:
                    'Every Before, During and After photo, not just the '
                    'one-page summary.',
              ),
              const _Benefit(
                icon: Icons.auto_awesome_outlined,
                title: 'Watermark-free PDFs',
                detail:
                    'Remove the "Generated with WorkProof" footer from every '
                    'page.',
              ),
              const _Benefit(
                icon: Icons.workspace_premium_outlined,
                title: 'Priority business branding',
                detail: 'Your logo and business details on every export.',
              ),
              const SizedBox(height: 18),
              for (final plan in PaywallPlan.values) ...[
                _PlanCard(
                  plan: plan,
                  price: _price(plan),
                  selected: _selected == plan,
                  enabled: !_busy,
                  onTap: () => setState(() => _selected = plan),
                ),
                const SizedBox(height: 10),
              ],
              if (!configured)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Google Play billing is not connected in this build yet. '
                    'Prices shown are launch prices.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              if (_message != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceRaised,
                    border: Border.all(color: AppColors.accent),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _message!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _purchase,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onAccent,
                        ),
                      )
                    : Text(
                        'Continue with ${_selected.title} · '
                        '${_price(_selected)}',
                      ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _busy ? null : _restore,
                child: const Text('Restore Purchases'),
              ),
              const SizedBox(height: 4),
              Text(
                'Payment is handled by Google Play. Subscriptions renew '
                'automatically and can be cancelled in the Play Store at any '
                'time.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.price,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final PaywallPlan plan;
  final String price;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceRaised : AppColors.surface,
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.outline,
            width: selected ? 1.6 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 20,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(plan.title, style: theme.textTheme.titleMedium),
                      if (plan.badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            plan.badge!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.onAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(plan.note, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(price, style: theme.textTheme.titleMedium),
                Text(
                  plan.cadence,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
