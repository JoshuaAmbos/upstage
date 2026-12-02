import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_assets.dart';
import '../core/database/db_helper.dart';
import '../core/providers/app_preferences_provider.dart';
import '../core/providers/auth_provider.dart';
import '../core/services/sync_service.dart';
import '../core/theme/hud_colors.dart';
import '../features/home/presentation/main_shell.dart';
import 'onboarding/get_started_screen.dart';

class SplashScreen extends StatefulWidget {
  final Duration duration;
  final VoidCallback? onCompleted;

  const SplashScreen({
    super.key,
    this.duration = const Duration(milliseconds: 1450),
    this.onCompleted,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _ringScale;
  late final Animation<double> _ringOpacity;
  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;

  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _logoScale = Tween<double>(begin: 0.76, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.44, curve: Curves.easeOutBack),
      ),
    );
    _logoOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.28, curve: Curves.easeOut),
      ),
    );

    _ringScale = Tween<double>(begin: 0.92, end: 1.65).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.14, 0.72, curve: Curves.easeOutCubic),
      ),
    );
    _ringOpacity = Tween<double>(begin: 0.42, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.14, 0.72, curve: Curves.easeOut),
      ),
    );

    _titleOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.32, 0.66, curve: Curves.easeOut),
      ),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.32, 0.66, curve: Curves.easeOutCubic),
      ),
    );

    _controller.addStatusListener(_onAnimationStatus);
    _controller.forward();
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted || _hasNavigated) {
      return;
    }
    _navigateNext();
  }

  void _navigateNext() {
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    if (widget.onCompleted != null) {
      widget.onCompleted!();
      return;
    }

    DbHelper.instance.getActiveProfile().catchError((Object _) {
      return DbHelper.instance.getActiveProfile();
    });

    try {
      final container = ProviderScope.containerOf(context, listen: false);
      unawaited(
        container.read(authControllerProvider).ensureAnonymousSession().then<void>(
          (ok) async {
            if (ok) {
              await container.read(syncServiceProvider).syncAll();
            }
          },
        ),
      );
    } catch (_) {
      // Allow isolated widget tests without ProviderScope.
    }

    final bool onboardingDone = AppPrefsCache.onboardingCompleted;
    final String savedName = (AppPrefsCache.speakerName?.isNotEmpty ?? false)
        ? AppPrefsCache.speakerName!
        : 'Speaker';

    final Widget destination = onboardingDone
        ? MainShell(speakerName: savedName)
        : const GetStartedScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 520),
        pageBuilder: (context, animation, secondaryAnimation) => destination,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        return Transform.scale(
                          scale: _ringScale.value,
                          child: Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: colors.brandPrimary.withValues(
                                  alpha: _ringOpacity.value,
                                ),
                                width: 2,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    FadeTransition(
                      opacity: _logoOpacity,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Hero(
                          tag: 'upstage_brand_logo',
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Image.asset(
                              AppAssets.logo,
                              width: 96,
                              height: 96,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                width: 96,
                                height: 96,
                                color: colors.brandPrimary,
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.mic_rounded,
                                  size: 44,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              FadeTransition(
                opacity: _titleOpacity,
                child: SlideTransition(
                  position: _titleSlide,
                  child: Text(
                    'Upstage',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: colors.textHeading,
                    ),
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
