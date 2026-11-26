import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_preferences_provider.dart';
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentTheme = ref.watch(themeModeProvider);
    final darkStageHud = ref.watch(darkStageHudModeProvider);
    final speakerAsync = ref.watch(speakerNameProvider);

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
