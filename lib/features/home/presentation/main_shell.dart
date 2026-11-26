import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../profiles/presentation/profiles_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import 'home_screen.dart';

class MainShell extends StatefulWidget {
  final String speakerName;
  final TargetProfile activeProfile;
  final VoidCallback? onStartPractice;

  const MainShell({
    super.key,
    this.speakerName = 'Speaker',
    this.activeProfile = const TargetProfile(
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    this.onStartPractice,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const List<_ShellTabItem> _tabs = [
    _ShellTabItem(
      label: 'Home',
      activeIcon: Icons.home_rounded,
      inactiveIcon: Icons.home_outlined,
    ),
    _ShellTabItem(
      label: 'Profiles',
      activeIcon: Icons.tune_rounded,
      inactiveIcon: Icons.tune_outlined,
    ),
    _ShellTabItem(
      label: 'Me',
      activeIcon: Icons.person_rounded,
      inactiveIcon: Icons.person_outlined,
    ),
  ];

  int _currentIndex = 0;

  void _selectTab(int index) {
    HapticFeedback.selectionClick();
    if (_currentIndex == index) return;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return EnsureProviderScope(
      child: Scaffold(
        backgroundColor: colors.surfaceLevel0,
        extendBody: true,
        body: IndexedStack(
          index: _currentIndex,
          children: [
            TickerMode(
              enabled: _currentIndex == 0,
              child: HomeScreen(
                speakerName: widget.speakerName,
                activeProfile: widget.activeProfile,
                onStartPractice: widget.onStartPractice,
              ),
            ),
            const ProfilesScreen(),
            _MeTab(fallbackSpeakerName: widget.speakerName),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
            child: Container(
              height: 64,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colors.surfaceLevel1,
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? 0.36
                          : 0.06,
                    ),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: List.generate(_tabs.length, (index) {
                  final tab = _tabs[index];
                  final isSelected = _currentIndex == index;
                  final foreground =
                      isSelected ? Colors.white : colors.textMuted;

                  return Expanded(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _selectTab(index),
                        borderRadius: BorderRadius.circular(999),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.brandPrimary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelected ? tab.activeIcon : tab.inactiveIcon,
                                size: 20,
                                color: foreground,
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  tab.label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellTabItem {
  final String label;
  final IconData activeIcon;
  final IconData inactiveIcon;

  const _ShellTabItem({
    required this.label,
    required this.activeIcon,
    required this.inactiveIcon,
  });
}

class _MeTab extends ConsumerWidget {
  final String fallbackSpeakerName;

  const _MeTab({required this.fallbackSpeakerName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final speakerAsync = ref.watch(speakerNameProvider);
    final savedName = speakerAsync.value?.trim() ?? '';
    final name = savedName.isNotEmpty ? savedName : fallbackSpeakerName;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24.0, 16.0, 24.0, 110.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Me',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
                color: colors.textHeading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Speaker preferences and practice history.',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.surfaceLevel1,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.inputBorder),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        colors.brandPrimary.withValues(alpha: 0.16),
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'S',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.brandPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: colors.textHeading,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.settings_rounded, size: 16),
                    label: const Text('Settings'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
