import 'dart:async';

import 'package:dio/dio.dart';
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
import '../../search/canonical_ranker.dart';
import '../../search/lyric_resolver.dart';
import '../../search/search_assembler.dart';
import '../../search/text_match.dart';
import '../../state/local_audio_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../voice/voice_button.dart';
import '../voice/voice_sheet.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';

/// Search tab: history, trending and genres when idle, suggestions and live
/// results when typing.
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

  /// A spoken search that is still unedited. It is shown but never saved.
  String _spoken = '';
  int _filter = 0; // 0 All, 1 Songs, 2 Artists, 3 Albums, 4 Lyrics

  /// Suggestions show from the first key until a search is submitted.
  bool _typing = false;

  /// Bumped by "Try again", so the results load afresh.
  int _attempt = 0;

  static const _filters = ['All', 'Songs', 'Artists', 'Albums', 'Lyrics'];

  @override
  void initState() {
    super.initState();
    searchQueryRequest.addListener(_onQueryRequest);
  }

  void _onQueryRequest() {
    final query = searchQueryRequest.value;
    if (query == null || !mounted) return;
    // The shell reads the request too, so clear it after it had its turn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      searchQueryRequest.value = null;
    });
    _filter = 0;
    _spoken = query;
    _controller.text = query;
    _show(query);
  }

  void _onChanged(String text) {
    _spoken = '';
    _debounce?.cancel();
    _typing = true;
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
    setState(() {
      _typing = false;
      _query = text.trim();
    });
  }

  /// The listener meant this search: they submitted it or opened a result.
  /// Half-typed text on the way there never counts.
  void _remember(String query) {
    if (query.isEmpty || query == _remembered || query == _spoken) return;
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
    searchQueryRequest.removeListener(_onQueryRequest);
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _playSong(Track track) {
    _remember(_query);
    final rec = context.read<RecommendationController>();
    rec.recordSearchPlay(track, _query == _spoken ? '' : _query);
    unawaited(rec.playFromSearch(track));
  }

  void _select(String query) {
    _spoken = '';
    _controller.text = query;
    _submit(query);
  }

  void _setFilter(int i) => setState(() => _filter = i);

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      child: Builder(
        builder: (context) {
          final bottom = MediaQuery.paddingOf(context).bottom;
          return Scaffold(
            extendBody: true,
            body: AppBackdrop(
              child: SafeArea(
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
                          title: 'Search',
                          actions: [
                            GlassIconButton(
                              Icons.tune_rounded,
                              tooltip: 'Settings',
                              onTap: context.openSettings,
                            ),
                          ],
                        ),
                      ),
                      SliverToBoxAdapter(child: _field(context)),
                      if (_query.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: PillTabs(
                              tabs: _filters,
                              selected: _filter,
                              onChanged: _setFilter,
                            ),
                          ),
                        ),
                        if (_typing && _filter == 0)
                          SliverToBoxAdapter(
                            child: _Suggestions(
                              key: ValueKey('suggest-$_query'),
                              query: _query,
                              onSelect: _select,
                            ),
                          ),
                      ],
                      SliverToBoxAdapter(child: _content()),
                      SliverToBoxAdapter(child: SizedBox(height: 24 + bottom)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content() {
    if (_query.isEmpty) return _BrowseContent(onSelectQuery: _select);
    if (_filter == 4) {
      return _LyricsSearchResults(
        key: ValueKey('lyrics-$_query'),
        query: _query,
        // A spoken search is never saved.
        saved: _query == _spoken ? '' : _query,
        onOpen: () => _remember(_query),
      );
    }
    return _SearchResults(
      key: ValueKey('$_query-$_filter-$_attempt'),
      query: _query,
      filter: _filter,
      onOpen: () => _remember(_query),
      onPlay: _playSong,
      onFilter: _setFilter,
      onRetry: () => setState(() => _attempt++),
    );
  }

  Widget _field(BuildContext context) {
    final p = context.palette;
    final voice = voiceSupported(context);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: color, width: width),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: _controller,
        focusNode: widget.focusNode,
        onChanged: _onChanged,
        textInputAction: TextInputAction.search,
        onSubmitted: _submit,
        style: AppText.ui(16, color: p.fg),
        decoration: InputDecoration(
          hintText: _filter == 4 && _query.isNotEmpty
              ? 'A line from the song'
              : 'Songs, artists or lyrics',
          fillColor: p.glass,
          enabledBorder: border(p.glassBorder),
          focusedBorder: border(p.accentText, 2),
          prefixIcon: Icon(Icons.search_rounded, color: p.muted, size: 22),
          suffixIcon: ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (value.text.isNotEmpty)
                  IconBtn(
                    Icons.close_rounded,
                    tooltip: 'Clear',
                    color: p.muted,
                    onTap: () {
                      _controller.clear();
                      _show('');
                    },
                  ),
                if (voice)
                  IconBtn(
                    Icons.mic_rounded,
                    tooltip: voiceButtonLabel,
                    color: p.accentText,
                    onTap: () => openVoice(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Up to four completions of the typed text. Shows nothing when there are
/// none or they cannot be loaded.
class _Suggestions extends StatefulWidget {
  const _Suggestions({super.key, required this.query, required this.onSelect});

  final String query;
  final ValueChanged<String> onSelect;

  @override
  State<_Suggestions> createState() => _SuggestionsState();
}

class _SuggestionsState extends State<_Suggestions> {
  late final Future<List<String>> _future = _load();

  Future<List<String>> _load() async {
    try {
      final found = await context.read<MusicRepository>().searchSuggest(
        widget.query,
      );
      final typed = widget.query.toLowerCase();
      final seen = {typed};
      return [
            ...found.topQueries,
            for (final t in found.songs) t.title,
            for (final a in found.artists) a.name,
          ]
          .where((s) {
            final lower = s.toLowerCase();
            return lower.contains(typed) && seen.add(lower);
          })
          .take(4)
          .toList();
    } catch (e) {
      debugPrint('Suggestions failed: $e');
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FutureBuilder<List<String>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const [];
        if (items.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: GlassCard(
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final (i, item) in items.indexed) ...[
                    if (i > 0) Divider(color: p.glassBorder),
                    _row(p, item),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// The typed part is regular, the completed part bold.
  Widget _row(AppPalette p, String item) {
    final start = item.toLowerCase().indexOf(widget.query.toLowerCase());
    final end = start + widget.query.length;
    final bold = AppText.ui(15, weight: FontWeight.w700, color: p.fg);
    return InkWell(
      onTap: () => widget.onSelect(item),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: p.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: AppText.ui(15, color: p.fg),
                    children: [
                      TextSpan(text: item.substring(0, start), style: bold),
                      TextSpan(text: item.substring(start, end)),
                      TextSpan(text: item.substring(end), style: bold),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RecentSearches(onSelect: onSelectQuery),
        SectionHeader(
          'Trending now',
          onSeeAll: () => context.openMix(trendingMix),
        ),
        AsyncView<List<Track>>(
          // New languages mean a new mix, not the list already on screen.
          key: ValueKey(trendingMix.id),
          load: () => repo.mixTracks(trendingMix),
          loading: const _Skeleton(rows: 5),
          builder: (context, tracks) {
            if (tracks.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Nothing is trending right now.',
                  style: AppText.ui(14, color: context.palette.muted),
                ),
              );
            }
            final top = tracks.take(5).toList();
            return Column(
              children: [
                for (var i = 0; i < top.length; i++)
                  Entrance(
                    index: i,
                    child: TrackTile(
                      track: top[i],
                      number: '${i + 1}',
                      onTap: () => context
                          .read<RecommendationController>()
                          .playFromSearch(top[i]),
                    ),
                  ),
              ],
            );
          },
        ),
        const SectionHeader('Browse by genre'),
        _GenreGrid(mixes: LocalCatalog.genres(langs)),
      ],
    );
  }
}

class _RecentSearches extends StatelessWidget {
  const _RecentSearches({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final store = context.watch<SearchHistoryStore?>();
    final history = store?.history ?? const [];
    if (history.isEmpty) return const SizedBox.shrink();
    final maxText = MediaQuery.sizeOf(context).width * 0.6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              const Expanded(child: DisplayTitle('Recent searches', size: 18)),
              TextButton(
                onPressed: () => store?.clearAll(),
                child: const Text('Clear all'),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            spacing: 8,
            children: [
              for (final query in history)
                GlassCard(
                  radius: 24,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => onSelect(query),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: 48,
                              maxWidth: maxText,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.history_rounded,
                                    size: 18,
                                    color: p.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      query,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.ui(14, color: p.fg),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconBtn(
                          Icons.close_rounded,
                          size: 18,
                          color: p.muted,
                          tooltip: 'Remove $query',
                          onTap: () => store?.removeSearch(query),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GenreGrid extends StatelessWidget {
  const _GenreGrid({required this.mixes});

  final List<Mix> mixes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final columns = large && box.maxWidth < 500
              ? 1
              : (box.maxWidth > 600 ? 4 : 2);
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, mix) in mixes.indexed)
                SizedBox(
                  width: width,
                  child: _tile(
                    context,
                    p,
                    mix,
                    AppColors.ribbon[i % AppColors.ribbon.length],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// A flat tint with a plain circle, so the title is always readable.
  Widget _tile(BuildContext context, AppPalette p, Mix mix, Color color) {
    return Pressable(
      onTap: () => context.openMix(mix),
      scale: 0.96,
      tilt: 0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: Color.alphaBlend(
            color.withValues(alpha: p.isDark ? 0.26 : 0.2),
            p.surface,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -16,
                bottom: -20,
                child: ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 32,
                    backgroundColor: color.withValues(alpha: 0.35),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: 80,
                  minWidth: double.infinity,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 28, 12),
                  child: Text(
                    mix.title,
                    style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grey shapes in the layout of the results, while they load.
class _Skeleton extends StatelessWidget {
  const _Skeleton({this.topResult = false, this.rows = 4});

  final bool topResult;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.fg.withValues(alpha: 0.1);

    Widget box(double width, double height, [double radius = 8]) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    Widget line(double share, double height) => FractionallySizedBox(
      widthFactor: share,
      child: box(double.infinity, height),
    );

    Widget row(double cover) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: GlassCard(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            box(cover, cover, 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(0.8, 16),
                  const SizedBox(height: 8),
                  line(0.5, 14),
                ],
              ),
            ),
            const SizedBox(width: 12),
            box(48, 48, 24),
          ],
        ),
      ),
    );

    Widget heading() => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: box(96, 16),
    );

    return Semantics(
      label: 'Loading',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (topResult) ...[heading(), row(64), heading()],
          for (var i = 0; i < rows; i++) row(48),
        ],
      ),
    );
  }
}

/// No answer from the server at all, as opposed to a bad one.
bool _isOffline(Object error) =>
    (error is DioException && error.response == null) ||
    '$error'.contains('SocketException');

typedef _Found = (List<Track>, List<ArtistSummary>, List<AlbumSummary>);

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    super.key,
    required this.query,
    required this.filter,
    required this.onOpen,
    required this.onPlay,
    required this.onFilter,
    required this.onRetry,
  });

  final String query;

  /// 0 All, 1 Songs, 2 Artists, 3 Albums
  final int filter;

  /// Called when the listener opens any result.
  final VoidCallback onOpen;
  final ValueChanged<Track> onPlay;
  final ValueChanged<int> onFilter;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final wantSongs = filter == 0 || filter == 1;
    final wantArtists = filter == 0 || filter == 2;
    final wantAlbums = filter == 0 || filter == 3;

    // The record holds null when the phone is offline. (AsyncView reads a plain
    // null as "still loading".)
    return AsyncView<(_Found?,)>(
      loading: _Skeleton(topResult: filter == 0),
      load: () async {
        Object? failure;
        // One slow or broken endpoint must not hide what the others found.
        Future<List<T>> part<T>(
          bool wanted,
          Future<List<T>> Function() load,
        ) async {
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
          if (_isOffline(failure!)) return (null,);
          throw failure!;
        }
        return (found,);
      },
      builder: (context, answer) {
        final results = answer.$1;
        if (results == null) {
          return _OfflineResults(query: query, onRetry: onRetry);
        }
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
        final top = assembled.topResult;
        if (top == null) {
          return MessageView(
            icon: Icons.search_off_rounded,
            title: 'Nothing found for "$query"',
            subtitle: 'Check the spelling, or search by a line of the song.',
            actionLabel: 'Search lyrics instead',
            onAction: () => onFilter(4),
          );
        }

        // Versions of one recording are already folded into one track, so a
        // second track with the top song's title is a different song.
        String titleOf(Track t) =>
            foldText(CanonicalRanker.cleanTrackTitle(t.title));
        final topTrack = top.track;
        final namesakes = [
          if (topTrack != null)
            for (final t in assembled.tracks)
              if (titleOf(t) == titleOf(topTrack)) t,
        ]..sort((a, b) => (b.playCount ?? 0).compareTo(a.playCount ?? 0));
        final sameName = namesakes.take(3).toList();
        final rest = [
          for (final t in assembled.tracks)
            if (!sameName.contains(t)) t,
        ];

        final all = filter == 0;
        final songs = all ? rest.take(4).toList() : rest;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('Top result'),
            _TopResultCard(result: top, onOpen: onOpen, onPlay: onPlay),
            if (topTrack != null)
              _OtherVersions(track: topTrack, onPlay: onPlay),
            if (sameName.isNotEmpty) ...[
              SectionHeader(
                'Also called ${CanonicalRanker.cleanTrackTitle(topTrack!.title)}',
              ),
              for (final t in sameName)
                _song(
                  t,
                  subtitle: [
                    t.artist,
                    t.year ?? '',
                  ].where((part) => part.isNotEmpty).join(' · '),
                ),
            ],
            if (songs.isNotEmpty) ...[
              SectionHeader(
                'Songs',
                onSeeAll: rest.length > songs.length ? () => onFilter(1) : null,
              ),
              for (var i = 0; i < songs.length; i++)
                Entrance(index: i, child: _song(songs[i])),
            ],
            if (assembled.artists.isNotEmpty) ...[
              const SectionHeader('Artists'),
              _cards(
                sideways: all,
                children: [
                  for (final artist in assembled.artists)
                    _ResultCard(
                      wide: !all,
                      imageUrl: artist.imageUrl,
                      title: artist.name,
                      circle: true,
                      onTap: () {
                        onOpen();
                        context.openArtist(artist.id);
                      },
                    ),
                ],
              ),
            ],
            if (assembled.albums.isNotEmpty) ...[
              const SectionHeader('Albums'),
              _cards(
                sideways: all,
                children: [
                  for (final album in assembled.albums)
                    _ResultCard(
                      wide: !all,
                      imageUrl: album.imageUrl,
                      title: album.title,
                      subtitle: [
                        album.artist,
                        album.year,
                      ].where((part) => part.isNotEmpty).join(' · '),
                      onTap: () {
                        onOpen();
                        context.openAlbum(album.id);
                      },
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _song(Track track, {String? subtitle}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TrackTile(track: track, subtitle: subtitle, onTap: () => onPlay(track)),
      _OtherVersions(track: track, onPlay: onPlay),
    ],
  );

  /// A sideways strip in the All tab, a plain list in the tab of that kind.
  Widget _cards({required bool sideways, required List<Widget> children}) =>
      sideways
      ? SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: children,
          ),
        )
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(spacing: 8, children: children),
        );
}

/// Shown when the search cannot reach the server: the matching audio files on
/// this phone, and "Try again".
class _OfflineResults extends StatelessWidget {
  const _OfflineResults({required this.query, required this.onRetry});

  final String query;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final words = query.toLowerCase();
    final audio = context.watch<LocalAudioController?>();
    final local = audio?.rawTracks ?? const <Track>[];
    final allowed = audio?.hasPermission ?? false;
    final songs = [
      for (final t in local)
        if ('${t.title} ${t.artist} ${t.album}'.toLowerCase().contains(words))
          t,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: MessageView(
            icon: Icons.wifi_off_rounded,
            title: 'No internet',
            subtitle: !allowed
                ? 'Connect to the internet and try again.'
                : songs.isEmpty
                ? 'Search looks only at songs on this phone. None match.'
                : 'Search looks only at songs on this phone.',
            actionLabel: 'Try again',
            onAction: onRetry,
          ),
        ),
        if (songs.isNotEmpty) ...[
          const SectionHeader('On this phone'),
          for (var i = 0; i < songs.length; i++)
            TrackTile(
              track: songs[i],
              onTap: () =>
                  context.read<PlayerController>().playTracks(songs, index: i),
            ),
        ],
      ],
    );
  }
}

/// One artist or album: a small card in a strip, or a row when [wide].
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.wide,
    required this.imageUrl,
    required this.title,
    required this.onTap,
    this.subtitle = '',
    this.circle = false,
  });

  final bool wide;
  final String imageUrl;
  final String title;
  final String subtitle;
  final bool circle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final art = Artwork(
      url: imageUrl,
      size: wide ? 48 : 88,
      radius: 12,
      circle: circle,
      icon: circle ? Icons.person_rounded : Icons.album_rounded,
    );
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: AppText.ui(14, weight: FontWeight.w600, color: p.fg),
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.ui(13, color: p.muted),
          ),
      ],
    );

    return Semantics(
      button: true,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(8),
        child: wide
            ? Row(
                children: [
                  art,
                  const SizedBox(width: 12),
                  Expanded(child: text),
                ],
              )
            : SizedBox(
                width: large ? 140 : 96,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [art, const SizedBox(height: 8), text],
                ),
              ),
      ),
    );
  }
}

class _TopResultCard extends StatelessWidget {
  const _TopResultCard({
    required this.result,
    required this.onOpen,
    required this.onPlay,
  });

  final TopResult result;
  final VoidCallback onOpen;
  final ValueChanged<Track> onPlay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final large =
        MediaQuery.textScalerOf(context).scale(10) > 13 &&
        MediaQuery.sizeOf(context).width < 500;

    void open() {
      if (result.track != null) {
        onPlay(result.track!);
        return;
      }
      onOpen();
      if (result.artist != null) {
        context.openArtist(result.artist!.id);
      } else if (result.album != null) {
        context.openAlbum(result.album!.id);
      }
    }

    final art = Artwork(
      url: result.imageUrl,
      size: 64,
      radius: 12,
      circle: result.type == TopResultType.artist,
    );
    final action = result.type == TopResultType.track
        ? RoundPlayButton(onTap: open)
        : Icon(Icons.chevron_right_rounded, color: p.muted);
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Top result', style: AppText.ui(13, color: p.accentText)),
        Text(
          result.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.ui(17, weight: FontWeight.w700, color: p.fg),
        ),
        const SizedBox(height: 2),
        Text(
          result.subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.ui(14, color: p.muted),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: GlassCard(
        onTap: open,
        padding: const EdgeInsets.all(16),
        // At large text sizes the words get the full width of the card.
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [art, const Spacer(), action]),
                  const SizedBox(height: 12),
                  text,
                ],
              )
            : Row(
                children: [
                  art,
                  const SizedBox(width: 12),
                  Expanded(child: text),
                  const SizedBox(width: 8),
                  action,
                ],
              ),
      ),
    );
  }
}

/// Folded list of other versions of one song.
class _OtherVersions extends StatefulWidget {
  const _OtherVersions({required this.track, required this.onPlay});

  final Track track;
  final ValueChanged<Track> onPlay;

  @override
  State<_OtherVersions> createState() => _OtherVersionsState();
}

class _OtherVersionsState extends State<_OtherVersions> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final versions = widget.track.otherVersions;
    if (versions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton.icon(
            onPressed: () => setState(() => _expanded = !_expanded),
            iconAlignment: IconAlignment.end,
            icon: Icon(
              _expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 20,
            ),
            label: Text(
              _expanded
                  ? 'Hide other versions'
                  : 'Other versions (${versions.length})',
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: Column(
              children: [
                for (final v in versions)
                  TrackTile(track: v, onTap: () => widget.onPlay(v)),
              ],
            ),
          ),
      ],
    );
  }
}

class _LyricsSearchResults extends StatelessWidget {
  const _LyricsSearchResults({
    super.key,
    required this.query,
    required this.saved,
    required this.onOpen,
  });

  final String query;
  final String saved;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lyricsRepo = context.read<LyricsRepository>();
    return AsyncView<List<LyricSearchHit>>(
      loading: const _Skeleton(),
      // A network failure throws, which shows the error with "Try again".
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
                  saved: saved,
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
    required this.saved,
    required this.onOpen,
  });

  final VoidCallback onOpen;
  final LyricSearchHit hit;
  final String query;

  /// The words recorded with a play.
  final String saved;

  Future<void> _play(BuildContext context) async {
    onOpen();
    final music = context.read<MusicRepository>();
    final lyrics = context.read<LyricsRepository>();

    Track? match;
    var failed = false;
    try {
      final result = await LyricResolver.resolve(
        query: query,
        musicRepo: music,
        lyricsRepo: lyrics,
        initialHit: hit,
      );
      match = result.track;
    } catch (e) {
      failed = true;
      debugPrint('Lyric match failed: $e');
    }

    if (!context.mounted) return;
    if (match == null) {
      showSnack(
        context,
        failed
            ? "Couldn't play this. Check your connection."
            : "Couldn't find this song to play",
      );
      return;
    }

    final rec = context.read<RecommendationController>();
    rec.recordSearchPlay(match, saved);
    // Same as song search: seed + recommended Up Next, not lyric hits.
    await rec.playFromSearch(match);
    if (context.mounted) context.openLyrics();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: GlassCard(
        onTap: () => _play(context),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in hit.snippet.split('\n').take(2))
                    _MatchedLine(text: line, query: query),
                  const SizedBox(height: 6),
                  Text(
                    '${hit.title} · ${hit.artist}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(14, color: p.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GlassIconButton(
              Icons.play_arrow_rounded,
              tooltip: 'Play ${hit.title}',
              onTap: () => _play(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// A lyric line with the searched words in the accent color and bold.
class _MatchedLine extends StatelessWidget {
  const _MatchedLine({required this.text, required this.query});

  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final words = [
      for (final w in query.trim().split(RegExp(r'\s+')))
        if (w.length > 1) RegExp.escape(w),
    ];
    final hit = AppText.ui(17, weight: FontWeight.w700, color: p.accentText);
    final spans = <TextSpan>[];
    if (words.isEmpty) {
      spans.add(TextSpan(text: text));
    } else {
      text.splitMapJoin(
        RegExp(words.join('|'), caseSensitive: false),
        onMatch: (m) {
          spans.add(TextSpan(text: m[0], style: hit));
          return '';
        },
        onNonMatch: (rest) {
          spans.add(TextSpan(text: rest));
          return '';
        },
      );
    }
    return Text.rich(
      TextSpan(
        style: AppText.ui(17, color: p.fg),
        children: spans,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
