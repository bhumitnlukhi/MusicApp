import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/lyrics_controller.dart';
import 'motion.dart';

/// Precision timing adjustment with live preview via [LyricsController].
Future<void> showLyricsOffsetDialog(BuildContext context) {
  final theme = Theme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => Theme(
      data: theme,
      child: const LyricsOffsetDialog(),
    ),
  );
}

class LyricsOffsetDialog extends StatelessWidget {
  const LyricsOffsetDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lyrics = context.watch<LyricsController>();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'LYRIC TIMING',
              style: AppText.ui(
                11,
                weight: FontWeight.w700,
                color: p.muted,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Shift lyrics earlier (−) or later (+) to match the audio.',
              style: AppText.ui(13, color: p.fg),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(
                    lyrics.offsetLabel,
                    style: AppText.mono(
                      28,
                      weight: FontWeight.w700,
                      color: p.accentText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'current offset',
                    style: AppText.ui(11, color: p.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final step in const [-500, -100, 100, 500]) ...[
                  Expanded(
                    child: Pressable(
                      onTap: () => lyrics.nudgeOffset(step),
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          step > 0 ? '+${step}ms' : '${step}ms',
                          style: AppText.ui(
                            12,
                            weight: FontWeight.w600,
                            color: p.fg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (step != 500) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: lyrics.offsetMs == 0 ? null : lyrics.resetOffset,
                    child: Text(
                      'Reset',
                      style: AppText.ui(13, weight: FontWeight.w600, color: p.muted),
                    ),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.isDark ? p.accent : AppColors.ink,
                      foregroundColor:
                          p.isDark ? AppColors.ink : AppColors.paper,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Done',
                      style: AppText.ui(13, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
