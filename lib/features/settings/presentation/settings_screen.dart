import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/theme/hud_colors.dart';

class SettingsScreen extends StatelessWidget {
  static const Key darkStageHudSwitchKey = Key('settings_dark_stage_hud_switch');

  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EnsureProviderScope(
      child: _SettingsScreenBody(),
    );
  }
}

class _SettingsScreenBody extends ConsumerStatefulWidget {
  const _SettingsScreenBody();

  @override
  ConsumerState<_SettingsScreenBody> createState() =>
      _SettingsScreenBodyState();
}

class _SettingsScreenBodyState extends ConsumerState<_SettingsScreenBody> {
  late final TextEditingController _nameController;
  bool _nameInitialized = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) return;
    FocusScope.of(context).unfocus();
    await ref.read(speakerNameProvider.notifier).setSpeakerName(trimmed);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Speaker name updated.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _connectAnonymousBackup() async {
    final connected =
        await ref.read(authControllerProvider).ensureAnonymousSession();
    if (connected) {
      await ref.read(syncServiceProvider).syncAll();
    }
    if (!mounted) return;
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

  Future<void> _syncNow() async {
    final syncService = ref.read(syncServiceProvider);
    final ok = await syncService.syncAll();
    if (!mounted) return;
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

  Future<void> _showAuthDialog({required bool isLinking}) async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    String? errorText;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              final email = emailController.text.trim();
              final password = passwordController.text;
              if (email.isEmpty || !email.contains('@')) {
                setDialogState(() => errorText = 'Enter a valid email address.');
                return;
              }
              if (password.length < 6) {
                setDialogState(
                  () => errorText = 'Password must be at least 6 characters.',
                );
                return;
              }

              setDialogState(() {
                isSubmitting = true;
                errorText = null;
              });

              try {
                final auth = ref.read(authControllerProvider);
                if (isLinking) {
                  await auth.linkEmailAndPassword(
                    email: email,
                    password: password,
                  );
                } else {
                  await auth.signInWithEmailAndPassword(
                    email: email,
                    password: password,
                  );
                  await ref.read(syncServiceProvider).syncAll();
                }
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isLinking
                            ? 'Account linked. Check your email if confirmation is enabled.'
                            : 'Signed in as $email.',
                      ),
                    ),
                  );
                }
              } on AuthException catch (e) {
                setDialogState(() {
                  errorText = e.message;
                  isSubmitting = false;
                });
              } catch (_) {
                setDialogState(() {
                  errorText = 'Unable to reach Supabase right now.';
                  isSubmitting = false;
                });
              }
            }

            return AlertDialog(
              title: Text(isLinking ? 'Link Email & Password' : 'Sign In'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isLinking) ...[
                    Text(
                      'Signing in to an existing account will replace local guest data on this device.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'you@example.com',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      hintText: 'At least 6 characters',
                    ),
                    onSubmitted: (_) => isSubmitting ? null : submit(),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorText!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: isSubmitting ? null : submit,
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isLinking ? 'Link Account' : 'Sign In'),
                ),
              ],
            );
          },
        );
      },
    );

    emailController.dispose();
    passwordController.dispose();
  }

  Future<void> _signOut() async {
    await ref.read(authControllerProvider).signOut();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Signed out.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentTheme = ref.watch(themeModeProvider);
    final darkStageHud = ref.watch(darkStageHudModeProvider);
    final speakerAsync = ref.watch(speakerNameProvider);
    final supabaseClient = ref.watch(supabaseClientProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isSyncing = ref.watch(isSyncingProvider);

    if (!_nameInitialized && speakerAsync.hasValue) {
      _nameInitialized = true;
      _nameController.text = speakerAsync.value ?? '';
    }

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
              Text(
                'APPEARANCE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: colors.brandPrimary,
                ),
              ),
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
                      'App & Rehearsal HUD Theme',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textHeading,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Both Home and the Live Rehearsal HUD adapt to your chosen mode.',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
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
                    const SizedBox(height: 12),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        key: SettingsScreen.darkStageHudSwitchKey,
                        contentPadding: EdgeInsets.zero,
                        value: darkStageHud,
                        activeTrackColor: colors.brandPrimary,
                        title: Text(
                          'Dark Stage HUD Mode',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textHeading,
                          ),
                        ),
                        subtitle: Text(
                          'Force low-glare OLED dark theme during Live Sessions only',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textMuted,
                          ),
                        ),
                        onChanged: (enabled) {
                          HapticFeedback.selectionClick();
                          ref
                              .read(darkStageHudModeProvider.notifier)
                              .setEnabled(enabled);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'SPEAKER PROFILE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: colors.brandPrimary,
                ),
              ),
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
                      'Display Name',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.textLabel,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: colors.surfaceLevel2,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.inputBorder),
                            ),
                            child: TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              style: TextStyle(
                                fontSize: 15,
                                color: colors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                filled: false,
                                hintText: 'Enter your name',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                              ),
                              onSubmitted: (_) => _saveName(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: _saveName,
                            child: const Text('Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'OFFLINE TELEMETRY ENGINE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: colors.brandPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceLevel1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.inputBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.brandPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        color: colors.brandPrimary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sherpa-ONNX Zipformer (Streaming)',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textHeading,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '16 kHz PCM • Sub-250ms RAM stream • 7s window',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.textMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: colors.surfaceLevel1,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      title: Text(
                        'Microphone Calibration',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textHeading,
                        ),
                      ),
                      subtitle: Text(
                        '16 kHz PCM • Sub-250ms stream',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.paceTargetGreen
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Ready',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.paceTargetGreen,
                          ),
                        ),
                      ),
                    ),
                    Container(height: 1, color: colors.surfaceLevel0),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      title: Text(
                        'Local Offline Storage',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textHeading,
                        ),
                      ),
                      subtitle: Text(
                        'All speech data is stored privately on this device',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.textMuted,
                        ),
                      ),
                      trailing: Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'ACCOUNT & BACKUP',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: colors.brandPrimary,
                ),
              ),
              const SizedBox(height: 10),
              _AccountBackupCard(
                isConfigured: supabaseClient != null,
                user: currentUser,
                isSyncing: isSyncing,
                onConnectGuest: _connectAnonymousBackup,
                onSyncNow: _syncNow,
                onLinkEmail: () => _showAuthDialog(isLinking: true),
                onSignIn: () => _showAuthDialog(isLinking: false),
                onSignOut: _signOut,
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'Upstage • v1.0.0',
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

class _AccountBackupCard extends StatelessWidget {
  final bool isConfigured;
  final User? user;
  final bool isSyncing;
  final VoidCallback onConnectGuest;
  final VoidCallback onSyncNow;
  final VoidCallback onLinkEmail;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  const _AccountBackupCard({
    required this.isConfigured,
    required this.user,
    required this.isSyncing,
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
    final String subtitle;
    final String badgeLabel;
    final Color badgeColor;

    if (!isConfigured) {
      title = 'Cloud Backup Not Configured';
      subtitle = 'Run with --dart-define-from-file=.env to enable';
      badgeLabel = 'Local';
      badgeColor = colors.textMuted;
    } else if (user == null) {
      title = 'Local Only (Offline)';
      subtitle = 'Connect a guest session for zero-friction backup';
      badgeLabel = 'Offline';
      badgeColor = colors.textMuted;
    } else if (user!.isAnonymous) {
      title = 'Guest Backup Active';
      subtitle = 'Link an email to keep your data across devices';
      badgeLabel = 'Guest';
      badgeColor = AppColors.paceTargetGreen;
    } else {
      title = user!.email ?? 'Linked Account';
      subtitle = 'Account linked and ready for cloud sync';
      badgeLabel = 'Linked';
      badgeColor = AppColors.paceTargetGreen;
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.inputBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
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
            subtitle: Text(
              subtitle,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.textMuted,
              ),
            ),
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
          if (isConfigured && user == null) ...[
            Container(height: 1, color: colors.surfaceLevel0),
            ListTile(
              onTap: onConnectGuest,
              leading: Icon(Icons.cloud_done_outlined, color: colors.brandPrimary),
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
            Container(height: 1, color: colors.surfaceLevel0),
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
            Container(height: 1, color: colors.surfaceLevel0),
            ListTile(
              onTap: onLinkEmail,
              leading: Icon(Icons.person_add_alt_1_outlined,
                  color: colors.brandPrimary),
              title: Text(
                'Link Email & Password',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: colors.brandPrimary,
                ),
              ),
            ),
            Container(height: 1, color: colors.surfaceLevel0),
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
            Container(height: 1, color: colors.surfaceLevel0),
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
      ),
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
