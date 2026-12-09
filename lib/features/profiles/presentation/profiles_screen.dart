import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/paywall_sheet.dart';
import '../../../core/widgets/pro_badge.dart';
import '../../../core/widgets/pulsing_hero_fab.dart';
import '../../../core/widgets/speaker_avatar.dart';
import '../../settings/presentation/settings_screen.dart';
import '../domain/speech_profile.dart';
import 'providers/profile_providers.dart';
import 'widgets/profile_editor_sheet.dart';

class ProfilesScreen extends StatelessWidget {
  static const Key createProfileButtonKey = Key('profiles_create_button');
  static const Key settingsButtonKey = Key('profiles_settings_button');

  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EnsureProviderScope(
      child: _ProfilesScreenBody(),
    );
  }
}

class _ProfilesScreenBody extends ConsumerWidget {
  const _ProfilesScreenBody();

  Future<void> _openCreateSheet(
    BuildContext context, {
    required bool isAtFreeLimit,
  }) async {
    HapticFeedback.selectionClick();
    if (isAtFreeLimit) {
      final unlocked = await showPaywallSheet(
        context,
        feature: ProFeature.unlimitedProfiles,
      );
      if (!unlocked || !context.mounted) return;
    }
    final created = await showProfileEditorSheet(context);
    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Created "${created.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openEditSheet(
    BuildContext context,
    SpeechProfile profile,
  ) async {
    HapticFeedback.selectionClick();
    final updated = await showProfileEditorSheet(
      context,
      initialProfile: profile,
    );
    if (updated != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Updated "${updated.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _duplicateProfile(
    BuildContext context,
    WidgetRef ref,
    SpeechProfile profile, {
    required bool isAtFreeLimit,
  }) async {
    HapticFeedback.selectionClick();
    if (isAtFreeLimit) {
      final unlocked = await showPaywallSheet(
        context,
        feature: ProFeature.unlimitedProfiles,
      );
      if (!unlocked || !context.mounted) return;
    }
    final copy = await ref
        .read(activeProfileProvider.notifier)
        .duplicateProfile(profile);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Duplicated as "${copy.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _confirmAndDeleteProfile({
    required BuildContext context,
    required WidgetRef ref,
    required SpeechProfile profile,
    required int sessionCount,
  }) async {
    HapticFeedback.selectionClick();
    final colors = context.colors;

    final sessionWarning = sessionCount > 0
        ? 'This will permanently delete "${profile.title}" along with $sessionCount recorded rehearsal ${sessionCount == 1 ? 'session' : 'sessions'}.'
        : 'This will permanently delete "${profile.title}".';
    final activeNote = profile.isActive
        ? ' Another saved profile will automatically become active.'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: colors.surfaceLevel1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Delete Profile?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textHeading,
            ),
          ),
          content: Text(
            '$sessionWarning$activeNote',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.paceRushRed,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    final deleted = await ref
        .read(activeProfileProvider.notifier)
        .deleteProfile(profile.id);
    if (deleted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted "${profile.title}".'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final profilesAsync = ref.watch(profilesListProvider);
    final activeAsync = ref.watch(activeProfileProvider);
    final countsAsync = ref.watch(profileSessionCountsProvider);

    final profiles = profilesAsync.value ?? const <SpeechProfile>[];
    final bool isAtFreeLimit =
        !isPro && profiles.length >= PlanLimits.maxFreeProfiles;
    final SpeechProfile activeProfile = activeAsync.value ??
        (profiles.isNotEmpty
            ? profiles.firstWhere(
                (p) => p.isActive,
                orElse: () => profiles.first,
              )
            : SpeechProfile.defaultCapstone());
    final sessionCounts = countsAsync.value ?? const <String, int>{};
    final bool canDeleteProfiles = profiles.length > 1;

    return Material(
      color: colors.surfaceLevel0,
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 108.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Profiles',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.4,
                            color: colors.textHeading,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Manage your speech pacing presets and targets',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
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
                        key: ProfilesScreen.settingsButtonKey,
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
              const SizedBox(height: 12),
              _buildHeroBanner(
                context: context,
                colors: colors,
                activeProfile: activeProfile,
                isAtFreeLimit: isAtFreeLimit,
              ),
              const SizedBox(height: 14),
              _buildCalibrationCard(
                context: context,
                colors: colors,
                activeProfile: activeProfile,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Saved Profiles',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.3,
                              color: colors.textHeading,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.brandPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isPro
                                ? '${profiles.length}'
                                : '${profiles.length}/${PlanLimits.maxFreeProfiles}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.brandPrimary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isAtFreeLimit) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => showPaywallSheet(
                        context,
                        feature: ProFeature.unlimitedProfiles,
                      ),
                      child: const ProBadge(
                        label: 'GO PRO',
                        showIcon: true,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (profilesAsync.isLoading && profiles.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                _buildSavedProfilesList(
                  context: context,
                  ref: ref,
                  colors: colors,
                  profiles: profiles,
                  sessionCounts: sessionCounts,
                  canDeleteProfiles: canDeleteProfiles,
                  isAtFreeLimit: isAtFreeLimit,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBanner({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechProfile activeProfile,
    required bool isAtFreeLimit,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 44, bottom: 30),
          child: Container(
            width: double.infinity,
            height: 148,
            padding: const EdgeInsets.fromLTRB(148, 16, 18, 16),
            decoration: BoxDecoration(
              color: AppColors.brandPrimary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'ACTIVE SPEECH PROFILE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  activeProfile.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                    height: 1.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${activeProfile.wpmRangeLabel} • ${activeProfile.shortDurationLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.94),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 4,
          top: 0,
          bottom: 30,
          child: IgnorePointer(
            child: Image.asset(
              AppAssets.profilesGraphics,
              width: 146,
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              errorBuilder: (context, error, stackTrace) => SizedBox(
                width: 146,
                child: Center(
                  child: Icon(
                    Icons.tune_rounded,
                    size: 52,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 0,
          child: PulsingHeroFab(
            buttonKey: ProfilesScreen.createProfileButtonKey,
            icon: Icons.add_rounded,
            tooltip: 'New Profile',
            ringBorderColor: colors.surfaceLevel0,
            onPressed: () =>
                _openCreateSheet(context, isAtFreeLimit: isAtFreeLimit),
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationCard({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechProfile activeProfile,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(18),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _CalibrationColumn(
                topLabel: 'Target Cadence',
                value: activeProfile.wpmRangeLabel,
                bottomLabel: 'Target Zone',
                onTap: () => _openEditSheet(context, activeProfile),
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              color: colors.surfaceLevel2,
            ),
            Expanded(
              child: _CalibrationColumn(
                topLabel: 'Duration & Rush Limit',
                value: activeProfile.shortDurationLabel,
                bottomLabel: 'Rush > ${activeProfile.rushThreshold} WPM',
                onTap: () => _openEditSheet(context, activeProfile),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedProfilesList({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required List<SpeechProfile> profiles,
    required Map<String, int> sessionCounts,
    required bool canDeleteProfiles,
    required bool isAtFreeLimit,
  }) {
    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < profiles.length; i++) ...[
            _SavedProfileRow(
              profile: profiles[i],
              canDelete: canDeleteProfiles,
              onActivate: () {
                if (profiles[i].isActive) return;
                HapticFeedback.selectionClick();
                ref
                    .read(activeProfileProvider.notifier)
                    .setActiveProfile(profiles[i].id);
              },
              onEdit: () => _openEditSheet(context, profiles[i]),
              onDuplicate: () => _duplicateProfile(
                context,
                ref,
                profiles[i],
                isAtFreeLimit: isAtFreeLimit,
              ),
              onDelete: () => _confirmAndDeleteProfile(
                context: context,
                ref: ref,
                profile: profiles[i],
                sessionCount: sessionCounts[profiles[i].id] ?? 0,
              ),
            ),
            if (i < profiles.length - 1)
              Container(
                height: 1,
                color: colors.surfaceLevel0,
              ),
          ],
        ],
      ),
    );
  }
}

class _CalibrationColumn extends StatelessWidget {
  final String topLabel;
  final String value;
  final String bottomLabel;
  final VoidCallback? onTap;

  const _CalibrationColumn({
    required this.topLabel,
    required this.value,
    required this.bottomLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        topLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.textMuted,
                        ),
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
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                    color: colors.textHeading,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  bottomLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedProfileRow extends StatelessWidget {
  final SpeechProfile profile;
  final bool canDelete;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  const _SavedProfileRow({
    required this.profile,
    required this.canDelete,
    required this.onActivate,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      key: ValueKey('profile_card_${profile.id}'),
      color: Colors.transparent,
      child: InkWell(
        onTap: onActivate,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 6, 13),
          child: Row(
            children: [
              if (!profile.resolvedAvatar.isNone) ...[
                SpeakerAvatar(
                  avatar: profile.resolvedAvatar,
                  fallbackInitial: profile.title.isNotEmpty
                      ? profile.title.characters.first.toUpperCase()
                      : 'P',
                  radius: 18,
                  borderColor: profile.isActive
                      ? colors.brandPrimary
                      : colors.inputBorder,
                  borderWidth: profile.isActive ? 1.5 : 1,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: colors.textHeading,
                            ),
                          ),
                        ),
                        if (profile.isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.brandPrimary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: colors.brandPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${profile.wpmRangeLabel} • ${profile.compactDurationLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: ValueKey('profile_menu_${profile.id}'),
                tooltip: 'Profile actions',
                color: colors.surfaceLevel1,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 19,
                  color: colors.textMuted,
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'activate':
                      onActivate();
                    case 'edit':
                      onEdit();
                    case 'duplicate':
                      onDuplicate();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  if (!profile.isActive)
                    const PopupMenuItem<String>(
                      value: 'activate',
                      child: Text('Set as Active'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'edit',
                    child: Text('Edit'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'duplicate',
                    child: Text('Duplicate'),
                  ),
                  if (canDelete)
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Text(
                        'Delete',
                        style: TextStyle(color: AppColors.paceRushRed),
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
