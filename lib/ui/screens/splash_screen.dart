import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/motion.dart';
import 'home_shell.dart';
import 'onboarding_screen.dart';

/// Splash for Melofy. Always dark.
///
/// The first frame is exactly the native launch screen: the logo centred on
/// ink, [logoWidth] wide (`launch_background.xml`, the Android 12 splash icon
/// and `LaunchScreen.storyboard`). Then the ribbon runs out of the logo and the
/// word comes in. Nothing here waits for the network.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.showOnboarding});

  final bool showOnboarding;

  static const logoAsset = 'assets/images/splash_mark.png';

  /// Keep in sync with the native launch images.
  static const double logoWidth = 144;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final _ribbon = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.75, curve: Curves.easeOutCubic),
  );
  late final _word = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.4, 1, curve: Curves.easeOut),
  );
  Timer? _leave;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    // Hold the native splash until the logo is decoded, so it never blinks.
    final binding = WidgetsBinding.instance..deferFirstFrame();
    precacheImage(const AssetImage(SplashScreen.logoAsset), context)
        .timeout(const Duration(milliseconds: 400), onTimeout: () {})
        .whenComplete(() {
          binding.allowFirstFrame();
          if (mounted) _start();
        });
    if (widget.showOnboarding) {
      unawaited(
        precacheImage(
          const AssetImage(OnboardingScreen.heroAsset),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _start() {
    final reduced = Motion.reduced(context);
    if (reduced) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
    _leave = Timer(Duration(milliseconds: reduced ? 500 : 850), _open);
  }

  void _open() {
    if (!mounted) return;
    final target = widget.showOnboarding
        ? const OnboardingScreen()
        : const HomeShell();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, _, _) => target,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _leave?.cancel();
    _ribbon.dispose();
    _word.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const p = AppPalette.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        systemNavigationBarColor: p.bg,
      ),
      child: Scaffold(
        backgroundColor: p.bg,
        body: LayoutBuilder(
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: CustomPaint(painter: _SplashRibbonPainter(_ribbon)),
              ),
              Center(
                child: Image.asset(
                  SplashScreen.logoAsset,
                  width: SplashScreen.logoWidth,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: constraints.maxHeight / 2 + 96,
                child: FadeTransition(
                  opacity: _word,
                  child: Text(
                    'Melofy',
                    textAlign: TextAlign.center,
                    // A wordmark, not reading text.
                    textScaler: TextScaler.noScaling,
                    style: AppText.display(48, color: p.fg),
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

/// Two bands of the logo ribbon that run from the logo to the screen edges.
class _SplashRibbonPainter extends CustomPainter {
  _SplashRibbonPainter(this.reveal) : super(repaint: reveal);

  final Animation<double> reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final t = reveal.value;
    if (t == 0) return;
    // Where the band leaves the logo, measured from the centre.
    const start = SplashScreen.logoWidth * 0.36;
    final mid = size.width / 2;
    final length = mid - start;
    final y = size.height / 2;

    // Left band, drawn from the screen edge (x = 0) to the logo.
    Path band() {
      double x(double f) => length * f;
      return Path()
        ..moveTo(0, y + 20)
        ..cubicTo(x(0.25), y, x(0.42), y - 30, x(0.64), y - 30)
        ..cubicTo(x(0.80), y - 30, x(0.92), y - 14, x(1), y - 2)
        ..lineTo(x(1), y + 14)
        ..cubicTo(x(0.86), y + 4, x(0.74), y - 4, x(0.60), y - 3)
        ..cubicTo(x(0.40), y - 2, x(0.20), y + 18, 0, y + 24)
        ..close();
    }

    void draw(List<Color> colors) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(length * (1 - t), 0, length, size.height))
        ..drawPath(
          band(),
          Paint()
            ..shader = LinearGradient(
              colors: [
                colors.first.withValues(alpha: 0.48),
                colors.last.withValues(alpha: 0.48),
                colors.last.withValues(alpha: 0),
              ],
              // Gone before it meets the logo, so it has no cut end.
              stops: const [0, 0.7, 0.98],
            ).createShader(Rect.fromLTWH(0, 0, length, size.height)),
        )
        ..restore();
    }

    draw([AppColors.ribbon[0], AppColors.ribbon[1]]);
    canvas
      ..save()
      ..translate(size.width, 0)
      ..scale(-1, 1);
    draw([AppColors.ribbon[4], AppColors.ribbon[3]]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SplashRibbonPainter old) => false;
}
