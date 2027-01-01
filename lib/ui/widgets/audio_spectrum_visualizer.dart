import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'glass.dart';
import 'ribbon.dart';

/// The logo ribbon moving in place of the cover while a song plays. It is a
/// decoration: nothing here reads the audio.
class RibbonVisualizer extends StatelessWidget {
  const RibbonVisualizer({
    super.key,
    required this.playing,
    required this.onTap,
  });

  final bool playing;

  /// Goes back to the cover.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final caption = AppText.ui(13, color: p.muted);

    Widget ribbon(double waves, double reach, double thickness) => RibbonWave(
      active: playing,
      period: Duration(milliseconds: (waves * 900).round()),
      builder: (context, phase, amplitude, repaint) => CustomPaint(
        painter: RibbonPainter(
          phase: phase,
          amplitude: amplitude.drive(Tween(begin: 0, end: reach)),
          progress: 1,
          rest: p.border,
          thickness: thickness,
          waves: waves,
          repaint: repaint,
        ),
      ),
    );

    return Semantics(
      button: true,
      label: 'Ribbon animation. Show cover',
      excludeSemantics: true,
      onTap: onTap,
      child: GlassCard(
        radius: 24,
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ribbon animation',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: caption,
            ),
            Expanded(
              child: RepaintBoundary(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(opacity: 0.45, child: ribbon(2, 0.3, 5)),
                    ribbon(3, 0.45, 8),
                  ],
                ),
              ),
            ),
            Text(
              'Tap to show cover',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: caption,
            ),
          ],
        ),
      ),
    );
  }
}
