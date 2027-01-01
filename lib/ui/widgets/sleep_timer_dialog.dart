import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/sleep_timer_controller.dart';
import 'common.dart';
import 'glass.dart';

/// Bottom sheet for setting or stopping the sleep timer.
class SleepTimerDialog extends StatefulWidget {
  const SleepTimerDialog({super.key});

  static Future<void> show(BuildContext context) => showGlassSheet<void>(
    context,
    title: 'Sleep timer',
    subtitle: 'Music stops automatically.',
    builder: (_) => const SleepTimerDialog(),
  );

  @override
  State<SleepTimerDialog> createState() => _SleepTimerDialogState();
}

class _SleepTimerDialogState extends State<SleepTimerDialog> {
  final _minutes = TextEditingController(text: '20');
  String? _error;

  static const _presets = [
    SleepTimerPreset.min15,
    SleepTimerPreset.min30,
    SleepTimerPreset.min45,
    SleepTimerPreset.min60,
    SleepTimerPreset.endOfTrack,
  ];

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  void _pick(SleepTimerController timer, SleepTimerPreset preset) {
    final duration = preset.duration;
    duration == null
        ? timer.setEndOfTrack()
        : timer.startTimer(duration, preset: preset);
    Navigator.of(context).pop();
  }

  void _startCustom(SleepTimerController timer) {
    final minutes = int.tryParse(_minutes.text.trim()) ?? 0;
    if (minutes <= 0) {
      setState(() => _error = 'Enter a number of minutes');
      return;
    }
    timer.startTimer(Duration(minutes: minutes));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final timer = context.watch<SleepTimerController>();
    final remaining = timer.remaining;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (timer.isActive) ...[
          Semantics(
            liveRegion: timer.isEndOfTrack,
            child: Row(
              children: [
                Icon(Icons.timer_outlined, size: 20, color: p.accentText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    remaining == null
                        ? 'Stops when this song ends'
                        : '${formatDuration(remaining)} left, fades out '
                              'in the last 30 seconds',
                    style: AppText.ui(
                      15,
                      weight: FontWeight.w600,
                      color: p.accentText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final preset in _presets) ...[
          Semantics(
            button: true,
            selected: timer.preset == preset,
            child: GlassCard(
              selected: timer.preset == preset,
              onTap: () => _pick(timer, preset),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      preset == SleepTimerPreset.endOfTrack
                          ? 'End of song'
                          : preset.label,
                      style: AppText.ui(16, color: p.fg),
                    ),
                  ),
                  if (timer.preset == preset)
                    Icon(Icons.check_rounded, size: 22, color: p.accentText),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        GlassCard(
          selected: timer.preset == SleepTimerPreset.custom,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: AppText.ui(16, color: p.fg),
                  decoration: InputDecoration(
                    labelText: 'Custom minutes',
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _startCustom(timer),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: OutlinedButton(
                  onPressed: () => _startCustom(timer),
                  child: const Text('Start'),
                ),
              ),
            ],
          ),
        ),
        if (timer.isActive) ...[
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              timer.cancelTimer();
              Navigator.of(context).pop();
            },
            child: const Text('Stop timer'),
          ),
        ],
      ],
    );
  }
}
