import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/paywall_sheet.dart';
import '../../../core/widgets/pro_badge.dart';
import '../../../core/widgets/supabase_auth_dialog.dart';

class SettingsScreen extends StatelessWidget {
  static const Key darkStageHudSwitchKey = Key('settings_dark_stage_hud_switch');
  static const Key showTranscriptSwitchKey =
      Key('settings_show_transcript_switch');
  static const Key freePlanOptionKey = Key('settings_free_plan_option');
  static const Key proPlanOptionKey = Key('settings_pro_plan_option');
  static const Key previewPaywallButtonKey =
      Key('settings_preview_paywall_button');

  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EnsureProviderScope(
      child: _SettingsScreenBody(),
    );
  }
}

class _SettingsScreenBody extends ConsumerWidget {
  const _SettingsScreenBody();

  Future<void> _connectAnonymousBackup(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final connected =
        await ref.read(authControllerProvider).ensureAnonymousSession();
    if (connected) {
      await ref.read(syncServiceProvider).syncAll();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          connected
              ? 'Guest backup session connected.'
              : 'Could not connect right now. Try again when online.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    final syncService = ref.read(syncServiceProvider);
    final ok = await syncService.syncAll();
    if (!context.mounted) return;
    final detail = syncService.lastError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Cloud sync completed.'
              : 'Sync failed${detail != null ? ': $detail' : '. Check your connection and try again.'}',
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider).signOut();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Signed out.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showLegalStatement(BuildContext context) {
    final colors = context.colors;
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: colors.surfaceLevel1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Privacy & Legal Statement',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textHeading,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'On-Device Speech Processing',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Upstage processes microphone audio locally on your device for live pacing and transcription. Raw audio recordings are never uploaded or stored in the cloud.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Cloud Backup & Sync',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'When cloud backup is enabled, your speech profiles, rehearsal summaries, pacing telemetry, and app preferences are stored securely via Supabase under your account.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Terms & Warranty',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Upstage is provided "as is" without warranty of any kind. You retain ownership of all rehearsal data and may sign out or delete profiles and sessions at any time.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Avatar Credits',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Predefined speaker avatars are from alohe/avatars (https://github.com/alohe/avatars).',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final currentTheme = ref.watch(themeModeProvider);
    final darkStageHud = ref.watch(darkStageHudModeProvider);
    final showTranscriptInSessions =
        ref.watch(showTranscriptInSessionsProvider);
    final supabaseClient = ref.watch(supabaseClientProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isSyncing = ref.watch(isSyncingProvider);
    final scheduledAutoSync = ref.watch(scheduledAutoSyncProvider);

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      appBar: AppBar(
        backgroundColor: colors.surfaceLevel0,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: colors.textHeading),
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
        ),
        title: Text(
          'Settings',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: colors.textHeading,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SettingsSectionLabel('PLAN (PROTOTYPE)'),
              const SizedBox(height: 10),
              _PlanPrototypeCard(
                isPro: isPro,
                onSelectPlan: (pro) async {
                  if (pro == isPro) return;
                  HapticFeedback.selectionClick();
                  await ref.read(isProProvider.notifier).setPro(pro);
                },
                onPreviewPaywall: () async {
                  HapticFeedback.selectionClick();
                  await showPaywallSheet(context);
                },
              ),
              const SizedBox(height: 24),
              const _SettingsSectionLabel('APPEARANCE'),
              const SizedBox(height: 10),
              _SettingsSectionCard(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Theme',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textHeading,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _ThemeModeOption(
                              label: 'System',
                              icon: Icons.brightness_auto_rounded,
                              isSelected: currentTheme == ThemeMode.system,
                              onTap: () => ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(ThemeMode.system),
                            ),
                            const SizedBox(width: 8),
                            _ThemeModeOption(
                              label: 'Light',
                              icon: Icons.light_mode_rounded,
                              isSelected: currentTheme == ThemeMode.light,
                              onTap: () => ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(ThemeMode.light),
                            ),
                            const SizedBox(width: 8),
                            _ThemeModeOption(
                              label: 'Dark',
                              icon: Icons.dark_mode_rounded,
                              isSelected: currentTheme == ThemeMode.dark,
                              onTap: () => ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(ThemeMode.dark),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const _SettingsCardDivider(),
                  SwitchListTile.adaptive(
                    key: SettingsScreen.darkStageHudSwitchKey,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    value: isPro && darkStageHud,
                    activeTrackColor: colors.brandPrimary,
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Dark Stage HUD Mode',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textHeading,
                            ),
                          ),
                        ),
                        if (!isPro) ...[
                          const SizedBox(width: 8),
                          const ProBadge(),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      'Low-glare OLED dark theme for Live Sessions',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textMuted,
                      ),
                    ),
                    onChanged: (enabled) async {
                      HapticFeedback.selectionClick();
                      if (!isPro) {
                        final unlocked = await showPaywallSheet(
                          context,
                          feature: ProFeature.darkStageHud,
                        );
                        if (unlocked) {
                          await ref
                              .read(darkStageHudModeProvider.notifier)
                              .setEnabled(true);
                        }
                        return;
                      }
                      ref
                          .read(darkStageHudModeProvider.notifier)
                          .setEnabled(enabled);
                    },
                  ),
                  const _SettingsCardDivider(),
                  SwitchListTile.adaptive(
                    key: SettingsScreen.showTranscriptSwitchKey,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    value: showTranscriptInSessions,
                    activeTrackColor: colors.brandPrimary,
                    title: Text(
                      'Show Session Transcript',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    subtitle: Text(
                      'Display recognized speech text in saved sessions',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textMuted,
                      ),
                    ),
                    onChanged: (enabled) {
                      HapticFeedback.selectionClick();
                      ref
                          .read(showTranscriptInSessionsProvider.notifier)
                          .setEnabled(enabled);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const _SettingsSectionLabel('ACCOUNT & BACKUP'),
                  if (!isPro) ...[
                    const SizedBox(width: 8),
                    const ProBadge(),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              _AccountBackupCard(
                isPro: isPro,
                isConfigured: supabaseClient != null,
                user: currentUser,
                isSyncing: isSyncing,
                scheduledAutoSync: scheduledAutoSync,
                onUpgrade: () {
                  HapticFeedback.selectionClick();
                  showPaywallSheet(context, feature: ProFeature.cloudSync);
                },
                onToggleScheduledSync: (enabled) => ref
                    .read(scheduledAutoSyncProvider.notifier)
                    .setEnabled(enabled),
                onConnectGuest: () => _connectAnonymousBackup(context, ref),
                onSyncNow: () => _syncNow(context, ref),
                onLinkEmail: () =>
                    showSupabaseAuthDialog(context, ref, isLinking: true),
                onSignIn: () =>
                    showSupabaseAuthDialog(context, ref, isLinking: false),
                onSignOut: () => _signOut(context, ref),
              ),
              const SizedBox(height: 24),
              const _SettingsSectionLabel('ABOUT'),
              const SizedBox(height: 10),
              _SettingsSectionCard(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    leading: Icon(
                      Icons.gavel_outlined,
                      size: 20,
                      color: colors.textHeading,
                    ),
                    title: Text(
                      'Privacy & Legal Statement',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.textMuted,
                    ),
                    onTap: () => _showLegalStatement(context),
                  ),
                  const _SettingsCardDivider(),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    leading: Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: colors.textHeading,
                    ),
                    title: Text(
                      'Open-Source Licenses',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.textMuted,
                    ),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Upstage',
                      applicationVersion: '1.0.0',
                    ),
                  ),
                  const _SettingsCardDivider(),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    leading: Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: colors.textHeading,
                    ),
                    title: Text(
                      'Version',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    trailing: Text(
                      '1.0.0',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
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

class _SettingsSectionLabel extends StatelessWidget {
  final String text;

  const _SettingsSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: context.colors.brandPrimary,
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsSectionCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

class _SettingsCardDivider extends StatelessWidget {
  const _SettingsCardDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      color: context.colors.surfaceLevel2,
    );
  }
}

class _AccountBackupCard extends StatelessWidget {
  final bool isPro;
  final bool isConfigured;
  final User? user;
  final bool isSyncing;
  final bool scheduledAutoSync;
  final VoidCallback onUpgrade;
  final ValueChanged<bool> onToggleScheduledSync;
  final VoidCallback onConnectGuest;
  final VoidCallback onSyncNow;
  final VoidCallback onLinkEmail;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  const _AccountBackupCard({
    required this.isPro,
    required this.isConfigured,
    required this.user,
    required this.isSyncing,
    required this.scheduledAutoSync,
    required this.onUpgrade,
    required this.onToggleScheduledSync,
    required this.onConnectGuest,
    required this.onSyncNow,
    required this.onLinkEmail,
    required this.onSignIn,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final String title;
    final String? subtitle;
    final String badgeLabel;
    final Color badgeColor;

    if (!isConfigured) {
      title = 'Cloud Backup Not Configured';
      subtitle = 'Run with --dart-define-from-file=.env to enable';
      badgeLabel = 'Local';
      badgeColor = colors.textMuted;
    } else if (user == null) {
      title = 'Local Only (Offline)';
      subtitle = null;
      badgeLabel = 'Offline';
      badgeColor = colors.textMuted;
    } else if (user!.isAnonymous) {
      title = 'Guest Backup Active';
      subtitle = 'Link an email to sync across devices';
      badgeLabel = 'Guest';
      badgeColor = AppColors.paceTargetGreen;
    } else {
      title = user!.email ?? 'Linked Account';
      subtitle = null;
      badgeLabel = 'Linked';
      badgeColor = AppColors.paceTargetGreen;
    }

    return _SettingsSectionCard(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: colors.textHeading,
            ),
          ),
          subtitle: subtitle != null
              ? Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.textMuted,
                  ),
                )
              : null,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badgeLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: badgeColor,
              ),
            ),
          ),
        ),
        if (!isPro) ...[
          const _SettingsCardDivider(),
          ListTile(
            onTap: onUpgrade,
            leading: Icon(Icons.cloud_sync_rounded, color: colors.brandPrimary),
            title: Text(
              'Unlock Cloud Backup & Sync',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: colors.brandPrimary,
              ),
            ),
            subtitle: Text(
              'Sync profiles and sessions across devices with Pro',
              style: TextStyle(
                fontSize: 12,
                color: colors.textMuted,
              ),
            ),
            trailing: const ProBadge(),
          ),
          if (isConfigured && user != null && !user!.isAnonymous) ...[
            const _SettingsCardDivider(),
            ListTile(
              onTap: onSignOut,
              leading: Icon(Icons.logout_rounded, color: colors.textMuted),
              title: Text(
                'Sign Out',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textHeading,
                ),
              ),
            ),
          ],
        ] else ...[
          if (isConfigured && user == null) ...[
            const _SettingsCardDivider(),
            ListTile(
              onTap: onConnectGuest,
              leading:
                  Icon(Icons.cloud_done_outlined, color: colors.brandPrimary),
              title: Text(
                'Connect Guest Backup',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.brandPrimary,
                ),
              ),
            ),
          ],
          if (isConfigured && user != null) ...[
            const _SettingsCardDivider(),
            ListTile(
              onTap: isSyncing ? null : onSyncNow,
              leading: isSyncing
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.brandPrimary,
                      ),
                    )
                  : Icon(Icons.sync_rounded, color: colors.brandPrimary),
              title: Text(
                isSyncing ? 'Syncing...' : 'Sync Now',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.brandPrimary,
                ),
              ),
            ),
          ],
          if (isConfigured && user != null && user!.isAnonymous) ...[
            const _SettingsCardDivider(),
            ListTile(
              onTap: onLinkEmail,
              leading: Icon(
                Icons.person_add_alt_1_outlined,
                color: colors.brandPrimary,
              ),
              title: Text(
                'Link Email & Password',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.brandPrimary,
                ),
              ),
            ),
            const _SettingsCardDivider(),
            ListTile(
              onTap: onSignIn,
              leading: Icon(Icons.login_rounded, color: colors.textHeading),
              title: Text(
                'Sign In to Existing Account',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textHeading,
                ),
              ),
            ),
          ],
          if (isConfigured && user != null && !user!.isAnonymous) ...[
            const _SettingsCardDivider(),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              value: scheduledAutoSync,
              onChanged: onToggleScheduledSync,
              activeTrackColor: colors.brandPrimary,
              title: Text(
                'Scheduled Auto-Sync',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textHeading,
                ),
              ),
              subtitle: Text(
                'Every 5 min and on app resume when online',
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.textMuted,
                ),
              ),
            ),
            const _SettingsCardDivider(),
            ListTile(
              onTap: onSignOut,
              leading: Icon(Icons.logout_rounded, color: colors.textMuted),
              title: Text(
                'Sign Out',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textHeading,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _ThemeModeOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeModeOption({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.brandPrimary.withValues(alpha: 0.14)
                  : colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? colors.brandPrimary : colors.inputBorder,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? colors.brandPrimary : colors.textMuted,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          isSelected ? colors.brandPrimary : colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanPrototypeCard extends StatelessWidget {
  final bool isPro;
  final ValueChanged<bool> onSelectPlan;
  final VoidCallback onPreviewPaywall;

  const _PlanPrototypeCard({
    required this.isPro,
    required this.onSelectPlan,
    required this.onPreviewPaywall,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final badgeColor =
        isPro ? AppColors.paceTargetGreen : colors.textMuted;

    return _SettingsSectionCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isPro
                          ? colors.brandPrimary.withValues(alpha: 0.14)
                          : colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isPro
                          ? Icons.workspace_premium_rounded
                          : Icons.layers_outlined,
                      size: 20,
                      color: isPro ? colors.brandPrimary : colors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPro ? 'Upstage Pro' : 'Upstage Free',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: colors.textHeading,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isPro
                              ? 'Unlimited profiles, history, Dark Stage HUD & sync'
                              : '2 profiles • 5 recent runs • Local storage',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ProBadge(
                    label: isPro ? 'PRO' : 'FREE',
                    color: badgeColor,
                    showIcon: isPro,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _PlanModeOption(
                    optionKey: SettingsScreen.freePlanOptionKey,
                    label: 'Free Version',
                    caption: 'Standard limits',
                    icon: Icons.person_outline_rounded,
                    isSelected: !isPro,
                    onTap: () => onSelectPlan(false),
                  ),
                  const SizedBox(width: 10),
                  _PlanModeOption(
                    optionKey: SettingsScreen.proPlanOptionKey,
                    label: 'Pro Version',
                    caption: 'All features',
                    icon: Icons.workspace_premium_rounded,
                    isSelected: isPro,
                    onTap: () => onSelectPlan(true),
                  ),
                ],
              ),
            ],
          ),
        ),
        const _SettingsCardDivider(),
        ListTile(
          key: SettingsScreen.previewPaywallButtonKey,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          onTap: onPreviewPaywall,
          leading: Icon(
            Icons.auto_awesome_outlined,
            size: 20,
            color: colors.brandPrimary,
          ),
          title: Text(
            isPro ? 'View Pro Benefits Sheet' : 'Preview Upgrade Sheet',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: colors.brandPrimary,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _PlanModeOption extends StatelessWidget {
  final Key optionKey;
  final String label;
  final String caption;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _PlanModeOption({
    required this.optionKey,
    required this.label,
    required this.caption,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: optionKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.brandPrimary.withValues(alpha: 0.14)
                  : colors.surfaceLevel2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? colors.brandPrimary : colors.inputBorder,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? colors.brandPrimary : colors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? colors.brandPrimary
                              : colors.textPrimary,
                        ),
                      ),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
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
      ),
    );
  }
}
