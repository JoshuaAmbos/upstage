import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../profiles/domain/speech_profile.dart';
import '../../profiles/presentation/providers/profile_providers.dart';
import '../../settings/presentation/settings_screen.dart';

@immutable
class AuthPlaceholderState {
  final bool isSignedIn;
  final String? displayEmail;

  const AuthPlaceholderState({
    this.isSignedIn = false,
    this.displayEmail,
  });
}

final authPlaceholderProvider = Provider<AuthPlaceholderState>((ref) {
  return const AuthPlaceholderState();
});

class MeScreen extends StatelessWidget {
  static const Key settingsButtonKey = Key('me_settings_button');
  static const Key signInPlaceholderButtonKey =
      Key('me_sign_in_placeholder_button');
  static const Key editNameTileKey = Key('me_edit_name_tile');

  final String fallbackSpeakerName;

  const MeScreen({
    super.key,
    this.fallbackSpeakerName = 'Speaker',
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _MeScreenBody(fallbackSpeakerName: fallbackSpeakerName),
    );
  }
}

class _MeScreenBody extends ConsumerWidget {
  final String fallbackSpeakerName;

  const _MeScreenBody({required this.fallbackSpeakerName});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final speakerAsync = ref.watch(speakerNameProvider);
    final authState = ref.watch(authPlaceholderProvider);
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
              Text(
                'Me',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.4,
                  color: colors.textHeading,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Speaker profile and account details',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              _buildIdentityBanner(
                context: context,
                speakerName: resolvedName,
                initial: initial,
                subtitle: authState.isSignedIn && authState.displayEmail != null
                    ? authState.displayEmail!
                    : 'Local Speaker Profile',
              ),
              const SizedBox(height: 16),
              _buildAccountPlaceholderCard(
                context: context,
                colors: colors,
                isDark: isDark,
                authState: authState,
              ),
              const SizedBox(height: 14),
              _buildAccountDetailsCard(
                context: context,
                ref: ref,
                colors: colors,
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
    required String speakerName,
    required String initial,
    required String subtitle,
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
          CircleAvatar(
            radius: 24,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: Colors.white,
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
          const SizedBox(width: 8),
          IconButton(
            key: MeScreen.settingsButtonKey,
            tooltip: 'App Settings',
            icon: const Icon(
              Icons.settings_rounded,
              size: 22,
              color: Colors.white,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAccountPlaceholderCard({
    required BuildContext context,
    required UpstageColors colors,
    required bool isDark,
    required AuthPlaceholderState authState,
  }) {
    final buttonBg = isDark
        ? AppColors.darkButtonDisabledBg
        : AppColors.lightButtonDisabledBg;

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
                child: Text(
                  'Upstage Account',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.textHeading,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.surfaceLevel2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  authState.isSignedIn ? 'Synced' : 'Coming Soon',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.brandPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Sign in to back up your speech profiles, sync rehearsal logs across devices, and export cloud reports.',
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
              onPressed: () {
                HapticFeedback.selectionClick();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Account sign-in and cloud sync will be available in a future update.',
                    ),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: buttonBg,
                foregroundColor: colors.textSecondary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.lock_outline_rounded, size: 18),
              label: const Text(
                'Sign In / Create Account',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildAccountDetailsCard({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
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
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryStat(
                      label: 'Saved Profiles',
                      value: '$totalProfiles',
                    ),
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    color: colors.surfaceLevel2,
                  ),
                  Expanded(
                    child: _SummaryStat(
                      label: 'Completed Runs',
                      value: '$totalSessions',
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
  final String label;
  final String value;

  const _SummaryStat({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: colors.textMuted,
          ),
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
    );
  }
}
