import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import '../navigation.dart';
import 'common.dart';
import 'glass.dart';

/// Plain reasons why a song was recommended.
Future<void> showWhyThisSong(BuildContext context, Track track) {
  final ranked = context.read<RecommendationController>().explanationFor(
    track.id,
  );
  final parts = [...?ranked?.parts.entries]
    ..sort((a, b) => b.value.compareTo(a.value));
  final reasons = [
    for (final part in parts.where((e) => e.value > 0.05).take(4))
      ?_reason(part.key),
  ];
  final sources = [
    for (final source in ranked?.sources ?? const <String>{})
      if (source.isNotEmpty) _sourceLabel(source),
  ];
  // The screen stays mounted after the sheet closes.
  final screen = context;

  return showGlassSheet<void>(
    context,
    title: 'Why this song?',
    builder: (context) {
      final p = context.palette;

      Widget line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: p.accentText),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: AppText.ui(15, color: p.fg)),
            ),
          ],
        ),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ExcludeSemantics(child: Artwork(url: track.imageUrl, size: 48)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(
                          16,
                          weight: FontWeight.w600,
                          color: p.fg,
                        ),
                      ),
                      Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(14, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reasons.isEmpty && sources.isEmpty)
                  line(
                    Icons.info_outline_rounded,
                    'We have no reasons for this one. Songs picked for you '
                    'show them here.',
                  )
                else ...[
                  for (final (icon, text) in reasons) line(icon, text),
                  if (sources.isNotEmpty)
                    line(
                      Icons.explore_outlined,
                      'Found through: ${sources.join(', ')}.',
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'All scoring stays on this device. Nothing is uploaded.',
            style: AppText.ui(13, color: p.muted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).pop();
              screen.openTasteOnboarding();
            },
            child: const Text(
              'Change my music taste',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      );
    },
  );
}

(IconData, String)? _reason(String key) => switch (key) {
  'longTerm' => (Icons.person_outline_rounded, 'You play this artist often.'),
  'session' => (
    Icons.headphones_rounded,
    'It fits what you are listening to now.',
  ),
  'vector' => (Icons.favorite_border_rounded, 'It is close to your taste.'),
  'content' => (
    Icons.album_outlined,
    'Its title or album is like songs in this session.',
  ),
  'collaborative' => (
    Icons.join_inner_rounded,
    'You often hear it with songs you like.',
  ),
  'search' => (Icons.search_rounded, 'It is related to your recent searches.'),
  'discovery' => (Icons.auto_awesome_outlined, 'It helps you find new music.'),
  'freshness' => (Icons.new_releases_outlined, 'It is a newer release.'),
  'context' => (
    Icons.schedule_rounded,
    'It suits your language and this time of day.',
  ),
  'sequential' => (
    Icons.queue_music_rounded,
    'It often follows your last song.',
  ),
  'relevance' => (
    Icons.music_note_rounded,
    'It is a strong match from the catalog.',
  ),
  'language' => (Icons.language_rounded, 'It matches your music languages.'),
  _ => null,
};

String _sourceLabel(String source) => switch (source) {
  'station' => 'radio station',
  'similar' => 'more like this',
  'artist' => 'artist radio',
  'taste' => 'your taste',
  'trending' => 'trending',
  'library' => 'your library',
  'playlist' => 'your playlists',
  'cooccur' => 'songs played together',
  'search' => 'search',
  'genre' => 'your genres',
  'chart' => 'charts',
  'new_release' => 'new releases',
  // Mood tabs use their own name, such as "chill".
  _ => source,
};
