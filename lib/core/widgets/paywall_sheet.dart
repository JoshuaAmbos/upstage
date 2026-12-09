import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/plan_provider.dart';
import '../theme/hud_colors.dart';
import 'pro_badge.dart';

/// Opens the prototype Upstage Pro paywall sheet.
/// Returns `true` if the user activated Pro preview, or `false`/`null` if dismissed.
Future<bool> showPaywallSheet(
  BuildContext context, {
  ProFeature feature = ProFeature.general,
}) async {
  final unlocked = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PaywallSheet(feature: feature),
  );
  return unlocked == true;
}

class PaywallSheet extends ConsumerStatefulWidget {
  static const Key activateProButtonKey = Key('paywall_activate_pro_button');
  static const Key dismissButtonKey = Key('paywall_dismiss_button');

  final ProFeature feature;

  const PaywallSheet({
    super.key,
    this.feature = ProFeature.general,
  });

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  bool _annualSelected = true;

  ({String title, String subtitle, IconData icon}) _headerCopy() {
    return switch (widget.feature) {
      ProFeature.unlimitedProfiles => (
          title: 'Unlock Unlimited Profiles',
          subtitle:
              'Free includes up to ${PlanLimits.maxFreeProfiles} saved profiles. Upgrade to tailor pacing presets for every talk.',
          icon: Icons.tune_rounded,
        ),
      ProFeature.unlimitedSessions => (
          title: 'Unlock Full Session History',
          subtitle:
              'Free unlocks your latest ${PlanLimits.maxFreeVisibleSessions} runs per profile. Upgrade to revisit every rehearsal.',
          icon: Icons.history_rounded,
        ),
      ProFeature.darkStageHud => (
          title: 'Unlock Dark Stage HUD',
          subtitle:
              'Use the low-glare pure-black OLED HUD while keeping your app theme crisp anywhere else.',
          icon: Icons.nightlight_round,
        ),
      ProFeature.cloudSync => (
          title: 'Unlock Cloud Backup & Sync',
          subtitle:
              'Back up your profiles, rehearsal logs, and preferences automatically across devices.',
          icon: Icons.cloud_sync_rounded,
        ),
      ProFeature.general => (
          title: 'Upgrade to Upstage Pro',
          subtitle:
              'Unlock unlimited speech profiles, full rehearsal history, Dark Stage HUD, and cloud backup.',
          icon: Icons.workspace_premium_rounded,
        ),
    };
  }

  Future<void> _activatePro() async {
    HapticFeedback.mediumImpact();
    await ref.read(isProProvider.notifier).setPro(true);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final header = _headerCopy();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: colors.inputBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.surfaceLevel2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: colors.brandPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            header.icon,
                            size: 22,
                            color: colors.brandPrimary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const ProBadge(
                                    label: 'PRO PREVIEW',
                                    showIcon: true,
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: 20,
                                      color: colors.textMuted,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    tooltip: 'Close',
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                header.title,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.3,
                                  color: colors.textHeading,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      header.subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceLevel2,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            _PerkRow(
                              icon: Icons.tune_rounded,
                              title: 'Unlimited Speech Profiles',
                              subtitle:
                                  'Free includes ${PlanLimits.maxFreeProfiles} profiles',
                              highlighted: widget.feature ==
                                  ProFeature.unlimitedProfiles,
                            ),
                            const SizedBox(height: 10),
                            _PerkRow(
                              icon: Icons.history_rounded,
                              title: 'Unlimited Session History',
                              subtitle:
                                  'Free includes latest ${PlanLimits.maxFreeVisibleSessions} runs per profile',
                              highlighted: widget.feature ==
                                  ProFeature.unlimitedSessions,
                            ),
                            const SizedBox(height: 10),
                            _PerkRow(
                              icon: Icons.nightlight_round,
                              title: 'Dark Stage HUD Mode',
                              subtitle:
                                  'Low-glare OLED mode for live delivery',
                              highlighted:
                                  widget.feature == ProFeature.darkStageHud,
                            ),
                            const SizedBox(height: 10),
                            _PerkRow(
                              icon: Icons.cloud_sync_rounded,
                              title: 'Cloud Backup & Sync',
                              subtitle:
                                  'Automatic Supabase backup across devices',
                              highlighted:
                                  widget.feature == ProFeature.cloudSync,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _BillingOptionCard(
                              title: 'Annual',
                              price: '\$19.99 / yr',
                              caption: 'Save 44% • 7-day trial',
                              badge: 'BEST',
                              selected: _annualSelected,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _annualSelected = true);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _BillingOptionCard(
                              title: 'Monthly',
                              price: '\$2.99 / mo',
                              caption: 'Cancel anytime',
                              selected: !_annualSelected,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _annualSelected = false);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        key: PaywallSheet.activateProButtonKey,
                        onPressed: _activatePro,
                        child: const Text('Activate Pro Preview'),
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      key: PaywallSheet.dismissButtonKey,
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(
                        'Stay on Free Plan',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    Text(
                      'Prototype mode — no payment required. Switch between Free and Pro anytime in Settings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PerkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;

  const _PerkRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: highlighted
                ? colors.brandPrimary.withValues(alpha: 0.18)
                : colors.surfaceLevel1,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 17,
            color: highlighted ? colors.brandPrimary : colors.textPrimary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textHeading,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Icon(
          Icons.check_circle_rounded,
          size: 18,
          color: highlighted ? colors.brandPrimary : AppColors.paceTargetGreen,
        ),
      ],
    );
  }
}

class _BillingOptionCard extends StatelessWidget {
  final String title;
  final String price;
  final String caption;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _BillingOptionCard({
    required this.title,
    required this.price,
    required this.caption,
    this.badge,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? colors.brandPrimary.withValues(alpha: 0.12)
                : colors.surfaceLevel2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? colors.brandPrimary : colors.inputBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color:
                            selected ? colors.brandPrimary : colors.textHeading,
                      ),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.brandPrimary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                price,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: colors.textHeading,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
