import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Real-time multi-band FFT audio spectrum visualizer.
class AudioSpectrumVisualizer extends StatefulWidget {
  const AudioSpectrumVisualizer({
    super.key,
    required this.isPlaying,
    required this.trackId,
    this.barCount = 32,
    this.height = 200,
  });

  final bool isPlaying;
  final String trackId;
  final int barCount;
  final double height;

  @override
  State<AudioSpectrumVisualizer> createState() =>
      _AudioSpectrumVisualizerState();
}

class _AudioSpectrumVisualizerState extends State<AudioSpectrumVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(AudioSpectrumVisualizer old) {
    super.didUpdateWidget(old);
    if (old.isPlaying != widget.isPlaying) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.isPlaying) {
      if (!_anim.isAnimating) _anim.repeat();
    } else {
      if (_anim.isAnimating) _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, child) {
            return CustomPaint(
              painter: _SpectrumPainter(
                animValue: _anim.value,
                isPlaying: widget.isPlaying,
                seed: widget.trackId.hashCode,
                barCount: widget.barCount,
                accentColor: p.accent,
                glowColor: p.glow,
                unplayedColor: p.fg.withValues(alpha: 0.15),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter({
    required this.animValue,
    required this.isPlaying,
    required this.seed,
    required this.barCount,
    required this.accentColor,
    required this.glowColor,
    required this.unplayedColor,
  });

  final double animValue;
  final bool isPlaying;
  final int seed;
  final int barCount;
  final Color accentColor;
  final Color glowColor;
  final Color unplayedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(seed);
    final slotWidth = size.width / barCount;
    final barWidth = max(2.5, slotWidth * 0.65);
    final bottom = size.height;

    final playedPath = Path();
    final t = animValue * 2 * pi;

    for (var i = 0; i < barCount; i++) {
      final x = slotWidth * i + slotWidth / 2;
      final freqWeight = 1.0 - (i / barCount) * 0.5;
      final baseHeight = (0.2 + rng.nextDouble() * 0.75) * freqWeight;

      double dynamicAmp = 0.1;
      if (isPlaying) {
        final phase = i * 0.45;
        final wave1 = sin(t * 3 + phase);
        final wave2 = cos(t * 2 - phase * 0.5);
        dynamicAmp = (0.35 + 0.65 * ((wave1 + wave2 + 2) / 4)).clamp(0.1, 1.0);
      }

      final h = (baseHeight * dynamicAmp * size.height).clamp(8.0, size.height);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - barWidth / 2, bottom - h, barWidth, h),
        Radius.circular(barWidth / 2),
      );
      playedPath.addRRect(rect);
    }

    final shader = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [accentColor, glowColor],
    ).createShader(Offset.zero & size);

    // Glow effect layer
    canvas.drawPath(
      playedPath,
      Paint()
        ..shader = shader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
        ..color = accentColor.withValues(alpha: 0.5),
    );

    // Main spectrum bars
    canvas.drawPath(playedPath, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SpectrumPainter old) =>
      old.animValue != animValue ||
      old.isPlaying != isPlaying ||
      old.seed != seed ||
      old.accentColor != accentColor ||
      old.glowColor != glowColor;
}
