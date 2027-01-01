import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/lyrics_controller.dart';
import 'glass.dart';

/// Timing controls shown under the lyrics top bar, so no line is covered.
class LyricsTimingPanel extends StatelessWidget {
  const LyricsTimingPanel({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lyrics = context.watch<LyricsController>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                'Lyric timing: ${lyrics.offsetLabel}',
                style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
              ),
            ),
            Text(
              'Words late? Tap minus. Early? Tap plus.',
              style: AppText.ui(13, color: p.muted),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final step in const [-500, -100, 100, 500])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(60, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => lyrics.nudgeOffset(step),
                    child: Text('${step > 0 ? '+' : ''}${step / 1000}s'),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: lyrics.offsetMs == 0 ? null : lyrics.resetOffset,
                  child: const Text('Reset'),
                ),
                TextButton(onPressed: onDone, child: const Text('Done')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
