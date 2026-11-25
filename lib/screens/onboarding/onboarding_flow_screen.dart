import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/target_profile.dart';
import '../../core/providers/app_preferences_provider.dart';
import '../../core/theme/hud_colors.dart';
import '../../features/home/presentation/main_shell.dart';
import '../../features/profiles/presentation/providers/profile_providers.dart';
import 'onboarding_ready_screen.dart';
import 'profile_setup_screen.dart';
import 'what_is_your_name_screen.dart';
import 'widgets/onboarding_back_button.dart';
import 'widgets/onboarding_step_footer.dart';

class OnboardingFlowScreen extends StatelessWidget {
  final void Function(String speakerName, TargetProfile profile)? onComplete;

  const OnboardingFlowScreen({
    super.key,
    this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _OnboardingFlowContent(onComplete: onComplete),
    );
  }
}

class _OnboardingFlowContent extends ConsumerStatefulWidget {
  final void Function(String speakerName, TargetProfile profile)? onComplete;

  const _OnboardingFlowContent({
    this.onComplete,
  });

  @override
  ConsumerState<_OnboardingFlowContent> createState() =>
      _OnboardingFlowContentState();
}

class _OnboardingFlowContentState
    extends ConsumerState<_OnboardingFlowContent> {
  final GlobalKey<FormState> _nameFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _customFormKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _minWpmController = TextEditingController();
  final TextEditingController _maxWpmController = TextEditingController();
  final TextEditingController _rushController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();

  int _currentStep = 0;
  bool _isForward = true;
  String _speakerName = '';
  int _selectedProfileIndex = 0;
  TargetProfile _activeProfile = TargetProfile.presets.first;

  @override
  void dispose() {
    _nameController.dispose();
    _titleController.dispose();
    _minWpmController.dispose();
    _maxWpmController.dispose();
    _rushController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _goBack() {
    if (_currentStep <= 0) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isForward = false;
      _currentStep -= 1;
    });
  }

  void _handleNameSubmit() {
    if (!(_nameFormKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _speakerName = _nameController.text.trim();
      _isForward = true;
      _currentStep = 1;
    });
  }

  void _handleProfileSubmit() {
    late final TargetProfile profile;
    if (_selectedProfileIndex == ProfileSetupStep.customOptionIndex) {
      if (!(_customFormKey.currentState?.validate() ?? false)) return;
      profile = TargetProfile(
        title: _titleController.text.trim(),
        minWpm: int.parse(_minWpmController.text.trim()),
        maxWpm: int.parse(_maxWpmController.text.trim()),
        rushThreshold: int.parse(_rushController.text.trim()),
        durationMinutes: int.parse(_durationController.text.trim()),
      );
    } else {
      profile = TargetProfile.presets[_selectedProfileIndex];
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _activeProfile = profile;
      _isForward = true;
      _currentStep = 2;
    });
  }

  void _handleFinish() {
    ref
        .read(speakerNameProvider.notifier)
        .markOnboardingCompletedSync(_speakerName);
    ref
        .read(activeProfileProvider.notifier)
        .saveOnboardingProfile(_activeProfile);

    if (widget.onComplete != null) {
      widget.onComplete!(_speakerName, _activeProfile);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => MainShell(
          speakerName: _speakerName,
          activeProfile: _activeProfile,
        ),
      ),
      (route) => false,
    );
  }

  void _handlePrimaryAction() {
    switch (_currentStep) {
      case 0:
        _handleNameSubmit();
      case 1:
        _handleProfileSubmit();
      case 2:
        _handleFinish();
    }
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return WhatIsYourNameStep(
          key: const ValueKey(0),
          formKey: _nameFormKey,
          controller: _nameController,
          onSubmit: _handleNameSubmit,
        );
      case 1:
        return ProfileSetupStep(
          key: const ValueKey(1),
          speakerName: _speakerName,
          selectedIndex: _selectedProfileIndex,
          onSelectOption: (index) =>
              setState(() => _selectedProfileIndex = index),
          formKey: _customFormKey,
          titleController: _titleController,
          minWpmController: _minWpmController,
          maxWpmController: _maxWpmController,
          rushController: _rushController,
          durationController: _durationController,
          onSubmitCustom: _handleProfileSubmit,
        );
      default:
        return OnboardingReadyStep(
          key: const ValueKey(2),
          speakerName: _speakerName,
          profile: _activeProfile,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentStep > 0) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: colors.surfaceLevel0,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 56,
                child: IgnorePointer(
                  ignoring: _currentStep == 0,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _currentStep > 0 ? 1.0 : 0.0,
                    child: OnboardingBackButton(onPressed: _goBack),
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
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
                          child.key == ValueKey(_currentStep);
                      final double slideSign = isIncoming
                          ? (_isForward ? 1.0 : -1.0)
                          : (_isForward ? -1.0 : 1.0);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: Offset(slideSign * 0.24, 0.0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: _buildStepContent(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(32.0, 12.0, 32.0, 0.0),
                child: OnboardingStepFooter(
                  buttonLabel: _currentStep == 2 ? "Let's Go!" : 'Continue',
                  onPressed: _handlePrimaryAction,
                  currentStep: _currentStep,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
