import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../personalization/languages.dart';
import '../../personalization/location_source.dart';
import '../../personalization/personalization_controller.dart';
import '../../recommendation/controller.dart';
import '../../state/home_controller.dart';
import '../../state/in_app_review_controller.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/mood_picker_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/ribbon.dart';
import '../widgets/track_tile.dart';

/// Home tab: greeting, filters, then music in rows of different shapes.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, required this.onOpenDeviceSongs});

  /// Shows the songs stored on this phone. Offered when the feed fails.
  final VoidCallback onOpenDeviceSongs;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _scrollController = ScrollController();
  String _lastSelection = 'All';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTopIfNeeded(String currentSelection) {
    if (_lastSelection != currentSelection) {
      _lastSelection = currentSelection;
      if (_scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final activeSel = home.activeSelection;
    final isOverview =
        activeSel == 'All' || activeSel == 'Overview' || activeSel.isEmpty;
    final failed = home.feedFailed;
    final greeting = home.greeting;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scrollToTopIfNeeded(activeSel);
        try {
          final reviewCtrl = context.read<InAppReviewController?>();
          if (reviewCtrl != null && reviewCtrl.shouldPrompt) {
            unawaited(reviewCtrl.triggerNativeReview());
          }
        } catch (_) {}
      }
    });

    return ThemedScreen(
      child: Scaffold(
        body: AppBackdrop(
          child: Builder(
            builder: (context) => SafeArea(
              bottom: false,
              child: RefreshIndicator(
                color: context.palette.accentText,
                backgroundColor: context.palette.raised,
                onRefresh: () =>
                    context.read<HomeController>().refresh(force: true),
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _Header(
                        // Sentence case: "Good afternoon".
                        greeting: greeting,
                      ),
                    ),
                    if (failed)
                      SliverToBoxAdapter(
                        child: _OfflineCard(
                          retrying: home.loading,
                          onOpenDeviceSongs: widget.onOpenDeviceSongs,
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: AnimatedSwitcher(
                        duration: Motion.slow,
                        switchInCurve: Motion.decelerate,
                        switchOutCurve: Curves.easeIn,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [...previous, ?current],
                        ),
                        child: isOverview
                            ? _Overview(
                                key: const ValueKey('all'),
                                failed: failed,
                              )
                            : _FilteredTracks(
                                key: ValueKey(
                                  '$activeSel|${home.activeLanguage}|'
                                  '${home.contentVersion}',
                                ),
                                selection: activeSel,
                              ),
                      ),
                    ),
                    // Clears the mini player and the navigation bar.
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Greeting, settings and the filters. Wide screens fit them on one line, so
/// the music starts higher in landscape.
class _Header extends StatelessWidget {
  const _Header({required this.greeting});

  final String greeting;

  @override
  Widget build(BuildContext context) {
    final inline =
        MediaQuery.sizeOf(context).width >= 600 &&
        MediaQuery.textScalerOf(context).scale(10) <= 13;
    // Already large: growing it further would break words apart.
    final title = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: DisplayTitle(greeting),
    );
    final settings = GlassIconButton(
      Icons.tune_rounded,
      tooltip: 'Settings',
      onTap: context.openSettings,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: inline
          ? Row(
              children: [
                const SizedBox(width: 16),
                title,
                const Expanded(child: _FilterBar()),
                settings,
                const SizedBox(width: 16),
              ],
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 8),
                      settings,
                    ],
                  ),
                ),
                const _FilterBar(),
              ],
            ),
    );
  }
}

/// Section filters on the left. Languages and Mood radio are actions, so they
/// stay fixed at the right end, behind a divider.
class _FilterBar extends StatelessWidget {
  const _FilterBar();

  /// Chip label and the tab name the controller knows.
  static const _filters = [
    ('Overview', 'All'),
    ('Trending', 'Trending'),
    ('For you', 'For You'),
    ('Charts', 'Charts'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final home = context.watch<HomeController>();
    final active = home.activeSelection;
    final language = home.selectedLanguageFilter;
    final filtered = language != 'All';
    var selected = _filters.indexWhere(
      (f) => f.$2.toLowerCase() == active.toLowerCase(),
    );
    if (selected < 0) selected = 0;

    return Row(
      children: [
        Expanded(
          child: PillTabs(
            tabs: [for (final f in _filters) f.$1],
            selected: selected,
            onChanged: (i) => home.setSelection(_filters[i].$2),
          ),
        ),
        SizedBox(height: 24, child: VerticalDivider(width: 1, color: p.border)),
        const SizedBox(width: 8),
        GlassIconButton(
          Icons.language_rounded,
          tooltip: filtered ? 'Languages, showing $language' : 'Languages',
          color: filtered ? p.accentText : null,
          onTap: () => _showLanguages(context),
        ),
        GlassIconButton(
          Icons.auto_awesome_outlined,
          tooltip: 'Mood radio',
          onTap: () => MoodPickerSheet.show(context),
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}

/// Picks the one language Home shows.
Future<void> _showLanguages(BuildContext screen) => showGlassSheet<void>(
  screen,
  title: 'Show music in',
  builder: (context) {
    final home = context.watch<HomeController>();
    final current = home.selectedLanguageFilter.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final language in ['all', ...MusicLanguages.supported])
              // Scales a long name down rather than overflowing with huge text.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: GlassChip(
                  label: MusicLanguages.label(language),
                  selected: current == language,
                  onTap: () {
                    home.selectedLanguageFilter = MusicLanguages.label(
                      language,
                    );
                    Navigator.pop(context);
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            screen.openLanguages();
          },
          child: const Text('Music language settings'),
        ),
      ],
    );
  },
);

class _OfflineCard extends StatelessWidget {
  const _OfflineCard({required this.retrying, required this.onOpenDeviceSongs});

  final bool retrying;
  final VoidCallback onOpenDeviceSongs;

  /// Reading songs from the phone works on Android only.
  static bool get _hasDeviceSongs =>
      defaultTargetPlatform == TargetPlatform.android;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: GlassCard(
          radius: 24,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.wifi_off_rounded, size: 32, color: p.muted),
              const SizedBox(height: 8),
              Text(
                "Couldn't load music",
                textAlign: TextAlign.center,
                style: AppText.display(20, color: p.fg),
              ),
              Text(
                _hasDeviceSongs
                    ? 'Check your internet. Songs on this phone still play.'
                    : 'Check your internet and try again.',
                textAlign: TextAlign.center,
                style: AppText.ui(15, color: p.muted),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: retrying
                    ? null
                    : () => context.read<HomeController>().refresh(force: true),
                child: Text(retrying ? 'Trying…' : 'Try again'),
              ),
              if (_hasDeviceSongs) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: onOpenDeviceSongs,
                  child: const Text(
                    'Open songs on this phone',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---- overview --------------------------------------------------------------

/// Shapes of a row. Two rows in a row never share one.
enum _RowStyle { wide, round, grid, small }

class _RowData {
  const _RowData(this.title, this.items, this.styles);
  final String title;
  final List<_Item> items;

  /// Shapes this content suits, the preferred one first.
  final List<_RowStyle> styles;
}

/// One card or grid entry.
class _Item {
  const _Item({
    required this.title,
    required this.subtitle,
    required this.art,
    required this.onTap,
    this.onMore,
  });

  final String title;
  final String subtitle;

  /// Cover that fills its box.
  final Widget art;
  final VoidCallback onTap;

  /// Song actions. Set for songs only, which the grid requires.
  final VoidCallback? onMore;
}

class _Overview extends StatelessWidget {
  const _Overview({super.key, required this.failed});

  final bool failed;

  List<_Item> _songs(
    BuildContext context,
    List<Track> tracks,
    String sectionId, {
    bool showTags = false,
  }) {
    final reco = context.read<RecommendationController>();
    final shown = tracks.take(sectionId == 'recent' ? 20 : 16).toList();
    return [
      for (var i = 0; i < shown.length; i++)
        _Item(
          title: shown[i].title,
          subtitle: [
            shown[i].artist,
            if (showTags) ?reco.explanationFor(shown[i].id)?.explainabilityTag,
          ].where((s) => s.isNotEmpty).join(' · '),
          art: Artwork(url: shown[i].imageUrl, radius: 12),
          onTap: () {
            reco.recordImpression(shown[i].id, sectionId, wasPlayed: true);
            context.read<PlayerController>().playTracks(shown, index: i);
          },
          onMore: () => showTrackActions(context, shown[i]),
        ),
    ];
  }

  List<_Item> _playlists(BuildContext context, List<PlaylistSummary> lists) => [
    for (final list in lists.take(12))
      _Item(
        title: list.title,
        subtitle: list.count == null ? 'Playlist' : '${list.count} songs',
        art: Artwork(url: list.imageUrl, radius: 12),
        onTap: () => context.openCatalogPlaylist(list),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final library = context.watch<LibraryController>();
    // Explanation tags and the quiz answers can arrive after the songs.
    final reco = context.watch<RecommendationController>();

    final recent = library.recent;
    // Nothing from the network to show: keep only what needs none.
    final bare = failed && home.feed == null;
    final loading = home.loading && home.feed == null;
    final becausePlayed = home.becausePlayed;
    final becauseSearched = home.becauseSearched;

    const songs = [_RowStyle.grid, _RowStyle.wide, _RowStyle.small];
    const covers = [_RowStyle.small, _RowStyle.wide];
    const reasons = [_RowStyle.wide, _RowStyle.grid, _RowStyle.small];

    final rows = <_RowData?>[
      if (becausePlayed != null)
        _RowData(
          becausePlayed.title,
          _songs(context, becausePlayed.tracks, 'because_played'),
          reasons,
        ),
      // Null marks the artists row.
      if (!bare) null,
      _RowData(
        'Picked for you',
        _songs(context, home.picked, 'picked_for_you', showTags: true),
        songs,
      ),
      _RowData('Recently played', _songs(context, recent, 'recent'), const [
        _RowStyle.small,
        _RowStyle.wide,
        _RowStyle.grid,
      ]),
      for (final mix in home.dynamicMixes)
        _RowData(
          mix.title,
          _songs(context, mix.tracks, 'mix_${mix.title}'),
          reasons,
        ),
      if (becauseSearched != null)
        _RowData(
          becauseSearched.title,
          _songs(context, becauseSearched.tracks, 'because_searched'),
          songs,
        ),
      _RowData('Top charts', _playlists(context, home.charts), const [
        _RowStyle.wide,
        _RowStyle.small,
      ]),
      _RowData('New releases', [
        for (final album in home.albums.take(12))
          _Item(
            title: album.title,
            subtitle: album.artist.isEmpty ? 'Album' : album.artist,
            art: Artwork(url: album.imageUrl, radius: 12),
            onTap: () => context.openAlbum(album.id),
          ),
      ], covers),
      if (!bare)
        _RowData(recent.isNotEmpty ? 'Your mixes' : 'Made for you', [
          for (final mix in home.mixes)
            _Item(
              title: mix.title,
              subtitle: 'Playlist',
              art: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: MixCover(mix: mix),
              ),
              onTap: () => context.openMix(mix),
            ),
        ], covers),
      _RowData("Editor's picks", _playlists(context, home.playlists), covers),
    ];

    final sections = <Widget>[];
    _RowStyle? previous;
    for (final row in rows) {
      if (row == null) {
        previous = _RowStyle.round;
        sections.add(const SectionHeader('Artists for you'));
        sections.add(const _PopularArtists());
        continue;
      }
      if (row.items.isEmpty) continue;
      final style = row.styles.firstWhere(
        (s) => s != previous,
        orElse: () => row.styles.first,
      );
      previous = style;
      sections.add(SectionHeader(row.title));
      sections.add(
        style == _RowStyle.grid
            ? _SongGrid(items: row.items)
            : _CoverRow(items: row.items, wide: style == _RowStyle.wide),
      );
    }

    final trending = home.trending;
    final language =
        home.activeLanguage ??
        (home.languages.length == 1 ? home.languages.first : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 600;
        var heading = 'Jump back in';
        var tiles = _ownTiles(context, library);
        // Right after the quiz there is no history: start from its answers.
        final picked = reco.tasteProfile.artistNames;
        if (tiles.isEmpty && picked.isNotEmpty && !bare) {
          heading = 'Based on the artists you picked';
          tiles = _starterTiles(context, home, picked);
        }
        final jump = tiles.isEmpty
            ? null
            : _JumpTiles(heading: heading, tiles: tiles);
        // Offline it could not play, and "Try again" is the one filled button.
        final card = failed
            ? null
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: _MixCard(
                  key: ValueKey('${home.hero.id}|${home.contentVersion}'),
                  mix: home.hero,
                ),
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide && jump != null && card != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: jump),
                  Expanded(flex: 3, child: card),
                ],
              )
            else ...[
              ?jump,
              ?card,
            ],
            if (trending.isNotEmpty) ...[
              SectionHeader(
                language == null
                    ? 'Trending now'
                    : 'Trending in ${MusicLanguages.label(language)}',
                onSeeAll: () => home.setSelection('Trending'),
              ),
              _RankedList(tracks: trending),
            ] else if (loading)
              const _Placeholders(),
            const _RegionPrompt(),
            const _TasteBanner(),
            ...sections,
          ],
        );
      },
    );
  }
}

/// A tile under "Jump back in".
class _Tile {
  const _Tile(this.title, this.art, this.onTap);
  final String title;
  final Widget art;
  final VoidCallback onTap;
}

Widget _iconArt(BuildContext context, IconData icon) => Container(
  width: 48,
  height: 48,
  decoration: BoxDecoration(
    color: context.palette.raised,
    borderRadius: BorderRadius.circular(10),
  ),
  child: Icon(icon, color: context.palette.accentText),
);

/// Up to four shortcuts from the listener's own playlists, recent songs and
/// likes.
List<_Tile> _ownTiles(BuildContext context, LibraryController library) {
  final player = context.read<PlayerController>();
  final recent = library.recent;
  final liked = library.liked.isNotEmpty;
  final room = liked ? 3 : 4;
  final tiles = <_Tile>[
    for (final list
        in library.playlists.where((l) => l.tracks.isNotEmpty).take(2))
      _Tile(
        list.name,
        Artwork(
          url: list.tracks.first.imageUrl,
          size: 48,
          radius: 10,
          icon: Icons.queue_music_rounded,
        ),
        () => player.playTracks(list.tracks),
      ),
  ];
  for (var i = 0; i < recent.length && tiles.length < room; i++) {
    tiles.add(
      _Tile(
        recent[i].title,
        Artwork(url: recent[i].imageUrl, size: 48, radius: 10),
        () => player.playTracks(recent, index: i),
      ),
    );
  }
  if (liked) {
    tiles.add(
      _Tile(
        'Liked songs',
        _iconArt(context, Icons.favorite_rounded),
        context.openLiked,
      ),
    );
  }
  return tiles;
}

/// For a new listener: a first mix, two artists from the quiz and trending.
List<_Tile> _starterTiles(
  BuildContext context,
  HomeController home,
  List<String> artists,
) {
  final player = context.read<PlayerController>();
  final repo = context.read<MusicRepository>();

  Future<void> play(String name, Future<List<Track>> Function() load) async {
    try {
      final tracks = await load();
      if (tracks.isNotEmpty) {
        await player.playTracks(tracks);
        return;
      }
    } catch (_) {}
    if (context.mounted) showSnack(context, "Couldn't load $name");
  }

  final trending = home.trending;
  return [
    _Tile(
      'Your first mix',
      _iconArt(context, Icons.queue_music_rounded),
      () => play('your first mix', () => repo.mixTracks(home.hero)),
    ),
    for (final name in artists.take(2))
      _Tile(
        name,
        _ArtistThumb(key: ValueKey(name), name: name),
        () => play(name, () => repo.artistStation(name)),
      ),
    if (trending.isNotEmpty)
      _Tile(
        'Trending',
        _iconArt(context, Icons.trending_up_rounded),
        () => player.playTracks(trending),
      ),
  ];
}

class _ArtistThumb extends StatefulWidget {
  const _ArtistThumb({super.key, required this.name});

  final String name;

  @override
  State<_ArtistThumb> createState() => _ArtistThumbState();
}

class _ArtistThumbState extends State<_ArtistThumb> {
  late final Future<ArtistSummary?> _artist = context
      .read<MusicRepository>()
      .findArtist(widget.name)
      .catchError((Object _) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder<ArtistSummary?>(
    future: _artist,
    builder: (context, snap) => Artwork(
      url: snap.data?.imageUrl ?? '',
      size: 48,
      circle: true,
      icon: Icons.person_rounded,
    ),
  );
}

/// The 2 x 2 tiles. One column when large text would not fit two.
class _JumpTiles extends StatelessWidget {
  const _JumpTiles({required this.heading, required this.tiles});

  final String heading;
  final List<_Tile> tiles;

  Widget _tile(BuildContext context, _Tile tile) => Semantics(
    button: true,
    child: GlassCard(
      onTap: tile.onTap,
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Row(
          children: [
            tile.art,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tile.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.ui(
                  14,
                  weight: FontWeight.w600,
                  color: context.palette.fg,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13 ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(heading),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            spacing: 8,
            children: [
              for (var i = 0; i < tiles.length; i += columns)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child: j < tiles.length
                              ? _tile(context, tiles[j])
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The large mix of the day, with the ribbon on the right.
class _MixCard extends StatefulWidget {
  const _MixCard({super.key, required this.mix});

  final Mix mix;

  @override
  State<_MixCard> createState() => _MixCardState();
}

class _MixCardState extends State<_MixCard> {
  /// For the artist names on the card.
  late final Future<List<Track>> _tracks = context
      .read<MusicRepository>()
      .mixTracks(widget.mix)
      .catchError((Object _) => <Track>[]);

  Future<void> _play() async {
    final player = context.read<PlayerController>();
    final repo = context.read<MusicRepository>();
    try {
      var tracks = await _tracks;
      // The first load failed: try once more.
      if (tracks.isEmpty) tracks = await repo.mixTracks(widget.mix);
      if (tracks.isEmpty) throw StateError('empty mix');
      player.playTracks(tracks);
    } catch (_) {
      if (mounted) showSnack(context, "Couldn't load ${widget.mix.title}");
    }
  }

  String _subtitle(List<Track> tracks) {
    final artists = <String>{
      for (final t in tracks)
        if (t.artist.isNotEmpty) t.artist.split(',').first.trim(),
    };
    return artists.isEmpty
        ? widget.mix.subtitle.replaceAll('\n', ' ')
        : 'With ${artists.take(2).join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassCard(
      radius: 24,
      onTap: () => context.openMix(widget.mix),
      padding: const EdgeInsets.fromLTRB(20, 20, 8, 20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ribbon = (constraints.maxWidth * 0.4).clamp(0.0, 148.0);
          final text = constraints.maxWidth - ribbon - 12;
          // No ribbon when large text needs the whole card.
          final showRibbon =
              text >= MediaQuery.textScalerOf(context).scale(120);
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DisplayTitle(widget.mix.title, size: 26, maxLines: 3),
                    const SizedBox(height: 4),
                    FutureBuilder<List<Track>>(
                      future: _tracks,
                      builder: (context, snap) => Text(
                        _subtitle(snap.data ?? const []),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(14, color: p.muted),
                      ),
                    ),
                    const SizedBox(height: 16),
                    RoundPlayButton(size: 48, onTap: _play),
                  ],
                ),
              ),
              if (showRibbon) ...[
                const SizedBox(width: 12),
                SizedBox(width: ribbon, height: 120, child: const RibbonArt()),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The first five trending songs, numbered.
class _RankedList extends StatelessWidget {
  const _RankedList({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final shown = tracks.take(5).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        spacing: 8,
        children: [
          for (var i = 0; i < shown.length; i++)
            _RankedRow(tracks: shown, index: i),
        ],
      ),
    );
  }
}

class _RankedRow extends StatelessWidget {
  const _RankedRow({required this.tracks, required this.index});

  final List<Track> tracks;
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final track = tracks[index];
    final current = context.select<PlayerController, bool>(
      (c) => c.current?.id == track.id,
    );
    final playing = context.select<PlayerController, bool>((c) => c.isPlaying);
    final reco = context.read<RecommendationController>();
    final tag = reco.explanationFor(track.id)?.explainabilityTag ?? '';
    final scaler = MediaQuery.textScalerOf(context);
    final showTime = MediaQuery.sizeOf(context).width >= 600;

    return GlassCard(
      onTap: () {
        reco.recordImpression(track.id, 'trending', wasPlayed: true);
        context.read<PlayerController>().playTracks(tracks, index: index);
      },
      onLongPress: () => showTrackActions(context, track),
      padding: const EdgeInsets.fromLTRB(8, 8, 2, 8),
      child: Row(
        children: [
          SizedBox(
            width: scaler.scale(20),
            child: Center(
              child: current
                  ? EqualizerBars(
                      playing: playing,
                      size: 14,
                      color: p.accentText,
                    )
                  : Text(
                      '${index + 1}',
                      style: AppText.ui(
                        15,
                        weight: FontWeight.w600,
                        color: p.muted,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Artwork(url: track.imageUrl, size: 48, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(
                    15,
                    weight: FontWeight.w600,
                    color: current ? p.accentText : p.fg,
                  ),
                ),
                Text(
                  tag.isEmpty ? track.artist : '${track.artist} · $tag',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(13, color: p.muted),
                ),
              ],
            ),
          ),
          if (showTime)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                formatDuration(track.duration),
                style: AppText.ui(13, color: p.muted),
              ),
            ),
          IconBtn(
            Icons.more_vert_rounded,
            tooltip: 'More',
            color: p.muted,
            onTap: () => showTrackActions(context, track),
          ),
        ],
      ),
    );
  }
}

/// Still blocks in the shape of the list and the rows while the first feed
/// loads.
class _Placeholders extends StatelessWidget {
  const _Placeholders();

  Widget _block(BuildContext context, double height, [double? width]) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: context.palette.fg.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
      );

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading songs',
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          _block(context, 20, 160),
          const SizedBox(height: 4),
          for (var i = 0; i < 4; i++)
            GlassCard(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  _block(context, 48, 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        _block(context, 14, 140),
                        _block(context, 12, 90),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          _block(context, 20, 120),
          const SizedBox(height: 4),
          Row(
            spacing: 12,
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: _block(context, 96),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Height of one line of text at the listener's text size.
double _line(BuildContext context, double size) =>
    (MediaQuery.textScalerOf(context).scale(size) * 1.35).ceilToDouble();

/// Wide covers (two in view) or small squares (three in view).
class _CoverRow extends StatelessWidget {
  const _CoverRow({required this.items, required this.wide});

  final List<_Item> items;
  final bool wide;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final p = context.palette;
      final width = wide
          ? ((constraints.maxWidth - 44) / 2.1).clamp(144.0, 240.0)
          : ((constraints.maxWidth - 40) / 3.15).clamp(92.0, 136.0);
      final artHeight = wide ? width * 0.64 : width;
      return SizedBox(
        height: artHeight + 8 + _line(context, 14) + _line(context, 13),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final item = items[i];
            return Semantics(
              button: true,
              child: Pressable(
                onTap: item.onTap,
                onLongPress: item.onMore,
                child: SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: width,
                        height: artHeight,
                        child: item.art,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(
                          14,
                          weight: FontWeight.w600,
                          color: p.fg,
                        ),
                      ),
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(13, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

/// Songs three to a column, scrolling sideways.
class _SongGrid extends StatelessWidget {
  const _SongGrid({required this.items});

  final List<_Item> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final p = context.palette;
      final width = (constraints.maxWidth - 56).clamp(220.0, 340.0);
      final text = _line(context, 15) + _line(context, 13);
      final row = text > 48 ? text + 8 : 56.0;
      final rows = items.length.clamp(1, 3);
      return SizedBox(
        height: row * rows,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemExtent: width,
          itemCount: (items.length / 3).ceil(),
          itemBuilder: (context, column) => Column(
            children: [
              for (final item in items.skip(column * 3).take(3))
                SizedBox(
                  height: row,
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          child: Pressable(
                            onTap: item.onTap,
                            onLongPress: item.onMore,
                            tilt: 0,
                            child: Row(
                              children: [
                                SizedBox.square(dimension: 48, child: item.art),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppText.ui(
                                          15,
                                          weight: FontWeight.w600,
                                          color: p.fg,
                                        ),
                                      ),
                                      Text(
                                        item.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppText.ui(13, color: p.muted),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconBtn(
                        Icons.more_vert_rounded,
                        tooltip: 'More',
                        color: p.muted,
                        onTap: item.onMore,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

// ---- quiet cards -----------------------------------------------------------

/// A small card that asks for one thing and can be closed.
class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 0, 4, 4),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Icon(icon, size: 22, color: p.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppText.ui(
                            15,
                            weight: FontWeight.w600,
                            color: p.fg,
                          ),
                        ),
                        Text(body, style: AppText.ui(13, color: p.muted)),
                      ],
                    ),
                  ),
                ),
                IconBtn(
                  Icons.close_rounded,
                  tooltip: 'Close',
                  color: p.muted,
                  onTap: onClose,
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onAction, child: Text(action)),
            ),
          ],
        ),
      ),
    );
  }
}

class _TasteBanner extends StatelessWidget {
  const _TasteBanner();

  @override
  Widget build(BuildContext context) {
    final reco = context.watch<RecommendationController>();
    if (!reco.showTasteBanner) return const SizedBox.shrink();
    return _PromptCard(
      icon: Icons.auto_awesome_outlined,
      title: 'Personalize your taste',
      body: 'Pick artists and languages for your daily mixes.',
      action: 'Tune',
      onAction: context.openTasteOnboarding,
      onClose: reco.dismissTasteBanner,
    );
  }
}

class _RegionPrompt extends StatelessWidget {
  const _RegionPrompt();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<PersonalizationController>();
    if (!settings.shouldOfferRegion) return const SizedBox.shrink();
    return _PromptCard(
      icon: Icons.near_me_outlined,
      title: 'Music from your region',
      body:
          'See songs popular near you. '
          'Melofy uses your approximate location.',
      action: 'Allow',
      onAction: () async {
        final status = await settings.setUseRegion(true);
        if (!context.mounted || status == LocationStatus.ok) return;
        unawaited(settings.dismissRegionPrompt());
        showSnack(context, 'You can turn this on in Music Languages');
      },
      onClose: settings.dismissRegionPrompt,
    );
  }
}

/// Cover for a [Mix] with instant static memory caching.
class MixCover extends StatefulWidget {
  const MixCover({super.key, required this.mix, this.size});

  final Mix mix;
  final double? size;

  static final Map<String, String> _coverCache = {};

  @override
  State<MixCover> createState() => _MixCoverState();
}

class _MixCoverState extends State<MixCover> {
  Future<List<Track>>? _tracks;

  @override
  void initState() {
    super.initState();
    _checkCache();
  }

  void _checkCache() {
    if (!MixCover._coverCache.containsKey(widget.mix.id)) {
      final id = widget.mix.id;
      // Cached from the request itself. A builder can still be showing the
      // previous mix's songs when this one's id is already in place.
      _tracks = context.read<MusicRepository>().mixTracks(widget.mix).then((
        tracks,
      ) {
        final url = tracks.firstOrNull?.imageUrl ?? '';
        if (url.isNotEmpty) MixCover._coverCache[id] = url;
        return tracks;
      });
    }
  }

  @override
  void didUpdateWidget(MixCover old) {
    super.didUpdateWidget(old);
    if (old.mix.id != widget.mix.id) {
      _checkCache();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cachedUrl = MixCover._coverCache[widget.mix.id];
    if (cachedUrl != null) {
      return Artwork(
        url: cachedUrl,
        size: widget.size,
        radius: 0,
        icon: Icons.queue_music_rounded,
      );
    }

    return FutureBuilder<List<Track>>(
      future: _tracks,
      builder: (context, snap) {
        final url = snap.connectionState == ConnectionState.done
            ? snap.data?.firstOrNull?.imageUrl
            : null;
        return Artwork(
          url: url ?? '',
          size: widget.size,
          radius: 0,
          icon: Icons.queue_music_rounded,
        );
      },
    );
  }
}

class _PopularArtists extends StatelessWidget {
  const _PopularArtists();

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final names = context.select<HomeController, List<String>>(
      (h) => h.artistNames,
    );

    return AsyncView<List<ArtistSummary>>(
      // New names need a new request, not the row already on screen.
      key: ValueKey(names.join('|')),
      load: () async {
        final found = await Future.wait(
          names.map((name) async {
            try {
              return await repo.findArtist(name);
            } catch (_) {
              return null;
            }
          }),
        );
        final seen = <String>{};
        return [
          for (final artist in found.whereType<ArtistSummary>())
            if (artist.id.isNotEmpty && seen.add(artist.id)) artist,
        ];
      },
      loading: LoadingView(height: ArtistCircle.rowHeightFor(context, 84)),
      builder: (context, artists) => _ArtistRow(artists: artists),
    );
  }
}

/// Round artist photo with the name under it.
class ArtistCircle extends StatelessWidget {
  const ArtistCircle({
    super.key,
    required this.artist,
    this.size = 64,
    this.onOpen,
  });

  final ArtistSummary artist;

  /// Called just before the artist page opens.
  final VoidCallback? onOpen;
  final double size;

  static const rowHeight = 112.0;

  /// Row height that also fits large text.
  static double rowHeightFor(BuildContext context, [double size = 64]) =>
      size + 8 + _line(context, 13);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: Pressable(
        onTap: () {
          onOpen?.call();
          context.openArtist(artist.id);
        },
        scale: 0.9,
        child: SizedBox(
          width: size + 12,
          child: Column(
            children: [
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: p.glassBorder),
                ),
                child: Artwork(
                  url: artist.imageUrl,
                  size: size,
                  circle: true,
                  icon: Icons.person_rounded,
                ),
              ),
              const SizedBox(height: 8),
              // Flexible: a row of fixed height clips instead of overflowing.
              Flexible(
                child: Text(
                  artist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppText.ui(13, weight: FontWeight.w500, color: p.fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistRow extends StatelessWidget {
  const _ArtistRow({required this.artists});

  final List<ArtistSummary> artists;

  @override
  Widget build(BuildContext context) {
    final shown = artists.take(14).toList();
    return SizedBox(
      height: ArtistCircle.rowHeightFor(context, 84),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: shown.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) => ArtistCircle(artist: shown[i], size: 84),
      ),
    );
  }
}

// ---- filter tabs -----------------------------------------------------------

/// Track list for a Home filter chip.
class _FilteredTracks extends StatelessWidget {
  const _FilteredTracks({super.key, required this.selection});

  final String selection;

  /// The recommender knows every tab by name. Plain mix searches are only for
  /// when it has nothing.
  Future<List<Track>> _load(
    BuildContext context, {
    required bool charts,
  }) async {
    final repo = context.read<MusicRepository>();
    final reco = context.read<RecommendationController>();
    final home = context.read<HomeController>();
    final mix =
        home.filters[selection] ??
        Mix(
          id: 'filter_$selection',
          title: selection,
          queries: ['${home.languages.firstOrNull ?? ''} $selection'.trim()],
        );
    try {
      final tracks = await reco.forSelection(
        selection,
        language: home.activeLanguage,
        limit: charts ? 50 : 30,
      );
      if (tracks.isNotEmpty) return tracks;
    } catch (e) {
      debugPrint('$selection tab failed, using its mix: $e');
    }
    return reco.engine.allowed(await repo.mixTracks(mix));
  }

  @override
  Widget build(BuildContext context) {
    final reco = context.watch<RecommendationController>();
    final isCharts = selection.toLowerCase().contains('chart');

    return AsyncView<List<Track>>(
      load: () => _load(context, charts: isCharts),
      builder: (context, tracks) {
        final player = context.read<PlayerController>();
        final p = context.palette;
        if (tracks.isEmpty) {
          return const MessageView(
            icon: Icons.music_off_rounded,
            title: 'Nothing here yet',
            subtitle: 'Try another language or pull down to refresh.',
          );
        }
        return Column(
          children: [
            if (isCharts)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.leaderboard_outlined, color: p.muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'From the catalog charts in your languages',
                          style: AppText.ui(14, color: p.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${tracks.length} songs · '
                      '${selection == 'For You' ? 'For you' : selection}',
                      style: AppText.ui(
                        14,
                        color: p.muted,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconBtn(
                    Icons.shuffle_rounded,
                    tooltip: 'Shuffle',
                    onTap: () => player.shufflePlay(tracks),
                  ),
                  const SizedBox(width: 8),
                  RoundPlayButton(onTap: () => player.playTracks(tracks)),
                ],
              ),
            ),
            for (var i = 0; i < tracks.length; i++)
              TrackTile(
                number: isCharts ? '${i + 1}' : null,
                track: tracks[i],
                tag: reco.explanationFor(tracks[i].id)?.explainabilityTag,
                onTap: () => player.playTracks(tracks, index: i),
              ),
          ],
        );
      },
    );
  }
}
