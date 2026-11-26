import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/pacing_spectrum_bar.dart';
import '../domain/speech_profile.dart';
import 'providers/profile_providers.dart';
import 'widgets/profile_editor_sheet.dart';

class ProfilesScreen extends StatelessWidget {
  static const Key createProfileButtonKey = Key('profiles_create_button');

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

  Future<void> _openCreateSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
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
            side: BorderSide(color: colors.inputBorder),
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
    final profilesAsync = ref.watch(profilesListProvider);
    final countsAsync = ref.watch(profileSessionCountsProvider);

    final profiles = profilesAsync.value ?? const <SpeechProfile>[];
    final sessionCounts = countsAsync.value ?? const <String, int>{};

    final existingTitles =
        profiles.map((p) => p.title.trim().toLowerCase()).toSet();
    final availablePresets = TargetProfile.presets
        .where((preset) => !existingTitles.contains(preset.title.toLowerCase()))
        .toList();

    final bool canDeleteProfiles = profiles.length > 1;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24.0, 16.0, 24.0, 110.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profiles',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.5,
                          color: colors.textHeading,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Manage your speech pacing presets and targets.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                          height: 1.4,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  key: ProfilesScreen.createProfileButtonKey,
                  onPressed: () => _openCreateSheet(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.brandPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'New',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (profilesAsync.isLoading && profiles.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ...profiles.map((profile) {
                final sessionCount = sessionCounts[profile.id] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ProfileCard(
                    profile: profile,
                    sessionCount: sessionCount,
                    canDelete: canDeleteProfiles,
                    onActivate: () {
                      if (profile.isActive) return;
                      HapticFeedback.selectionClick();
                      ref
                          .read(activeProfileProvider.notifier)
                          .setActiveProfile(profile.id);
                    },
                    onEdit: () => _openEditSheet(context, profile),
                    onDelete: () => _confirmAndDeleteProfile(
                      context: context,
                      ref: ref,
                      profile: profile,
                      sessionCount: sessionCount,
                    ),
                  ),
                );
              }),
            if (availablePresets.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceLevel1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.inputBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QUICK ADD PRESETS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: colors.brandPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add a built-in speaking preset in one tap.',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: availablePresets.map((preset) {
                        return ActionChip(
                          key: ValueKey('quick_add_preset_${preset.title}'),
                          backgroundColor: colors.surfaceLevel2,
                          side: BorderSide(color: colors.inputBorder),
                          avatar: Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: colors.brandPrimary,
                          ),
                          label: Text(
                            preset.title,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          onPressed: () async {
                            HapticFeedback.selectionClick();
                            final created = await ref
                                .read(activeProfileProvider.notifier)
                                .createProfile(preset, setActive: false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Added "${created.title}".'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final SpeechProfile profile;
  final int sessionCount;
  final bool canDelete;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProfileCard({
    required this.profile,
    required this.sessionCount,
    required this.canDelete,
    required this.onActivate,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      key: ValueKey('profile_card_${profile.id}'),
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: profile.isActive ? null : onActivate,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: profile.isActive ? colors.brandPrimary : colors.inputBorder,
              width: profile.isActive ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Text(
                          profile.title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: colors.textHeading,
                          ),
                        ),
                        if (profile.isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  colors.brandPrimary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: colors.brandPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: ValueKey('edit_profile_${profile.id}'),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Edit profile',
                    onPressed: onEdit,
                  ),
                  if (canDelete)
                    IconButton(
                      key: ValueKey('delete_profile_${profile.id}'),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Delete profile',
                      onPressed: onDelete,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${profile.wpmRangeLabel} • ${profile.durationLabel} • Rush ${profile.rushThresholdLabel}',
                style: TextStyle(
                  fontSize: 13,
                  color: colors.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              PacingSpectrumBar(
                minWpm: profile.minWpm,
                maxWpm: profile.maxWpm,
                rushThreshold: profile.rushThreshold,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$sessionCount ${sessionCount == 1 ? 'rehearsal run' : 'rehearsal runs'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (!profile.isActive) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Tap to set active',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.brandPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
