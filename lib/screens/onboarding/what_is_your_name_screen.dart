import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_assets.dart';
import '../../core/providers/app_preferences_provider.dart';
import '../../core/theme/hud_colors.dart';
import '../../core/widgets/speaker_avatar.dart';
import '../../features/me/presentation/widgets/avatar_picker_sheet.dart';
import 'profile_setup_screen.dart';
import 'widgets/onboarding_route.dart';
import 'widgets/onboarding_step_footer.dart';

class WhatIsYourNameStep extends StatelessWidget {
  static const Key browseAvatarsButtonKey =
      Key('onboarding_browse_avatars_button');

  final GlobalKey<FormState> formKey;
  final TextEditingController controller;
  final VoidCallback onSubmit;

  const WhatIsYourNameStep({
    super.key,
    required this.formKey,
    required this.controller,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _WhatIsYourNameStepBody(
        formKey: formKey,
        controller: controller,
        onSubmit: onSubmit,
      ),
    );
  }
}

class _WhatIsYourNameStepBody extends ConsumerWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController controller;
  final VoidCallback onSubmit;

  const _WhatIsYourNameStepBody({
    required this.formKey,
    required this.controller,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final userAvatar = ref.watch(userAvatarProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 20.0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  (constraints.maxHeight - 40.0).clamp(0.0, double.infinity),
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'What should we call you?',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                      height: 1.2,
                      color: colors.textHeading,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "We'll use your name to personalize your experience.",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      height: 1.4,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Your Name',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textLabel,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                    cursorColor: colors.brandPrimary,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Josh',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your name.';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => onSubmit(),
                  ),
                  const SizedBox(height: 24),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) {
                      final trimmed = value.text.trim();
                      final initial = trimmed.isNotEmpty
                          ? trimmed.characters.first.toUpperCase()
                          : 'U';

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Avatar (Optional)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textLabel,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: WhatIsYourNameStep.browseAvatarsButtonKey,
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  FocusScope.of(context).unfocus();
                                  showAvatarPickerSheet(
                                    context,
                                    fallbackInitial: initial,
                                  );
                                },
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Custom / All',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 52,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: AppAssets.userAvatars.length + 1,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 10),
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  final isCustom = userAvatar.isCustom;
                                  return Material(
                                    color: colors.surfaceLevel1,
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        FocusScope.of(context).unfocus();
                                        showAvatarPickerSheet(
                                          context,
                                          fallbackInitial: initial,
                                        );
                                      },
                                      child: isCustom
                                          ? SpeakerAvatar(
                                              avatar: userAvatar,
                                              fallbackInitial: initial,
                                              radius: 24,
                                              borderColor: colors.brandPrimary,
                                              borderWidth: 2,
                                            )
                                          : Container(
                                              width: 48,
                                              height: 48,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: colors.inputBorder,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.add_a_photo_rounded,
                                                size: 20,
                                                color: colors.brandPrimary,
                                              ),
                                            ),
                                    ),
                                  );
                                }

                                final assetPath =
                                    AppAssets.userAvatars[index - 1];
                                final isSelected = userAvatar.isPreset &&
                                    userAvatar.assetPath == assetPath;
                                return Material(
                                  color: Colors.transparent,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    key: ValueKey(
                                      'onboarding_avatar_preset_$index',
                                    ),
                                    customBorder: const CircleBorder(),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      final notifier = ref
                                          .read(userAvatarProvider.notifier);
                                      if (isSelected) {
                                        notifier.clearAvatar();
                                      } else {
                                        notifier.setPresetAvatar(assetPath);
                                      }
                                    },
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      padding: EdgeInsets.all(
                                        isSelected ? 2.5 : 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: colors.surfaceLevel1,
                                        border: Border.all(
                                          color: isSelected
                                              ? colors.brandPrimary
                                              : colors.inputBorder,
                                          width: isSelected ? 2 : 1,
                                        ),
                                      ),
                                      child: ClipOval(
                                        child: Image.asset(
                                          assetPath,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class WhatIsYourNameScreen extends StatefulWidget {
  final ValueChanged<String>? onSubmitted;

  const WhatIsYourNameScreen({
    super.key,
    this.onSubmitted,
  });

  @override
  State<WhatIsYourNameScreen> createState() => _WhatIsYourNameScreenState();
}

class _WhatIsYourNameScreenState extends State<WhatIsYourNameScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleContinue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final name = _controller.text.trim();
    if (widget.onSubmitted != null) {
      widget.onSubmitted!(name);
      return;
    }
    Navigator.of(context).push(
      buildOnboardingRoute(
        ProfileSetupScreen(speakerName: name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: WhatIsYourNameStep(
                formKey: _formKey,
                controller: _controller,
                onSubmit: _handleContinue,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32.0, 12.0, 32.0, 0.0),
              child: OnboardingStepFooter(
                buttonLabel: 'Continue',
                onPressed: _handleContinue,
                currentStep: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
