import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/sleep_timer_controller.dart';
import 'common.dart';

/// Modal dialog/sheet for selecting a Sleep Timer.
class SleepTimerDialog extends StatefulWidget {
  const SleepTimerDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const SleepTimerDialog(),
    );
  }

  @override
  State<SleepTimerDialog> createState() => _SleepTimerDialogState();
}

class _SleepTimerDialogState extends State<SleepTimerDialog> {
  final _customMinutesController = TextEditingController(text: '20');

  @override
  void dispose() {
    _customMinutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final timer = context.watch<SleepTimerController>();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: p.border),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.paddingOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: p.muted.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Icon(Icons.bedtime_rounded, color: p.accentText, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'SLEEP TIMER',
                  style: AppText.ui(
                    16,
                    weight: FontWeight.w800,
                    color: p.fg,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              if (timer.isActive)
                TextButton(
                  onPressed: () {
                    timer.cancelTimer();
                    Navigator.of(context).pop();
                  },
                  child: Text(
                    'TURN OFF',
                    style: AppText.ui(
                      12,
                      weight: FontWeight.w700,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (timer.isActive && timer.remaining != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: p.accentText, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active Countdown',
                          style: AppText.ui(12, weight: FontWeight.w600, color: p.fg),
                        ),
                        Text(
                          '${formatDuration(timer.remaining!)} remaining · Smooth fade-out at 0:30',
                          style: AppText.ui(11, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Preset Options
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined, color: p.fg),
            title: Text('15 Minutes', style: AppText.ui(14, color: p.fg, weight: FontWeight.w600)),
            trailing: timer.preset == SleepTimerPreset.min15
                ? Icon(Icons.check_circle_rounded, color: p.accentText)
                : null,
            onTap: () {
              timer.startTimer(const Duration(minutes: 15), preset: SleepTimerPreset.min15);
              Navigator.of(context).pop();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined, color: p.fg),
            title: Text('30 Minutes', style: AppText.ui(14, color: p.fg, weight: FontWeight.w600)),
            trailing: timer.preset == SleepTimerPreset.min30
                ? Icon(Icons.check_circle_rounded, color: p.accentText)
                : null,
            onTap: () {
              timer.startTimer(const Duration(minutes: 30), preset: SleepTimerPreset.min30);
              Navigator.of(context).pop();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined, color: p.fg),
            title: Text('45 Minutes', style: AppText.ui(14, color: p.fg, weight: FontWeight.w600)),
            trailing: timer.preset == SleepTimerPreset.min45
                ? Icon(Icons.check_circle_rounded, color: p.accentText)
                : null,
            onTap: () {
              timer.startTimer(const Duration(minutes: 45), preset: SleepTimerPreset.min45);
              Navigator.of(context).pop();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined, color: p.fg),
            title: Text('60 Minutes', style: AppText.ui(14, color: p.fg, weight: FontWeight.w600)),
            trailing: timer.preset == SleepTimerPreset.min60
                ? Icon(Icons.check_circle_rounded, color: p.accentText)
                : null,
            onTap: () {
              timer.startTimer(const Duration(minutes: 60), preset: SleepTimerPreset.min60);
              Navigator.of(context).pop();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.music_note_rounded, color: p.fg),
            title: Text('End of Current Track', style: AppText.ui(14, color: p.fg, weight: FontWeight.w600)),
            subtitle: Text('Stops playback when the current track finishes.', style: AppText.ui(11.5, color: p.muted)),
            trailing: timer.preset == SleepTimerPreset.endOfTrack
                ? Icon(Icons.check_circle_rounded, color: p.accentText)
                : null,
            onTap: () {
              timer.setEndOfTrack();
              Navigator.of(context).pop();
            },
          ),

          const SizedBox(height: 10),
          // Custom Duration Picker
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customMinutesController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Custom Minutes',
                    labelStyle: AppText.ui(12, color: p.muted),
                    filled: true,
                    fillColor: p.bg,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: p.border),
                    ),
                  ),
                  style: AppText.ui(14, color: p.fg),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  final mins = int.tryParse(_customMinutesController.text.trim()) ?? 20;
                  if (mins > 0) {
                    timer.startTimer(Duration(minutes: mins), preset: SleepTimerPreset.custom);
                    Navigator.of(context).pop();
                  }
                },
                child: Text('SET', style: AppText.ui(13, weight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
