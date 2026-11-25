import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/constants/app_assets.dart';
import '../../core/theme/hud_colors.dart';
import 'what_is_your_name_screen.dart';
import 'widgets/onboarding_route.dart';

class GetStartedScreen extends StatefulWidget {
  final VoidCallback? onGetStarted;
  final Widget? heroIllustration;

  const GetStartedScreen({
    super.key,
    this.onGetStarted,
    this.heroIllustration,
  });

  @override
  State<GetStartedScreen> createState() => _GetStartedScreenState();
}

class _GetStartedScreenState extends State<GetStartedScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
    final curved = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _fadeAnimation = curved;
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  void _handleGetStarted(BuildContext context) {
    if (widget.onGetStarted != null) {
      widget.onGetStarted!();
      return;
    }
    Navigator.of(context).push(
      buildOnboardingRoute(
        const WhatIsYourNameScreen(),
      ),
    );
  }

  Widget _buildBrandHeader(UpstageColors colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Hero(
          tag: 'upstage_brand_logo',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              AppAssets.logo,
              width: 26,
              height: 26,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                width: 26,
                height: 26,
                color: colors.brandPrimary,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.mic_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Upstage',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: colors.textHeading,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroStage(UpstageColors colors, double heroHeight) {
    final double cardWidth = (heroHeight * 0.78).clamp(200.0, 260.0);
    final double cardHeight = heroHeight * 0.56;

    return Center(
      child: SizedBox(
        width: (cardWidth + 44).clamp(240.0, 312.0),
        height: heroHeight,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: 6,
              child: Transform.rotate(
                angle: -0.055,
                child: Container(
                  width: cardWidth,
                  height: cardHeight,
                  decoration: BoxDecoration(
                    color: colors.brandPrimary
                        .withValues(alpha: colors.heroBackdropAlpha * 0.65),
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: cardWidth,
              height: heroHeight,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      width: cardWidth,
                      height: cardHeight,
                      decoration: BoxDecoration(
                        color: colors.brandPrimary
                            .withValues(alpha: colors.heroBackdropAlpha),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: colors.brandPrimary.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: heroHeight * 0.18,
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: CustomPaint(
                          painter: _AcousticArcsPainter(
                            color: colors.brandPrimary,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: widget.heroIllustration ??
                            Image.asset(
                              AppAssets.speechGraphics,
                              fit: BoxFit.contain,
                              alignment: Alignment.bottomCenter,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                child: Icon(
                                  Icons.record_voice_over_rounded,
                                  size: 64,
                                  color: colors.brandPrimary,
                                ),
                              ),
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: heroHeight * 0.10,
              left: 0,
              child: _HudMicroChip(
                leading: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: colors.paceTarget,
                    shape: BoxShape.circle,
                  ),
                ),
                label: '142 WPM',
                isTabular: true,
              ),
            ),
            Positioned(
              top: heroHeight * 0.24,
              right: 0,
              child: _HudMicroChip(
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _MiniBar(height: 6, color: colors.paceSlow),
                    const SizedBox(width: 2),
                    _MiniBar(height: 11, color: colors.paceTarget),
                    const SizedBox(width: 2),
                    _MiniBar(height: 8, color: colors.brandPrimary),
                  ],
                ),
                label: 'On Pace',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapabilitiesRow(UpstageColors colors) {
    const items = ['Live WPM', 'Rush Alerts', 'On-Device'];
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        for (int i = 0; i < items.length; i++) ...[
          Text(
            items[i],
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: colors.textMuted,
            ),
          ),
          if (i < items.length - 1)
            Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(
                color: colors.brandPrimary.withValues(alpha: 0.7),
                shape: BoxShape.circle,
              ),
            ),
        ],
      ],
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
            final double heroHeight =
                (constraints.maxHeight * 0.38).clamp(190.0, 320.0);

            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: SlideTransition(
                      position: _slideAnimation,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(height: 14),
                            _buildBrandHeader(colors),
                            SizedBox(
                              height: (constraints.maxHeight * 0.035)
                                  .clamp(12.0, 28.0),
                            ),
                            _buildHeroStage(colors, heroHeight),
                            const SizedBox(height: 26),
                            Text.rich(
                              textAlign: TextAlign.center,
                              TextSpan(
                                style: TextStyle(
                                  fontSize: 32,
                                  height: 1.12,
                                  color: colors.textHeading,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'Your Speech,\n',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.8,
                                    ),
                                  ),
                                  TextSpan(
                                    text: 'improved.',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w400,
                                      fontStyle: FontStyle.italic,
                                      color: colors.brandPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 280),
                              child: Text(
                                'Never rush a great point again.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w400,
                                  height: 1.45,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            _buildCapabilitiesRow(colors),
                            const Spacer(),
                            const SizedBox(height: 24),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 28.0),
                              child: SizedBox(
                                width: double.infinity,
                                height: 54,
                                child: ElevatedButton(
                                  onPressed: () => _handleGetStarted(context),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('Get Started'),
                                      SizedBox(width: 8),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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

class _HudMicroChip extends StatelessWidget {
  final Widget leading;
  final String label;
  final bool isTabular;

  const _HudMicroChip({
    required this.leading,
    required this.label,
    this.isTabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
              fontFeatures:
                  isTabular ? const [FontFeature.tabularFigures()] : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBar extends StatelessWidget {
  final double height;
  final Color color;

  const _MiniBar({
    required this.height,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 2.5,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _AcousticArcsPainter extends CustomPainter {
  final Color color;

  const _AcousticArcsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.65, size.height * 0.65);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    paint.color = color.withValues(alpha: 0.24);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 24),
      math.pi * 0.95,
      math.pi * 0.65,
      false,
      paint,
    );

    paint.color = color.withValues(alpha: 0.12);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 38),
      math.pi * 0.90,
      math.pi * 0.72,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _AcousticArcsPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
