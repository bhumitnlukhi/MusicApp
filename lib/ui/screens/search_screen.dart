import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/catalog.dart';
import '../../data/lyrics_repository.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../data/search_history_store.dart';
import '../../personalization/personalization_controller.dart';
import '../../recommendation/controller.dart';
import '../../search/lyric_resolver.dart';
import '../../search/search_assembler.dart';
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
  String _remembered = '';
  int _filter = 0; // 0 All, 1 Songs, 2 Artists, 3 Albums, 4 Lyrics

  static const _filters = ['All', 'Songs', 'Artists', 'Albums', 'Lyrics'];

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  /// Shows [text] now. A search still waiting in the debounce is dropped, or
  /// it would replace this one a moment later.
  void _show(String text) {
    _debounce?.cancel();
    setState(() => _query = text.trim());
  }

  /// The listener meant this search: they submitted it or opened a result.
  /// Half-typed text on the way there never counts.
  void _remember(String query) {
    if (query.isEmpty || query == _remembered) return;
    _remembered = query;
    context.read<RecommendationController>().recordSearch(query);
    context.read<SearchHistoryStore?>()?.addSearch(query);
  }

  void _submit(String text) {
    _show(text);
    _remember(_query);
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
                          onSubmitted: _submit,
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
                            suffixIcon: ValueListenableBuilder(
                              valueListenable: _controller,
                              builder: (context, value, _) => value.text.isEmpty
                                  ? const SizedBox.shrink()
                                  : IconBtn(
                                      Icons.close_rounded,
                                      size: 18,
                                      tooltip: 'Clear',
                                      onTap: () {
                                        _controller.clear();
                                        _show('');
                                      },
                                    ),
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
                      SliverToBoxAdapter(
                        child: _BrowseContent(
                          onSelectQuery: (q) {
                            _controller.text = q;
                            _submit(q);
                          },
                        ),
                      )
                    else if (_filter == 4)
                      SliverToBoxAdapter(
                        child: _LyricsSearchResults(
                          key: ValueKey('lyrics-$_query'),
                          query: _query,
                          onOpen: () => _remember(_query),
                        ),
                      )
                    else
                      SliverToBoxAdapter(
                        child: _SearchResults(
                          key: ValueKey('$_query-$_filter'),
                          query: _query,
                          filter: _filter,
                          onOpen: () => _remember(_query),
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
  const _BrowseContent({required this.onSelectQuery});

  final ValueChanged<String> onSelectQuery;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final pers = context.watch<PersonalizationController?>();
    final langs = pers?.languages ?? const [];
    final trendingMix = LocalCatalog.trending(langs);
    final genresList = LocalCatalog.genres(langs);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RecentSearchChips(onSelect: onSelectQuery),
        SectionHeader(
          'Trending Now',
          onSeeAll: () => context.openMix(trendingMix),
        ),
        AsyncView<List<Track>>(
          // New languages mean a new mix, not the list already on screen.
          key: ValueKey(trendingMix.id),
          load: () => repo.mixTracks(trendingMix),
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
                      onTap: () => context
                          .read<RecommendationController>()
                          .playFromSearch(top[i]),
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
              for (final (i, genre) in genresList.indexed)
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
  const _SearchResults({
    super.key,
    required this.query,
    required this.filter,
    required this.onOpen,
  });

  final String query;

  /// Called when the listener opens any result.
  final VoidCallback onOpen;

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
      load: () async {
        Object? failure;
        // One slow or broken endpoint must not hide what the others found.
        Future<List<T>> part<T>(bool wanted, Future<List<T>> Function() load) async {
          if (!wanted) return const [];
          try {
            return await load();
          } catch (e) {
            failure = e;
            return const [];
          }
        }

        final found = await (
          part(wantSongs, () => repo.searchTracks(query, limit: 20)),
          part(wantArtists, () => repo.searchArtists(query, limit: 8)),
          part(wantAlbums, () => repo.searchAlbums(query, limit: 8)),
        ).wait;
        final (tracks, artists, albums) = found;
        if (failure != null &&
            tracks.isEmpty &&
            artists.isEmpty &&
            albums.isEmpty) {
          throw failure!;
        }
        return found;
      },
      builder: (context, results) {
        final (tracks, artists, albums) = results;
        final assembled = SearchAssembler.assemble(
          query: query,
          tracks: tracks,
          artists: artists,
          albums: albums,
          listenerLanguages: context
              .read<PersonalizationController?>()
              ?.languages,
        );
        if (assembled.topResult == null) {
          return _LyricsSearchResults(
            key: ValueKey('lyrics-auto-$query'),
            query: query,
            onOpen: onOpen,
          );
        }

        final topRes = assembled.topResult;
        final remainingTracks = assembled.tracks;
        final remainingArtists = assembled.artists;
        final remainingAlbums = assembled.albums;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (topRes != null)
              _TopResultCard(result: topRes, query: query, onOpen: onOpen),
            if (remainingArtists.isNotEmpty) ...[
              const SectionHeader('Artists'),
              SizedBox(
                height: ArtistCircle.rowHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: remainingArtists.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, i) => Entrance(
                    index: i,
                    child: ArtistCircle(
                      artist: remainingArtists[i],
                      onOpen: onOpen,
                    ),
                  ),
                ),
              ),
            ],
            if (remainingAlbums.isNotEmpty) ...[
              const SectionHeader('Albums'),
              SizedBox(
                height: 168,
                child: ListView.separated(
                  clipBehavior: Clip.none,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: remainingAlbums.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final album = remainingAlbums[i];
                    return Entrance(
                      index: i,
                      child: Pressable(
                        onTap: () {
                          onOpen();
                          context.openAlbum(album.id);
                        },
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
                                [
                                  album.artist,
                                  album.year,
                                ].where((part) => part.isNotEmpty).join(' · '),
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
            if (remainingTracks.isNotEmpty) ...[
              const SectionHeader('Songs'),
              for (var i = 0; i < remainingTracks.length; i++)
                _TrackWithVersionsTile(
                  track: remainingTracks[i],
                  query: query,
                  index: i,
                  onOpen: onOpen,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _TopResultCard extends StatelessWidget {
  const _TopResultCard({
    required this.result,
    required this.query,
    required this.onOpen,
  });

  final VoidCallback onOpen;
  final TopResult result;
  final String query;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Pressable(
        onTap: () {
          onOpen();
          if (result.type == TopResultType.track && result.track != null) {
            final rec = context.read<RecommendationController>();
            rec.recordSearchPlay(result.track!, query);
            unawaited(rec.playFromSearch(result.track!));
          } else if (result.type == TopResultType.artist && result.artist != null) {
            context.openArtist(result.artist!.id);
          } else if (result.type == TopResultType.album && result.album != null) {
            context.openAlbum(result.album!.id);
          }
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Artwork(
                url: result.imageUrl,
                size: 64,
                radius: result.type == TopResultType.artist ? 32 : 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'TOP RESULT',
                        style: AppText.ui(
                          9.5,
                          weight: FontWeight.w700,
                          color: p.accent,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      result.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.ui(
                        16,
                        weight: FontWeight.w700,
                        color: p.fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      result.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.ui(12, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (result.type == TopResultType.track)
                Icon(
                  Icons.play_circle_fill_rounded,
                  size: 40,
                  color: p.accent,
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: p.muted,
                  size: 24,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackWithVersionsTile extends StatefulWidget {
  const _TrackWithVersionsTile({
    required this.track,
    required this.query,
    required this.index,
    required this.onOpen,
  });

  final VoidCallback onOpen;

  final Track track;
  final String query;
  final int index;

  @override
  State<_TrackWithVersionsTile> createState() => _TrackWithVersionsTileState();
}

class _TrackWithVersionsTileState extends State<_TrackWithVersionsTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final track = widget.track;
    final otherVersions = track.otherVersions;

    return Entrance(
      index: widget.index,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TrackTile(
            track: track,
            onTap: () {
              widget.onOpen();
              final rec = context.read<RecommendationController>();
              rec.recordSearchPlay(track, widget.query);
              unawaited(rec.playFromSearch(track));
            },
          ),
          if (otherVersions.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 68, bottom: 4),
              child: Pressable(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _expanded
                          ? 'Hide other versions'
                          : 'Other versions (${otherVersions.length})',
                      style: AppText.ui(11, weight: FontWeight.w600, color: p.accent),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 14,
                      color: p.accent,
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded)
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: Column(
                  children: [
                    for (final v in otherVersions)
                      TrackTile(
                        track: v,
                        onTap: () {
                          widget.onOpen();
                          final rec = context.read<RecommendationController>();
                          rec.recordSearchPlay(v, widget.query);
                          unawaited(rec.playFromSearch(v));
                        },
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _LyricsSearchResults extends StatelessWidget {
  const _LyricsSearchResults({
    super.key,
    required this.query,
    required this.onOpen,
  });

  final String query;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lyricsRepo = context.read<LyricsRepository>();
    return AsyncView<List<LyricSearchHit>>(
      load: () async {
        final rawHits = await lyricsRepo.search(query);
        return LyricResolver.rankLyricHits(rawHits, query);
      },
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
                child: _LyricHitTile(
                  hit: hits[i],
                  query: query,
                  onOpen: onOpen,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LyricHitTile extends StatelessWidget {
  const _LyricHitTile({
    required this.hit,
    required this.query,
    required this.onOpen,
  });

  final VoidCallback onOpen;
  final LyricSearchHit hit;
  final String query;

  Future<void> _play(BuildContext context) async {
    onOpen();
    final music = context.read<MusicRepository>();
    final lyrics = context.read<LyricsRepository>();

    Track? match;
    try {
      final result = await LyricResolver.resolve(
        query: query,
        musicRepo: music,
        lyricsRepo: lyrics,
        initialHit: hit,
      );
      match = result.track;
    } catch (e) {
      debugPrint('Lyric match failed: $e');
    }

    if (!context.mounted) return;
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't find a playable canonical track")),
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

class _RecentSearchChips extends StatelessWidget {
  const _RecentSearchChips({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final store = context.watch<SearchHistoryStore?>();
    final history = store?.history ?? const [];
    if (history.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'RECENT SEARCHES',
                style: AppText.ui(
                  11,
                  weight: FontWeight.w700,
                  color: p.accentText,
                  letterSpacing: 1.2,
                ),
              ),
              TextButton(
                onPressed: () => store?.clearAll(),
                child: Text(
                  'CLEAR ALL',
                  style: AppText.ui(11, weight: FontWeight.w700, color: p.accentText),
                ),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (final query in history)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: p.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onSelect(query),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_rounded, size: 14, color: p.muted),
                            const SizedBox(width: 6),
                            Text(
                              query,
                              style: AppText.ui(12.5, color: p.fg, weight: FontWeight.w500),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () => store?.removeSearch(query),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(Icons.close_rounded, size: 14, color: p.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
