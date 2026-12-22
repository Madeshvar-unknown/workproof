import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_limits.dart';
import '../../core/theme/app_theme.dart';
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
    note: r'$3.33/mo',
    badge: 'BEST VALUE • SAVE 33%',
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
    useSafeArea: true,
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
      setState(() => _message = SubscriptionService.unavailableMessage);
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
          const SnackBar(content: Text('WorkProof Pro is active. Thank you!')),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 46,
                    width: 46,
                    decoration: BoxDecoration(
                      color: AppColors.accentTint,
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.4),
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.workspace_premium,
                      color: AppColors.accentText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unlock WorkProof Pro',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(_headline, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        border: Border.all(color: AppColors.outline),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusCard,
                        ),
                      ),
                      child: Column(
                        children: [
                          const _Benefit(
                            title: 'Unlimited jobs',
                            detail:
                                'Free is capped at ${AppLimits.freeMaxProjects} '
                                'stored jobs. Pro has no limit.',
                          ),
                          const _Benefit(
                            title: 'Full multi-page Job Reports',
                            detail:
                                'Every Before, During and After photo, not just the '
                                'one-page summary.',
                          ),
                          const _Benefit(
                            title: 'Watermark-free PDFs',
                            detail:
                                'Remove the "Generated with WorkProof" footer from '
                                'every page.',
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _Benefit(
                              title: 'Your branding on every export',
                              detail:
                                  'Logo and business details on every report.',
                              last: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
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
                        padding: const EdgeInsets.only(bottom: 8),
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
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.6),
                          ),
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusControl,
                          ),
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
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 54),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      child: _busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onAccent,
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Continue with ${_selected.title} · '
                                '${_price(_selected)}',
                                maxLines: 1,
                              ),
                            ),
                    ),
                    const SizedBox(height: 2),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : _restore,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('Restore Purchases'),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Payment is handled by Google Play. Subscriptions renew '
                      'automatically and can be cancelled in the Play Store at any '
                      'time.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.title,
    required this.detail,
    this.last = false,
  });

  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.outline)),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 20,
            width: 20,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 13,
              color: AppColors.success,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 1),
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

    return Material(
      color: selected
          ? AppColors.accent.withValues(alpha: 0.07)
          : AppColors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: selected ? AppColors.accent : AppColors.outline,
          width: selected ? 1.6 : 1,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                    Text(
                      plan.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (plan.badge != null) ...[
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.successTint,
                          border: Border.all(
                            color: AppColors.success.withValues(alpha: 0.35),
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          plan.badge!,
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      plan.note,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: selected ? AppColors.textPrimary : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: AppTheme.tabularFigures,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: selected
                          ? AppColors.accentText
                          : AppColors.textPrimary,
                    ),
                  ),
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
      ),
    );
  }
}
