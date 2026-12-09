import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/models/user_avatar.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/paywall_sheet.dart';
import '../../../core/widgets/pro_badge.dart';
import '../../../core/widgets/speaker_avatar.dart';
import '../../../core/widgets/supabase_auth_dialog.dart';
import '../../profiles/domain/speech_profile.dart';
import '../../profiles/presentation/providers/profile_providers.dart';
import '../../settings/presentation/settings_screen.dart';
import 'widgets/avatar_picker_sheet.dart';

class MeScreen extends StatelessWidget {
  static const Key settingsButtonKey = Key('me_settings_button');
  static const Key signInPlaceholderButtonKey =
      Key('me_sign_in_placeholder_button');
  static const Key editNameTileKey = Key('me_edit_name_tile');
  static const Key editAvatarTileKey = Key('me_edit_avatar_tile');
  static const Key avatarButtonKey = Key('me_avatar_button');
  static const Key savedProfilesCardKey = Key('me_saved_profiles_card');
  static const Key completedRunsCardKey = Key('me_completed_runs_card');

  final String fallbackSpeakerName;
  final VoidCallback? onTapSavedProfiles;
  final VoidCallback? onTapCompletedRuns;

  const MeScreen({
    super.key,
    this.fallbackSpeakerName = 'Speaker',
    this.onTapSavedProfiles,
    this.onTapCompletedRuns,
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _MeScreenBody(
        fallbackSpeakerName: fallbackSpeakerName,
        onTapSavedProfiles: onTapSavedProfiles,
        onTapCompletedRuns: onTapCompletedRuns,
      ),
    );
  }
}

class _MeScreenBody extends ConsumerWidget {
  final String fallbackSpeakerName;
  final VoidCallback? onTapSavedProfiles;
  final VoidCallback? onTapCompletedRuns;

  const _MeScreenBody({
    required this.fallbackSpeakerName,
    this.onTapSavedProfiles,
    this.onTapCompletedRuns,
  });

  Future<void> _showEditNameDialog(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initialName: currentName),
    );

    if (updated != null && updated.isNotEmpty) {
      await ref.read(speakerNameProvider.notifier).setSpeakerName(updated);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Display name updated.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _openAvatarPicker(
    BuildContext context,
    String initial,
  ) async {
    HapticFeedback.selectionClick();
    await showAvatarPickerSheet(
      context,
      fallbackInitial: initial,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final speakerAsync = ref.watch(speakerNameProvider);
    final userAvatar = ref.watch(userAvatarProvider);
    final supabaseClient = ref.watch(supabaseClientProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isSyncing = ref.watch(isSyncingProvider);
    final profilesAsync = ref.watch(profilesListProvider);
    final countsAsync = ref.watch(profileSessionCountsProvider);

    final persistedName = speakerAsync.value?.trim() ?? '';
    final resolvedName = persistedName.isNotEmpty
        ? persistedName
        : (fallbackSpeakerName.trim().isNotEmpty
            ? fallbackSpeakerName.trim()
            : 'Speaker');
    final initial = resolvedName.isNotEmpty
        ? resolvedName.characters.first.toUpperCase()
        : 'U';

    final profiles = profilesAsync.value ?? const <SpeechProfile>[];
    final sessionCounts = countsAsync.value ?? const <String, int>{};
    final int totalProfiles = profiles.length;
    final int totalSessions =
        sessionCounts.values.fold<int>(0, (sum, count) => sum + count);

    return Material(
      color: colors.surfaceLevel0,
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 108),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Me',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.4,
                        color: colors.textHeading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: Material(
                      color: colors.surfaceLevel1,
                      shape: const CircleBorder(),
                      child: IconButton(
                        key: MeScreen.settingsButtonKey,
                        tooltip: 'Settings',
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.settings_rounded,
                          size: 20,
                          color: colors.textPrimary,
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildIdentityBanner(
                context: context,
                colors: colors,
                userAvatar: userAvatar,
                speakerName: resolvedName,
                initial: initial,
                subtitle: currentUser != null &&
                        !currentUser.isAnonymous &&
                        (currentUser.email?.isNotEmpty ?? false)
                    ? currentUser.email!
                    : 'Local Speaker Profile',
                isPro: isPro,
              ),
              const SizedBox(height: 16),
              _buildAccountCard(
                context: context,
                ref: ref,
                colors: colors,
                isPro: isPro,
                isConfigured: supabaseClient != null,
                user: currentUser,
                isSyncing: isSyncing,
              ),
              const SizedBox(height: 14),
              _buildAccountDetailsCard(
                context: context,
                ref: ref,
                colors: colors,
                userAvatar: userAvatar,
                initial: initial,
                speakerName: resolvedName,
                totalProfiles: totalProfiles,
                totalSessions: totalSessions,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdentityBanner({
    required BuildContext context,
    required UpstageColors colors,
    required UserAvatar userAvatar,
    required String speakerName,
    required String initial,
    required String subtitle,
    required bool isPro,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.brandPrimary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              key: MeScreen.avatarButtonKey,
              customBorder: const CircleBorder(),
              onTap: () => _openAvatarPicker(context, initial),
              child: SpeakerAvatar(
                avatar: userAvatar,
                fallbackInitial: initial,
                radius: 26,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                foregroundColor: Colors.white,
                borderColor: Colors.white.withValues(alpha: 0.38),
                borderWidth: 1.5,
                showEditBadge: true,
                badgeBackgroundColor: colors.surfaceLevel1,
                badgeIconColor: AppColors.brandPrimary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  speakerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              if (isPro) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              } else {
                showPaywallSheet(context);
              }
            },
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: isPro ? 0.24 : 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isPro) ...[
                    const Icon(
                      Icons.workspace_premium_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    isPro ? 'PRO' : 'FREE',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required bool isPro,
    required bool isConfigured,
    required User? user,
    required bool isSyncing,
  }) {
    final String badgeLabel;
    final Color badgeColor;
    final String description;
    final String primaryLabel;
    final IconData primaryIcon;

    if (!isPro && isConfigured) {
      badgeLabel = 'Pro';
      badgeColor = colors.brandPrimary;
      description =
          'Cloud backup and cross-device sync are included with Upstage Pro.';
      primaryLabel = 'Unlock Cloud Sync';
      primaryIcon = Icons.cloud_sync_rounded;
    } else if (!isConfigured) {
      badgeLabel = 'Local';
      badgeColor = colors.textMuted;
      description =
          'Cloud backup is not configured in this build. Launch with Supabase keys to enable sync.';
      primaryLabel = 'Sign In / Create Account';
      primaryIcon = Icons.cloud_off_outlined;
    } else if (user == null) {
      badgeLabel = 'Offline';
      badgeColor = colors.textMuted;
      description =
          'Connect a guest backup session or sign in to back up your speech profiles and rehearsal logs.';
      primaryLabel = 'Connect Guest Backup';
      primaryIcon = Icons.cloud_done_outlined;
    } else if (user.isAnonymous) {
      badgeLabel = 'Guest';
      badgeColor = AppColors.paceTargetGreen;
      description =
          'Guest backup is active. Link an email to keep your profiles and rehearsal logs across devices.';
      primaryLabel = 'Link Email / Create Account';
      primaryIcon = Icons.person_add_alt_1_outlined;
    } else {
      badgeLabel = 'Synced';
      badgeColor = AppColors.paceTargetGreen;
      description =
          'Signed in as ${user.email ?? 'Linked Account'}. Your profiles and rehearsal logs sync to Supabase.';
      primaryLabel = isSyncing ? 'Syncing...' : 'Sync Now';
      primaryIcon = Icons.sync_rounded;
    }

    Future<void> handlePrimaryTap() async {
      HapticFeedback.selectionClick();
      if (!isConfigured) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cloud backup is not configured. Run with --dart-define-from-file=.env.',
            ),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }

      if (!isPro) {
        await showPaywallSheet(context, feature: ProFeature.cloudSync);
        return;
      }

      if (user == null) {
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
        return;
      }

      if (user.isAnonymous) {
        await showSupabaseAuthDialog(context, ref, isLinking: true);
        return;
      }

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
          duration: const Duration(seconds: 3),
        ),
      );
    }

    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Upstage Account',
                          style: TextStyle(
                            fontSize: 16,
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
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                key: MeScreen.signInPlaceholderButtonKey,
                onPressed: isSyncing ? null : handlePrimaryTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(primaryIcon, size: 18),
                label: Text(
                  primaryLabel,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (isPro && isConfigured && (user == null || user.isAnonymous)) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () =>
                      showSupabaseAuthDialog(context, ref, isLinking: false),
                  child: Text(
                    'Sign In to Existing Account',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: colors.brandPrimary,
                    ),
                  ),
                ),
              ),
            ],
            if (isConfigured && user != null && !user.isAnonymous) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () async {
                    await ref.read(authControllerProvider).signOut();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Signed out.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  child: Text(
                    'Sign Out',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAccountDetailsCard({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required UserAvatar userAvatar,
    required String initial,
    required String speakerName,
    required int totalProfiles,
    required int totalSessions,
  }) {
    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            key: MeScreen.editAvatarTileKey,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
            leading: userAvatar.isNone
                ? Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.surfaceLevel2,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.face_rounded,
                      size: 18,
                      color: colors.textMuted,
                    ),
                  )
                : SpeakerAvatar(
                    avatar: userAvatar,
                    fallbackInitial: initial,
                    radius: 17,
                  ),
            title: Text(
              'Profile Avatar',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.textHeading,
              ),
            ),
            subtitle: Text(
              userAvatar.displayLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: colors.textMuted,
              ),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textMuted,
            ),
            onTap: () => _openAvatarPicker(context, initial),
          ),
          Container(
            height: 1,
            color: colors.surfaceLevel0,
          ),
          ListTile(
            key: MeScreen.editNameTileKey,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
            title: Text(
              'Display Name',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.textHeading,
              ),
            ),
            subtitle: Text(
              speakerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: colors.textMuted,
              ),
            ),
            trailing: Icon(
              Icons.edit_rounded,
              size: 18,
              color: colors.textMuted,
            ),
            onTap: () => _showEditNameDialog(context, ref, speakerName),
          ),
          Container(
            height: 1,
            color: colors.surfaceLevel0,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryStat(
                      statKey: MeScreen.savedProfilesCardKey,
                      label: 'Saved Profiles',
                      value: '$totalProfiles',
                      onTap: onTapSavedProfiles == null
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onTapSavedProfiles!();
                            },
                    ),
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    color: colors.surfaceLevel2,
                  ),
                  Expanded(
                    child: _SummaryStat(
                      statKey: MeScreen.completedRunsCardKey,
                      label: 'Completed Runs',
                      value: '$totalSessions',
                      onTap: onTapCompletedRuns == null
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onTapCompletedRuns!();
                            },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  final String initialName;

  const _EditNameDialog({required this.initialName});

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      backgroundColor: colors.surfaceLevel1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      title: Text(
        'Edit Display Name',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: colors.textHeading,
        ),
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          style: TextStyle(color: colors.textPrimary),
          decoration: InputDecoration(
            fillColor: colors.surfaceLevel2,
            hintText: 'Enter your name',
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter a display name.';
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final Key? statKey;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _SummaryStat({
    this.statKey,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: statKey,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.4,
                  color: colors.textHeading,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
