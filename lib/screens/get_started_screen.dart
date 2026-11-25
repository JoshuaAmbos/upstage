import 'package:flutter/material.dart';
import '../core/constants/app_assets.dart';
import '../core/theme/hud_colors.dart';
import 'what_is_your_name_screen.dart';

class GetStartedScreen extends StatelessWidget {
  final VoidCallback? onGetStarted;
  final Widget? logo;

  const GetStartedScreen({
    super.key,
    this.onGetStarted,
    this.logo,
  });

  Widget _buildLogo(UpstageColors colors) {
    final placeholder = Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        color: colors.placeholder,
        borderRadius: BorderRadius.circular(16),
      ),
    );

    return SizedBox(
      width: 92,
      height: 92,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: logo ??
            Image.asset(
              AppAssets.logo,
              width: 92,
              height: 92,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => placeholder,
            ),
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
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height:
                              (constraints.maxHeight * 0.12).clamp(24.0, 96.0),
                        ),
                        _buildLogo(colors),
                        const SizedBox(height: 28),
                        Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: 32,
                              height: 1.15,
                              color: colors.textPrimary,
                            ),
                            children: const [
                              TextSpan(
                                text: 'Your Speech,\n',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              TextSpan(
                                text: 'improved.',
                                style: TextStyle(
                                  fontWeight: FontWeight.normal,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 54),
                        Text(
                          'Never rush a great point again.',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            color: colors.textMuted,
                          ),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 28.0),
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: onGetStarted ??
                                  () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const WhatIsYourNameScreen(),
                                      ),
                                    );
                                  },
                              child: const Text('Get Started'),
                            ),
                          ),
                        ),
                      ],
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
