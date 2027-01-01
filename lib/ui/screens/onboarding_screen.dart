import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/library_controller.dart';
import '../widgets/motion.dart';
import 'home_shell.dart';
import 'privacy_policy_screen.dart';
import 'taste_onboarding_screen.dart';

/// First-launch welcome screen. Dark in both themes, to sit on the photo.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  static const heroAsset = 'assets/images/onboarding_hero.webp';

  void _start(BuildContext context) {
    // Welcome → taste quiz → home. The quiz marks onboarding as done, so
    // closing the app half way brings it back next time.
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => const TasteOnboardingScreen(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _skip(BuildContext context) async {
    final navigator = Navigator.of(context);
    await context.read<LibraryController>().completeOnboarding();
    if (!navigator.mounted) return;
    navigator.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomeShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.dark,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          systemNavigationBarColor: AppPalette.dark.bg,
        ),
        child: Builder(
          builder: (context) {
            final size = MediaQuery.sizeOf(context);
            // Wide screens put the photo beside the text, not above it.
            final wide = size.width > size.height;
            return Scaffold(
              body: wide
                  ? Row(
                      children: [
                        const Expanded(child: _Hero(sideways: true)),
                        Expanded(
                          child: SafeArea(
                            left: false,
                            child: Center(
                              child: SingleChildScrollView(
                                child: _content(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  // Fills the screen, and scrolls when the text is large.
                  : LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: size.height * 0.3,
                                    ),
                                    child: const _Hero(),
                                  ),
                                ),
                                SafeArea(top: false, child: _content(context)),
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

  Widget _content(BuildContext context) {
    final p = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(
            child: Semantics(
              header: true,
              child: Text(
                'Songs that know your languages',
                // Already large: growing it further would break words.
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.3),
                style: AppText.display(
                  math.min(44, width * 0.115),
                  color: p.fg,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Entrance(
            index: 1,
            child: Text(
              'Pick what you listen to. Melofy builds your first mix from it, '
              'no account needed.',
              style: AppText.ui(16, color: p.fg, height: 1.45),
            ),
          ),
          const SizedBox(height: 20),
          Entrance(
            index: 2,
            child: FilledButton(
              onPressed: () => _start(context),
              child: const Text('Choose my music'),
            ),
          ),
          const SizedBox(height: 8),
          Entrance(
            index: 3,
            child: TextButton(
              onPressed: () => _skip(context),
              style: TextButton.styleFrom(foregroundColor: p.fg),
              child: const Text('Skip for now'),
            ),
          ),
          Entrance(
            index: 4,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: p.muted,
                textStyle: AppText.ui(
                  13,
                ).copyWith(decoration: TextDecoration.underline),
              ),
              child: const Text('Privacy policy'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The photo, faded into the solid background where the text starts.
class _Hero extends StatelessWidget {
  const _Hero({this.sideways = false});

  /// Fades to the right instead of downwards.
  final bool sideways;

  @override
  Widget build(BuildContext context) {
    final bg = context.palette.bg;
    return ExcludeSemantics(
      child: Stack(
        children: [
          // One pixel short, so the photo's soft edge stays under the fade.
          Positioned.fill(
            right: sideways ? 1 : 0,
            bottom: sideways ? 0 : 1,
            child: Image.asset(
              OnboardingScreen.heroAsset,
              fit: BoxFit.cover,
              // Keeps the face in view when the box is short.
              alignment: const Alignment(0, -0.35),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: sideways ? Alignment.centerLeft : Alignment.topCenter,
                  end: sideways
                      ? Alignment.centerRight
                      : Alignment.bottomCenter,
                  colors: [bg.withValues(alpha: 0), bg],
                  // Solid before the edge, so no line shows where the text begins.
                  stops: const [0.6, 0.98],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
