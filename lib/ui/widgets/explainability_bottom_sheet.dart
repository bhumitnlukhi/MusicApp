import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import 'common.dart';

/// Human-readable breakdown of why a song was recommended.
Future<void> showWhyThisSong(BuildContext context, Track track) {
  final ranked = context.read<RecommendationController>().explanationFor(
    track.id,
  );
  final p = context.palette;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final sp = sheet.palette;
      final parts = [...?ranked?.parts.entries];
      parts.sort((a, b) => b.value.compareTo(a.value));
      final top = parts.where((e) => e.value > 0.05).take(6).toList();
      final sources = [...?ranked?.sources];

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Artwork(url: track.imageUrl, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Why this song?',
                          style: AppText.ui(
                            16,
                            weight: FontWeight.w700,
                            color: sp.fg,
                          ),
                        ),
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.ui(13, color: sp.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (ranked == null)
                Text(
                  'No ranking breakdown for this track yet. Play it from a personalized row to see signal weights.',
                  style: AppText.ui(13, color: sp.muted, height: 1.4),
                )
              else ...[
                if (sources.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final source in sources)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: sp.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: sp.border),
                          ),
                          child: Text(
                            _sourceLabel(source),
                            style: AppText.mono(11, color: sp.accentText),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                for (final entry in top) ...[
                  _SignalBar(
                    label: _partLabel(entry.key),
                    value: entry.value.clamp(0.0, 1.0),
                    color: sp.accentText,
                    muted: sp.muted,
                    fg: sp.fg,
                    surface: sp.surface,
                  ),
                  const SizedBox(height: 10),
                ],
                if (top.isEmpty)
                  Text(
                    'Signals were too weak to explain — this was mostly a catalog fallback.',
                    style: AppText.ui(13, color: sp.muted, height: 1.4),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'All scoring stays on this device. Nothing is uploaded.',
                style: AppText.ui(11.5, color: p.muted),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SignalBar extends StatelessWidget {
  const _SignalBar({
    required this.label,
    required this.value,
    required this.color,
    required this.muted,
    required this.fg,
    required this.surface,
  });

  final String label;
  final double value;
  final Color color;
  final Color muted;
  final Color fg;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppText.ui(12.5, weight: FontWeight.w600, color: fg),
              ),
            ),
            Text(
              '${(value * 100).round()}%',
              style: AppText.mono(11, color: muted),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 6,
            backgroundColor: surface,
            color: color,
          ),
        ),
      ],
    );
  }
}

String _partLabel(String key) => switch (key) {
      'longTerm' => 'Matches artists you play often',
      'session' => 'Fits what you are listening to now',
      'content' => 'Similar title / album / metadata',
      'collaborative' => 'Often heard with songs you like',
      'search' => 'Related to your recent searches',
      'discovery' => 'Helps you discover something new',
      'freshness' => 'Newer release',
      'context' => 'Fits your language / time of day',
      'sequential' => 'Often follows your last song',
      'relevance' => 'Strong match from the catalog',
      'language' => 'Matches your music languages',
      _ => key,
    };

String _sourceLabel(String source) => switch (source) {
      'station' => 'Radio station',
      'similar' => 'More like this',
      'artist' => 'Artist radio',
      'taste' => 'Your taste',
      'trending' => 'Trending',
      'library' => 'Your library',
      'playlist' => 'Your playlists',
      'cooccur' => 'Co-listening',
      'search' => 'Search',
      'genre' => 'Your genres',
      'chart' => 'Charts',
      'new_release' => 'New release',
      '' => source,
      // Mood tabs use their own name, such as "chill".
      _ => source[0].toUpperCase() + source.substring(1),
    };
