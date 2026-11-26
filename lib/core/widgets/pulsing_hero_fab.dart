import 'package:flutter/material.dart';
import '../theme/hud_colors.dart';

class PulsingHeroFab extends StatefulWidget {
  final Key buttonKey;
  final IconData icon;
  final String tooltip;
  final Color ringBorderColor;
  final VoidCallback onPressed;

  const PulsingHeroFab({
    super.key,
    required this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.ringBorderColor,
    required this.onPressed,
  });

  @override
  State<PulsingHeroFab> createState() => _PulsingHeroFabState();
}

class _PulsingHeroFabState extends State<PulsingHeroFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  late final Animation<double> _buttonBreath;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 1.44).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );
    _pulseOpacity = Tween<double>(begin: 0.45, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOut,
      ),
    );
    _buttonBreath = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.06)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.06, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return Transform.scale(
                  scale: _pulseScale.value,
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.brandPrimary
                          .withValues(alpha: _pulseOpacity.value),
                    ),
                  ),
                );
              },
            ),
          ),
          ScaleTransition(
            scale: _buttonBreath,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.brandPrimary,
                border: Border.all(
                  color: widget.ringBorderColor,
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandPrimary.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: IconButton(
                  key: widget.buttonKey,
                  tooltip: widget.tooltip,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    widget.icon,
                    size: 25,
                    color: Colors.white,
                  ),
                  onPressed: widget.onPressed,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
