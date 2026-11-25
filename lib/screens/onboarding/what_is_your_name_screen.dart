import 'package:flutter/material.dart';
import '../../core/theme/hud_colors.dart';
import 'profile_setup_screen.dart';
import 'widgets/onboarding_route.dart';
import 'widgets/onboarding_step_footer.dart';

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
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: (constraints.maxHeight * 0.24)
                                .clamp(32.0, 200.0),
                          ),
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
                            controller: _controller,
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
                            onFieldSubmitted: (_) => _handleContinue(),
                          ),
                          const Spacer(),
                          const SizedBox(height: 24),
                          OnboardingStepFooter(
                            buttonLabel: 'Continue',
                            onPressed: _handleContinue,
                            currentStep: 0,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
