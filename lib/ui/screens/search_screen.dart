import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/catalog.dart';
import '../../data/lyrics_repository.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../recommendation/controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';
import 'discover_screen.dart';

/// Search tab (light): trending + genres when idle, live results when typing.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.focusNode});

  final FocusNode? focusNode;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  int _filter = 0; // 0 All, 1 Songs, 2 Artists, 3 Albums, 4 Lyrics

  static const _filters = ['All', 'Songs', 'Artists', 'Albums', 'Lyrics'];

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      dark: false,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          return Scaffold(
            body: SafeArea(
              bottom: false,
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.translucent,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: ScreenHeader(
                        label: '02',
                        title: 'Search',
                        actions: [
                          IconBtn(
                            Icons.settings_rounded,
                            tooltip: 'Settings',
                            onTap: context.openSettings,
                          ),
                        ],
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextField(
                          controller: _controller,
                          focusNode: widget.focusNode,
                          onChanged: _onChanged,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (t) => setState(() => _query = t.trim()),
                          style: AppText.ui(14, color: p.fg),
                          decoration: InputDecoration(
                            hintText: _filter == 4
                                ? 'Search by lyric snippet...'
                                : 'Artists, songs, albums, lyrics...',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: p.muted,
                              size: 20,
                            ),
                            suffixIcon: _controller.text.isEmpty
                                ? null
                                : IconBtn(
                                    Icons.close_rounded,
                                    size: 18,
                                    tooltip: 'Clear',
                                    onTap: () {
                                      _controller.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                          ),
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: PillTabs(
                            tabs: _filters,
                            selected: _filter,
                            onChanged: (i) => setState(() => _filter = i),
                          ),
                        ),
                      ),
                    if (_query.isEmpty)
                      const SliverToBoxAdapter(child: _BrowseContent())
                    else if (_filter == 4)
                      SliverToBoxAdapter(
                        child: _LyricsSearchResults(
                          key: ValueKey('lyrics-$_query'),
                          query: _query,
                        ),
                      )
                    else
                      SliverToBoxAdapter(
                        child: _SearchResults(
                          key: ValueKey('$_query-$_filter'),
                          query: _query,
                          filter: _filter,
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BrowseContent extends StatelessWidget {
  const _BrowseContent();

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Trending Now',
          onSeeAll: () => context.openMix(Catalog.trending),
        ),
        AsyncView<List<Track>>(
          load: () => repo.mixTracks(Catalog.trending),
          builder: (context, tracks) {
            final top = tracks.take(5).toList();
            return Column(
              children: [
                for (var i = 0; i < top.length; i++)
                  Entrance(
                    index: i,
                    child: TrackTile(
                      track: top[i],
                      number: (i + 1).toString().padLeft(2, '0'),
                      onTap: () => context.read<PlayerController>().playTracks(
                        tracks,
                        index: i,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SectionHeader('Browse by Genre'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.0,
            children: [
              for (final (i, genre) in Catalog.genres.indexed)
                Entrance(
                  index: i,
                  child: _GenreTile(mix: genre),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GenreTile extends StatelessWidget {
  const _GenreTile({required this.mix});

  final Mix mix;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => context.openMix(mix),
      scale: 0.94,
      tilt: 0.2,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(
              colorFilter: const ColorFilter.matrix(_desaturate),
              child: MixCover(mix: mix),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0xCC000000), Color(0x55000000)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  mix.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(
                    16,
                    weight: FontWeight.w700,
                    color: AppColors.paper,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _desaturate = <double>[
    0.40, 0.45, 0.10, 0, 0, //
    0.30, 0.55, 0.10, 0, 0, //
    0.30, 0.45, 0.20, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({super.key, required this.query, required this.filter});

  final String query;

  /// 0 All, 1 Songs, 2 Artists, 3 Albums
  final int filter;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final p = context.palette;
    final wantSongs = filter == 0 || filter == 1;
    final wantArtists = filter == 0 || filter == 2;
    final wantAlbums = filter == 0 || filter == 3;

    return AsyncView<(List<Track>, List<ArtistSummary>, List<AlbumSummary>)>(
      load: () => (
        wantSongs
            ? repo.searchTracks(query, limit: 20)
            : Future.value(const <Track>[]),
        wantArtists
            ? repo.searchArtists(query, limit: 8)
            : Future.value(const <ArtistSummary>[]),
        wantAlbums
            ? repo.searchAlbums(query, limit: 8)
            : Future.value(const <AlbumSummary>[]),
      ).wait,
      builder: (context, results) {
        final (tracks, artists, albums) = results;
        context.read<RecommendationController>().recordSearch(query);
        if (tracks.isEmpty && artists.isEmpty && albums.isEmpty) {
          return MessageView(
            icon: Icons.search_off_rounded,
            title: 'No results for "$query"',
            subtitle: 'Try a different spelling or search by lyrics.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (artists.isNotEmpty) ...[
              const SectionHeader('Artists'),
              SizedBox(
                height: ArtistCircle.rowHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: artists.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, i) => Entrance(
                    index: i,
                    child: ArtistCircle(artist: artists[i]),
                  ),
                ),
              ),
            ],
            if (albums.isNotEmpty) ...[
              const SectionHeader('Albums'),
              SizedBox(
                height: 168,
                child: ListView.separated(
                  clipBehavior: Clip.none,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: albums.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final album = albums[i];
                    return Entrance(
                      index: i,
                      child: Pressable(
                        onTap: () => context.openAlbum(album.id),
                        child: SizedBox(
                          width: 112,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Artwork(
                                url: album.imageUrl,
                                size: 112,
                                radius: 10,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                album.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.ui(
                                  12,
                                  weight: FontWeight.w500,
                                  color: p.fg,
                                ),
                              ),
                              Text(
                                '${album.artist} · ${album.year}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.ui(10.5, color: p.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            if (tracks.isNotEmpty) ...[
              const SectionHeader('Songs'),
              for (var i = 0; i < tracks.length; i++)
                Entrance(
                  index: i,
                  child: TrackTile(
                    track: tracks[i],
                    onTap: () {
                      final rec = context.read<RecommendationController>();
                      rec.recordSearchPlay(tracks[i], query);
                      // Play the pick; Up Next is radio, not the search list.
                      unawaited(rec.playFromSearch(tracks[i]));
                    },
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _LyricsSearchResults extends StatelessWidget {
  const _LyricsSearchResults({super.key, required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final lyricsRepo = context.read<LyricsRepository>();
    return AsyncView<List<LyricSearchHit>>(
      load: () => lyricsRepo.search(query),
      builder: (context, hits) {
        if (hits.isEmpty) {
          return MessageView(
            icon: Icons.lyrics_outlined,
            title: 'No lyric matches for "$query"',
            subtitle: 'Try a longer phrase from the chorus or verse.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('Lyrics'),
            for (var i = 0; i < hits.length; i++)
              Entrance(
                index: i,
                child: _LyricHitTile(hit: hits[i], query: query),
              ),
          ],
        );
      },
    );
  }
}

class _LyricHitTile extends StatelessWidget {
  const _LyricHitTile({required this.hit, required this.query});

  final LyricSearchHit hit;
  final String query;

  Future<void> _play(BuildContext context) async {
    final music = context.read<MusicRepository>();
    final q = '${hit.title} ${hit.artist}'.trim();
    final tracks = await music.searchTracks(q, limit: 8);
    Track? match;
    for (final t in tracks) {
      final titleOk =
          t.title.toLowerCase().contains(hit.title.toLowerCase()) ||
          hit.title.toLowerCase().contains(t.title.toLowerCase());
      final artistOk = t.artist.toLowerCase().contains(
        hit.artist.split(',').first.trim().toLowerCase(),
      );
      if (titleOk && artistOk) {
        match = t;
        break;
      }
    }
    match ??= tracks.isNotEmpty ? tracks.first : null;
    if (!context.mounted) return;
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't find a playable stream")),
      );
      return;
    }
    final rec = context.read<RecommendationController>();
    rec.recordSearchPlay(match, query);
    // Same as song search: seed + recommended Up Next, not lyric hits.
    await rec.playFromSearch(match);
    if (context.mounted) context.openLyrics();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = query.trim().toLowerCase();

    return Pressable(
      onTap: () => _play(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.border),
              ),
              child: Icon(
                hit.hasSynced ? Icons.lyrics_rounded : Icons.notes_rounded,
                color: p.accentText,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(14, weight: FontWeight.w600, color: p.fg),
                  ),
                  Text(
                    [
                      hit.artist,
                      if (hit.album.isNotEmpty) hit.album,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(11.5, color: p.muted),
                  ),
                  const SizedBox(height: 6),
                  ...hit.snippet.split('\n').take(2).map((line) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: _HighlightedSnippet(
                        text: line,
                        query: q,
                        baseStyle: AppText.mono(12, color: p.fg),
                        highlightColor: p.accent,
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlightedSnippet extends StatelessWidget {
  const _HighlightedSnippet({
    required this.text,
    required this.query,
    required this.baseStyle,
    required this.highlightColor,
  });

  final String text;
  final String query;
  final TextStyle baseStyle;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    if (query.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final lower = text.toLowerCase();
    final idx = lower.indexOf(query);
    if (idx < 0) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final before = text.substring(0, idx);
    final match = text.substring(idx, idx + query.length);
    final after = text.substring(idx + query.length);
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: before),
          TextSpan(
            text: match,
            style: baseStyle.copyWith(
              color: AppColors.ink,
              backgroundColor: highlightColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: after),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
