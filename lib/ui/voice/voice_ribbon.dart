import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/motion.dart';

/// What the ribbon of the voice screens is doing.
enum VoiceRibbonMode {
  /// A slow low wave while nothing is heard yet.
  listening,

  /// The wave height follows the voice.
  hearing,

  /// A small tight twist.
  finding,

  /// A straight line, which can show the song's progress.
  done,

  /// Grey and still: voice is not available.
  still,
}

/// The logo ribbon as a twisting band. Moves between the modes in about
/// 250 ms and stays still when the phone asks for reduced motion.
class VoiceRibbon extends StatefulWidget {
  const VoiceRibbon({
    super.key,
    required this.mode,
    this.level,
    this.progress,
    this.height = 96,
  });

  final VoiceRibbonMode mode;

  /// Loudness 0..1.
  final ValueListenable<double>? level;

  /// 0..1 of the song that started, only used in [VoiceRibbonMode.done].
  final double? progress;
  final double height;

  @override
  State<VoiceRibbon> createState() => _VoiceRibbonState();
}

/// Height (0..1), number of waves and how far the wave has moved.
typedef _Shape = ({double amplitude, double waves, double phase});

class _VoiceRibbonState extends State<VoiceRibbon>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..addListener(_tick);
  late final _shape = ValueNotifier<_Shape>((
    amplitude: _target.$1,
    waves: _target.$2,
    phase: 0,
  ));

  Duration _last = Duration.zero;
  bool _reduced = false;

  (double, double) get _target {
    final level = (widget.level?.value ?? 0).clamp(0.0, 1.0);
    return switch (widget.mode) {
      VoiceRibbonMode.listening => (0.3 + 0.4 * level, 2),
      VoiceRibbonMode.hearing => (0.3 + 0.7 * level, 2.5),
      VoiceRibbonMode.finding => (0.2, 6),
      VoiceRibbonMode.done => (0, 2),
      VoiceRibbonMode.still => (0.35, 2),
    };
  }

  /// Eases the shape toward the target and moves the wave along.
  void _tick() {
    final now = _clock.lastElapsedDuration ?? Duration.zero;
    var seconds = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (seconds < 0 || seconds > 0.1) seconds = 0.016;
    final (amplitude, waves) = _target;
    final ease = 1 - math.exp(-seconds / 0.08);
    final old = _shape.value;
    final speed = switch (widget.mode) {
      VoiceRibbonMode.listening => 0.35,
      VoiceRibbonMode.hearing => 0.7,
      _ => 0.9,
    };
    final next = old.amplitude + (amplitude - old.amplitude) * ease;
    // Nothing moves on a flat line, so no more frames are needed.
    if (amplitude == 0 && next < 0.005) {
      _shape.value = (amplitude: 0, waves: waves, phase: 0);
      _clock.stop();
      return;
    }
    _shape.value = (
      amplitude: next,
      waves: old.waves + (waves - old.waves) * ease,
      phase: old.phase + seconds * speed * 2 * math.pi,
    );
  }

  void _sync() {
    if (widget.mode == VoiceRibbonMode.still) {
      _clock.stop();
      _shape.value = (amplitude: 0.35, waves: 2, phase: 0);
    } else if (_reduced) {
      // One fixed drawing per mode, whatever the voice does.
      _clock.stop();
      final amplitude = switch (widget.mode) {
        VoiceRibbonMode.listening || VoiceRibbonMode.hearing => 0.5,
        VoiceRibbonMode.finding => 0.2,
        _ => 0.0,
      };
      _shape.value = (amplitude: amplitude, waves: _target.$2, phase: 0);
    } else if (!_clock.isAnimating &&
        (widget.mode != VoiceRibbonMode.done || _shape.value.amplitude > 0)) {
      _last = Duration.zero;
      _clock.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
    _sync();
  }

  @override
  void didUpdateWidget(VoiceRibbon old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    _shape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: _VoiceRibbonPainter(
              _shape,
              still: widget.mode == VoiceRibbonMode.still,
              progress: widget.mode == VoiceRibbonMode.done
                  ? widget.progress
                  : null,
              grey: p.edge,
              rest: p.fg.withValues(alpha: 0.28),
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceRibbonPainter extends CustomPainter {
  _VoiceRibbonPainter(
    this.shape, {
    required this.still,
    required this.progress,
    required this.grey,
    required this.rest,
  }) : super(repaint: shape);

  final ValueListenable<_Shape> shape;
  final bool still;
  final double? progress;
  final Color grey;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shape.value;
    final mid = size.height / 2;
    final reach = math.max(0.0, mid - 4) * s.amplitude;
    final flat = s.amplitude == 0;

    // A flat band with a position is the song's progress line.
    final done = flat ? progress : null;
    if (done != null) {
      canvas.drawLine(
        Offset(0, mid),
        Offset(size.width, mid),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = rest,
      );
    }
    final end = done == null ? size.width : size.width * done.clamp(0.0, 1.0);
    if (end <= 0) return;

    // The two edges of the band are the same wave a little apart, so the
    // band seems to turn as it moves.
    double y(double x, double twist) {
      final t = x / size.width;
      final envelope = 0.35 + 0.65 * math.sin(math.pi * t);
      return mid +
          reach *
              envelope *
              math.sin(t * s.waves * 2 * math.pi - s.phase + twist);
    }

    Path band(double lift, double twist) {
      final path = Path()..moveTo(0, y(0, lift) - 2.5);
      for (var x = 4.0; x < end; x += 4) {
        path.lineTo(x, y(x, lift) - 2.5);
      }
      path
        ..lineTo(end, y(end, lift) - 2.5)
        ..lineTo(end, y(end, lift + twist) + 2.5);
      for (var x = end - 4; x > 0; x -= 4) {
        path.lineTo(x, y(x, lift + twist) + 2.5);
      }
      return path
        ..lineTo(0, y(0, lift + twist) + 2.5)
        ..close();
    }

    final paint = Paint();
    if (still) {
      paint.color = grey;
    } else {
      paint.shader = const LinearGradient(
        colors: AppColors.ribbon,
      ).createShader(Offset.zero & size);
    }
    canvas.drawPath(band(0, 0.7), paint);
    if (!flat && !still) {
      // A fainter fold behind gives the band some depth.
      paint.color = Colors.white.withValues(alpha: 0.4);
      canvas.drawPath(band(0.9, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_VoiceRibbonPainter old) =>
      old.still != still ||
      old.progress != progress ||
      old.grey != grey ||
      old.rest != rest;
}
