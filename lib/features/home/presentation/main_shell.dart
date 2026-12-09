import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../me/presentation/me_screen.dart';
import '../../profiles/presentation/profiles_screen.dart';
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
  bool _isForward = true;

  void _selectTab(int index) {
    HapticFeedback.selectionClick();
    if (_currentIndex == index) return;
    setState(() {
      _isForward = index > _currentIndex;
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tabs = [
      HomeScreen(
        speakerName: widget.speakerName,
        activeProfile: widget.activeProfile,
        onStartPractice: widget.onStartPractice,
        onOpenProfilesTab: () => _selectTab(1),
      ),
      const ProfilesScreen(),
      MeScreen(
        fallbackSpeakerName: widget.speakerName,
        onTapSavedProfiles: () => _selectTab(1),
        onTapCompletedRuns: () => _selectTab(0),
      ),
    ];

    return EnsureProviderScope(
      child: Scaffold(
        backgroundColor: colors.surfaceLevel0,
        extendBody: true,
        body: ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (currentChild, previousChildren) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  ...previousChildren,
                  ?currentChild,
                ],
              );
            },
            transitionBuilder: (child, animation) {
              final bool isIncoming =
                  child.key == ValueKey<int>(_currentIndex);
              final double slideSign = isIncoming
                  ? (_isForward ? 1.0 : -1.0)
                  : (_isForward ? -1.0 : 1.0);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(slideSign * 0.06, 0.0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey<int>(_currentIndex),
              child: tabs[_currentIndex],
            ),
          ),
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
                border: Border.all(
                  color: colors.inputBorder.withValues(alpha: 0.6),
                ),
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
              child: Stack(
                children: [
                  AnimatedAlign(
                    alignment: Alignment(
                      -1.0 + (2.0 * _currentIndex / (_tabs.length - 1)),
                      0.0,
                    ),
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 1 / _tabs.length,
                      heightFactor: 1.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.brandPrimary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                  Row(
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
                            child: SizedBox(
                              height: double.infinity,
                              child: AnimatedScale(
                                scale: isSelected ? 1.0 : 0.94,
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSelected
                                          ? tab.activeIcon
                                          : tab.inactiveIcon,
                                      size: 20,
                                      color: foreground,
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: AnimatedDefaultTextStyle(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: foreground,
                                        ),
                                        child: Text(tab.label),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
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
