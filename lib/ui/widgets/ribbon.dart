import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'common.dart';
import 'motion.dart';

/// Paints the logo ribbon as a gently waving band in the five brand colors.
/// The part up to [progress] is the ribbon, the rest is a thin line.
class RibbonPainter extends CustomPainter {
  RibbonPainter({
    required this.phase,
    required this.amplitude,
    required this.progress,
    required this.rest,
    this.knob,
    this.knobScale,
    this.thickness = 5,
    this.waves = 3,
    super.repaint,
  });

  /// 0..1, one full shift of the wave.
  final Animation<double>? phase;

  /// 0 (flat line) to 1 (wave fills the height).
  final Animation<double> amplitude;
  final double progress;
  final Color rest;

  /// Color of the music-note handle. Null hides it.
  final Color? knob;
  final Animation<double>? knobScale;
  final double thickness;

  /// Wave crests across the full width.
  final double waves;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final end = size.width * progress.clamp(0.0, 1.0);
    final shift = (phase?.value ?? 0) * 2 * math.pi;
    final reach = math.max(0.0, mid - thickness) * amplitude.value;

    if (end < size.width) {
      canvas.drawLine(
        Offset(end, mid),
        Offset(size.width, mid),
        Paint()
          ..color = rest
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    // Settles onto the line near the handle and at the start, so the handle
    // never jumps up and down.
    double y(double x, double offset) {
      final edge = math.min(1.0, math.min(x, end - x) / 24);
      return mid +
          reach *
              math.max(0.0, edge) *
              math.sin(x / size.width * waves * 2 * math.pi - shift + offset);
    }

    Path strand(double offset) {
      final path = Path()..moveTo(0, y(0, offset));
      for (var x = 3.0; x < end; x += 3) {
        path.lineTo(x, y(x, offset));
      }
      return path..lineTo(end, y(end, offset));
    }

    if (end > 0) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          colors: AppColors.ribbon,
        ).createShader(Rect.fromLTWH(0, 0, math.max(end, 1), size.height));
      if (reach > 0.5) {
        // The ribbon's back side, turned away from the light.
        canvas.drawPath(
          strand(0.9),
          paint
            ..strokeWidth = thickness * 0.7
            ..color = Colors.white.withValues(alpha: 0.4),
        );
      }
      canvas.drawPath(
        strand(0),
        paint
          ..strokeWidth = thickness
          ..color = Colors.white,
      );
    }

    final note = knob;
    if (note != null) {
      final s = 1 + 0.35 * (knobScale?.value ?? 0);
      final fill = Paint()..color = note;
      canvas
        ..save()
        ..translate(end.clamp(7.0, size.width - 7), mid)
        ..scale(s)
        ..drawLine(
          const Offset(6, -2),
          const Offset(6, -19),
          Paint()
            ..color = note
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        )
        ..rotate(-0.4)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 16, height: 12),
          fill,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(RibbonPainter old) =>
      old.progress != progress ||
      old.rest != rest ||
      old.knob != knob ||
      old.thickness != thickness ||
      old.waves != waves;
}

/// Runs a looping wave while [active]; otherwise settles to a calm line.
/// Stays still when the phone asks for reduced motion.
class RibbonWave extends StatefulWidget {
  const RibbonWave({
    super.key,
    required this.active,
    required this.builder,
    this.period = const Duration(seconds: 3),
  });

  final bool active;
  final Duration period;
  final Widget Function(
    BuildContext context,
    Animation<double> phase,
    Animation<double> amplitude,
    Listenable repaint,
  )
  builder;

  @override
  State<RibbonWave> createState() => _RibbonWaveState();
}

class _RibbonWaveState extends State<RibbonWave> with TickerProviderStateMixin {
  late final _phase = AnimationController(vsync: this, duration: widget.period);
  late final _amplitude = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final _repaint = Listenable.merge([_phase, _amplitude]);

  void _sync() {
    if (widget.active && !Motion.reduced(context)) {
      if (!_phase.isAnimating) _phase.repeat();
      _amplitude.forward();
    } else {
      _amplitude.reverse().whenCompleteOrCancel(() {
        if (mounted && _amplitude.isDismissed) _phase.stop();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(RibbonWave old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _phase.dispose();
    _amplitude.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _phase, _amplitude, _repaint);
}

/// The player's progress line: drag or tap to seek. Seeks once, when the
/// finger lifts.
class RibbonSeekBar extends StatefulWidget {
  const RibbonSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.playing = false,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final bool playing;

  @override
  State<RibbonSeekBar> createState() => _RibbonSeekBarState();
}

class _RibbonSeekBarState extends State<RibbonSeekBar>
    with SingleTickerProviderStateMixin {
  late final _grab = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  /// While dragging, show the finger's position instead of the player's.
  double? _drag;

  @override
  void dispose() {
    _grab.dispose();
    super.dispose();
  }

  double get _fraction {
    final total = widget.duration.inMilliseconds;
    if (_drag != null) return _drag!;
    if (total == 0) return 0;
    return (widget.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  void _update(Offset local, double width) {
    if (_drag == null) _grab.forward();
    setState(() => _drag = (local.dx / width).clamp(0.0, 1.0));
  }

  void _commit() {
    final f = _drag;
    _release();
    if (f != null) widget.onSeek(widget.duration * f);
  }

  /// Lets go without seeking, for example when a press turns into a drag.
  void _release() {
    _grab.reverse();
    if (_drag != null) setState(() => _drag = null);
  }

  /// The position [seconds] away from now, kept inside the song.
  Duration _stepped(int seconds) {
    final to = widget.position + Duration(seconds: seconds);
    if (to < Duration.zero) return Duration.zero;
    return to > widget.duration ? widget.duration : to;
  }

  String _spoken(Duration at) =>
      '${formatDuration(at)} of ${formatDuration(widget.duration)}';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = widget.duration * _fraction;
    final time = AppText.ui(
      13,
      color: p.muted,
      weight: FontWeight.w500,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Semantics(
              slider: true,
              label: 'Song position',
              value: _spoken(shown),
              increasedValue: _spoken(_stepped(10)),
              decreasedValue: _spoken(_stepped(-10)),
              onIncrease: () => widget.onSeek(_stepped(10)),
              onDecrease: () => widget.onSeek(_stepped(-10)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Screen readers use the increase and decrease actions.
                excludeFromSemantics: true,
                onHorizontalDragStart: (d) => _update(d.localPosition, width),
                onHorizontalDragUpdate: (d) => _update(d.localPosition, width),
                onHorizontalDragEnd: (_) => _commit(),
                onHorizontalDragCancel: _release,
                onTapDown: (d) => _update(d.localPosition, width),
                onTapUp: (_) => _commit(),
                onTapCancel: _release,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    RepaintBoundary(
                      child: SizedBox(
                        height: 48,
                        width: width,
                        child: RibbonWave(
                          active: widget.playing,
                          builder: (context, phase, amplitude, repaint) =>
                              CustomPaint(
                                painter: RibbonPainter(
                                  phase: phase,
                                  amplitude: amplitude.drive(
                                    Tween(begin: 0, end: 0.28),
                                  ),
                                  progress: _fraction,
                                  rest: p.fg.withValues(alpha: 0.28),
                                  knob: p.fg,
                                  knobScale: _grab,
                                  waves: 6,
                                  repaint: Listenable.merge([repaint, _grab]),
                                ),
                              ),
                        ),
                      ),
                    ),
                    if (_drag != null)
                      Positioned(
                        left: (width * _fraction - 32).clamp(
                          0.0,
                          math.max(0.0, width - 64),
                        ),
                        bottom: 46,
                        width: 64,
                        child: ExcludeSemantics(
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: p.fg,
                              shape: const StadiumBorder(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                formatDuration(shown),
                                textAlign: TextAlign.center,
                                textScaler: TextScaler.noScaling,
                                style: AppText.ui(
                                  14,
                                  weight: FontWeight.w600,
                                  color: p.bg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        Row(
          children: [
            Text(formatDuration(shown), style: time),
            const Spacer(),
            Text(formatDuration(widget.duration), style: time),
          ],
        ),
      ],
    );
  }
}

/// Still ribbon curve for the large mix card on Home.
class RibbonArt extends StatelessWidget {
  const RibbonArt({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(painter: _RibbonArtPainter(), size: Size.infinite),
    ),
  );
}

class _RibbonArtPainter extends CustomPainter {
  const _RibbonArtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shader = const LinearGradient(
      colors: AppColors.ribbon,
    ).createShader(Offset.zero & size);
    Path wave(double lift) => Path()
      ..moveTo(w * 0.06, h * (0.74 + lift))
      ..cubicTo(
        w * 0.30,
        h * 0.60,
        w * 0.34,
        h * (0.16 - lift),
        w * 0.55,
        h * 0.20,
      )
      ..cubicTo(
        w * 0.76,
        h * 0.24,
        w * 0.78,
        h * (0.86 + lift),
        w * 0.97,
        h * 0.90,
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..shader = shader;
    canvas
      ..drawPath(
        wave(0.08),
        paint
          ..strokeWidth = h * 0.12
          ..color = Colors.white.withValues(alpha: 0.35),
      )
      ..drawPath(
        wave(0),
        paint
          ..strokeWidth = h * 0.15
          ..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_RibbonArtPainter old) => false;
}
