import 'package:flutter/material.dart';
import '../../core/theme/hud_colors.dart';
import 'profile_setup_screen.dart';
import 'widgets/onboarding_route.dart';
import 'widgets/onboarding_step_footer.dart';

class WhatIsYourNameStep extends StatelessWidget {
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
    final colors = context.colors;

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
