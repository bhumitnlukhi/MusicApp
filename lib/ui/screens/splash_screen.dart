import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/motion.dart';
import 'home_shell.dart';
import 'onboarding_screen.dart';

/// Animated splash for Melofy.
///
/// The Android launch screen (`launch_background.xml`) draws the exact same
/// first frame: dark ink, centered glow, top accent line, and the logo badge
/// with its rings. This screen starts from that frame, so nothing jumps when
/// Flutter takes over, then the title, tagline and equalizer come in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.showOnboarding});

  final bool showOnboarding;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;

  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _taglineGrow;
  late final Animation<double> _equalizerFade;

  static const String logoAsset = 'assets/images/app_logo.png';
  static const String splashImageAsset = 'assets/images/splash_image.png';

  // Badge geometry. Keep in sync with res/drawable/launch_background.xml.
  static const double _badgeSize = 104;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    // Ambient pulse around the logo badge. Starts at 0, which is the exact
    // look of the native launch screen.
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _titleFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.1, 0.6, curve: Curves.easeOut),
    );

    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.1, 0.65, curve: Curves.easeOutCubic),
          ),
        );

    _taglineGrow = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.4, 0.85, curve: Curves.easeOutCubic),
    );

    _equalizerFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.55, 1.0, curve: Curves.easeOut),
    );

    // Hold the first frame for a beat so the native-to-Flutter hand-off is
    // not followed by an instant jump, then animate the rest in.
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (mounted) _entranceController.forward();
    });
    _scheduleNavigation();
  }

  Future<void> _scheduleNavigation() async {
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    if (!mounted) return;

    final target = widget.showOnboarding
        ? const OnboardingScreen()
        : const HomeShell();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 800),
        pageBuilder: (_, _, _) => target,
        transitionsBuilder: (_, animation, secondaryAnimation, child) {
          final curved = Motion.decelerate.transform(animation.value);
          return FadeTransition(
            opacity: animation,
            child: Transform.scale(
              scale: 0.94 + (0.06 * curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      dark: true,
      child: Scaffold(
        backgroundColor: AppColors.ink,
        body: Stack(
          children: [
            // Ambient glow, centered like the native launch screen.
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) {
                  final pulse = _pulseController.value;
                  return CustomPaint(
                    painter: _BackgroundGlowPainter(
                      glowColor: AppColors.lime.withValues(
                        alpha: 0.12 + (pulse * 0.08),
                      ),
                      pulseFactor: pulse,
                    ),
                  );
                },
              ),
            ),

            // Top accent line.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      AppColors.lime,
                      Color(0xFF3DF2E0),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Logo badge: dead center, fully visible from the first frame.
            Center(child: _buildLogo()),

            // Title and tagline, just below the badge.
            Align(
              alignment: Alignment.center,
              child: Transform.translate(
                offset: const Offset(0, 150),
                child: _buildTitle(),
              ),
            ),

            // Equalizer + status, pinned to the bottom.
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: SafeArea(
                  top: false,
                  child: FadeTransition(
                    opacity: _equalizerFade,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const EqualizerBars(
                          playing: true,
                          color: AppColors.lime,
                          size: 28,
                          bars: 5,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'INITIALIZING...',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 2.0,
                            color: AppColors.mutedOnInk.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final pulse = _pulseController.value;
        return SizedBox(
          width: 180,
          height: 180,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer pulse ring 1
              Container(
                width: 140 + (pulse * 20),
                height: 140 + (pulse * 20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.lime.withValues(alpha: (1.0 - pulse) * 0.15),
                ),
              ),
              // Outer pulse ring 2
              Container(
                width: 120 + (pulse * 10),
                height: 120 + (pulse * 10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.lime.withValues(
                      alpha: 0.3 - (pulse * 0.15),
                    ),
                    width: 1.5,
                  ),
                ),
              ),
              // Badge
              Container(
                width: _badgeSize,
                height: _badgeSize,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.inkSurface,
                  border: Border.all(
                    color: AppColors.lime.withValues(alpha: 0.8),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.lime.withValues(
                        alpha: 0.35 + (pulse * 0.15),
                      ),
                      blurRadius: 28 + (pulse * 12),
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Image.asset(
                  logoAsset,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Image.asset(
                    splashImageAsset,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.graphic_eq_rounded,
                      size: 54,
                      color: AppColors.lime,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTitle() {
    return FadeTransition(
      opacity: _titleFade,
      child: SlideTransition(
        position: _titleSlide,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'MELOFY',
              style: GoogleFonts.bebasNeue(
                fontSize: 52,
                height: 1.0,
                letterSpacing: 6.0,
                color: AppColors.paper,
                shadows: [
                  Shadow(
                    color: AppColors.lime.withValues(alpha: 0.5),
                    blurRadius: 16,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Tagline: the lime rules grow outward as the text appears.
            AnimatedBuilder(
              animation: _taglineGrow,
              builder: (context, _) {
                final t = _taglineGrow.value;
                return Opacity(
                  opacity: t,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16 * t,
                        height: 1.5,
                        color: AppColors.lime,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'FEEL THE RHYTHM',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 3.5,
                          color: AppColors.mutedOnInk,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 16 * t,
                        height: 1.5,
                        color: AppColors.lime,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Radial glow centered on the screen (matches the native launch screen).
class _BackgroundGlowPainter extends CustomPainter {
  _BackgroundGlowPainter({required this.glowColor, required this.pulseFactor});

  final Color glowColor;
  final double pulseFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * (0.65 + (pulseFactor * 0.1));

    final paint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 0.8,
        colors: [
          glowColor,
          glowColor.withValues(alpha: 0.05),
          Colors.transparent,
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _BackgroundGlowPainter oldDelegate) {
    return oldDelegate.glowColor != glowColor ||
        oldDelegate.pulseFactor != pulseFactor;
  }
}
