import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../recommendation/controller.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/mini_player.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';

/// Artist page: photo, play/shuffle/follow, popular songs, albums and facts.
class ArtistScreen extends StatefulWidget {
  const ArtistScreen({super.key, required this.artistId});

  final String artistId;

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  /// The loading and error states need their own back button.
  bool _loaded = false;

  Future<ArtistDetails> _load() async {
    final artist = await context.read<MusicRepository>().artist(
      widget.artistId,
    );
    if (mounted) setState(() => _loaded = true);
    return artist;
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      child: Scaffold(
        extendBody: true,
        bottomNavigationBar: const BottomBarArea(child: MiniPlayer()),
        // The builder gives the body the theme and the mini player's height.
        body: Builder(
          builder: (context) => AppBackdrop(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Centered, so the error message sits mid screen.
                Center(
                  child: AsyncView<ArtistDetails>(
                    load: _load,
                    builder: (_, artist) => _ArtistBody(artist: artist),
                  ),
                ),
                if (!_loaded)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + 4,
                    left: 8,
                    child: IconBtn(
                      Icons.arrow_back_rounded,
                      tooltip: 'Back',
                      onTap: () => Navigator.maybePop(context),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtistBody extends StatefulWidget {
  const _ArtistBody({required this.artist});

  final ArtistDetails artist;

  @override
  State<_ArtistBody> createState() => _ArtistBodyState();
}

class _ArtistBodyState extends State<_ArtistBody> {
  static const _tabs = ['Music', 'About'];

  /// Tight enough for the three buttons to share a row.
  static const _buttonPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 12,
  );
  int _tab = 0;
  bool _showAllSongs = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final artist = widget.artist;
    final topPadding = MediaQuery.paddingOf(context).top;
    final screen = MediaQuery.sizeOf(context);
    final photo = (screen.height * 0.34).clamp(160.0, 300.0) + topPadding;

    return Stack(
      fit: StackFit.expand,
      children: [
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: _header(context, photo)),
            SliverToBoxAdapter(child: _tabBar(context)),
            if (_tab == 0) ..._music(context) else _about(context),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 16 + MediaQuery.paddingOf(context).bottom,
              ),
            ),
          ],
        ),
        _topBar(context, artist.summary.name, photo),
      ],
    );
  }

  /// Clear over the photo, solid with the name once the photo is gone.
  Widget _topBar(BuildContext context, String name, double photo) {
    final p = context.palette;
    final topPadding = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ListenableBuilder(
        listenable: _scroll,
        builder: (context, _) {
          final solid =
              _scroll.hasClients &&
              _scroll.offset > photo - topPadding - 48 - kToolbarHeight;
          // Over the photo the status bar sits on a dark shade.
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: solid && !p.isDark
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light,
            child: ColoredBox(
              color: solid ? p.bg : p.bg.withValues(alpha: 0),
              child: Padding(
                padding: EdgeInsets.fromLTRB(8, topPadding + 4, 16, 4),
                child: Row(
                  children: [
                    GlassIconButton(
                      Icons.arrow_back_rounded,
                      tooltip: 'Back',
                      onTap: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: solid
                          ? Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.ui(
                                18,
                                weight: FontWeight.w600,
                                color: p.fg,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The photo with the name card laid over its lower edge.
  Widget _header(BuildContext context, double photo) {
    final artist = widget.artist;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: photo,
          child: ExcludeSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Fades out, so it meets the page backdrop without a seam.
                ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.6, 1],
                    colors: [Colors.white, Colors.transparent],
                  ).createShader(bounds),
                  child: Artwork(
                    url: artist.summary.imageUrl,
                    radius: 0,
                    icon: Icons.person_rounded,
                  ),
                ),
                // Dark shade under the status bar icons and the back button.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.4],
                      colors: [
                        Colors.black.withValues(alpha: 0.7),
                        Colors.black.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, photo - 48, 16, 0),
          child: Entrance(offset: 36, child: _nameCard(context)),
        ),
      ],
    );
  }

  Widget _nameCard(BuildContext context) {
    final artist = widget.artist;
    final p = context.palette;
    final player = context.watch<PlayerController>();
    final library = context.watch<LibraryController>();
    final following = library.isFollowing(artist.summary.id);
    final topTracks = artist.topTracks;

    final current = player.current;
    final isThisQueued =
        current != null && topTracks.any((t) => t.id == current.id);
    final playing = isThisQueued && player.isPlaying;

    final language = artist.language ?? '';
    final facts = [
      if (artist.followers != null)
        '${formatCount(artist.followers!)} followers',
      if (language.isNotEmpty) _capitalize(language),
    ].join(' · ');

    return DecoratedBox(
      decoration: BoxDecoration(
        // Nearly solid, so the name stays readable over any photo.
        color: p.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.glassBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DisplayTitle(artist.summary.name, maxLines: 2),
              if (facts.isNotEmpty)
                Text(facts, style: AppText.ui(14, color: p.muted)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (topTracks.isNotEmpty) ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(padding: _buttonPadding),
                      onPressed: () => isThisQueued
                          ? player.togglePlay()
                          : player.playTracks(topTracks),
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(playing ? 'Pause' : 'Play'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(padding: _buttonPadding),
                      onPressed: () => player.shufflePlay(topTracks),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle'),
                    ),
                  ],
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: _buttonPadding),
                    onPressed: () {
                      library.toggleFollow(artist.summary);
                      if (!following) {
                        context.read<RecommendationController>().noteFollowed(
                          artist.summary,
                        );
                      }
                    },
                    // The check marks the state without relying on color.
                    icon: following ? const Icon(Icons.check_rounded) : null,
                    label: Text(following ? 'Following' : 'Follow'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabBar(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      // Wraps when large text makes the tabs too wide for one line.
      child: Wrap(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Semantics(
              button: true,
              selected: i == _tab,
              child: InkWell(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 64,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  margin: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: i == _tab ? p.accentText : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    _tabs[i],
                    textAlign: TextAlign.center,
                    style: AppText.ui(
                      16,
                      weight: i == _tab ? FontWeight.w700 : FontWeight.w400,
                      color: i == _tab ? p.accentText : p.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _music(BuildContext context) {
    final artist = widget.artist;
    final p = context.palette;
    final topTracks = artist.topTracks;
    final shown = _showAllSongs ? topTracks : topTracks.take(5).toList();

    return [
      if (topTracks.isEmpty && artist.albums.isEmpty)
        const SliverToBoxAdapter(
          child: MessageView(
            icon: Icons.music_note_rounded,
            title: 'No songs here',
            subtitle: 'Please try again later.',
          ),
        ),
      if (topTracks.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: DisplayTitle(
                    _showAllSongs
                        ? 'All songs (${topTracks.length})'
                        : 'Popular songs',
                    size: 18,
                  ),
                ),
                if (topTracks.length > 5)
                  TextButton(
                    onPressed: () =>
                        setState(() => _showAllSongs = !_showAllSongs),
                    child: Text(_showAllSongs ? 'Show fewer' : 'See all'),
                  ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (context, i) {
            final t = shown[i];
            return Entrance(
              index: i,
              child: TrackTile(
                track: t,
                number: (i + 1).toString().padLeft(2, '0'),
                subtitle: t.playCount != null
                    ? '${formatCount(t.playCount!)} plays'
                    : t.album,
                onTap: () => context.read<PlayerController>().playTracks(
                  topTracks,
                  index: i,
                ),
              ),
            );
          },
        ),
      ],
      if (artist.albums.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionHeader('Albums')),
        SliverToBoxAdapter(
          // A row, not a fixed-height list, so large text never clips.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                for (final album in artist.albums)
                  Pressable(
                    onTap: () => context.openAlbum(album.id),
                    child: SizedBox(
                      width: 136,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Artwork(
                            url: album.imageUrl,
                            size: 136,
                            radius: 16,
                            icon: Icons.album_rounded,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            album.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.ui(
                              14,
                              weight: FontWeight.w600,
                              color: p.fg,
                            ),
                          ),
                          if (album.year.isNotEmpty)
                            Text(
                              album.year,
                              style: AppText.ui(13, color: p.muted),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  Widget _about(BuildContext context) {
    final artist = widget.artist;
    final p = context.palette;
    final language = artist.language ?? '';
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (artist.followers != null)
                _Fact('Followers', formatCount(artist.followers!)),
              if (language.isNotEmpty) _Fact('Language', _capitalize(language)),
              _Fact('Top songs', '${artist.topTracks.length}'),
              const SizedBox(height: 12),
              Text(
                artist.bio ?? 'No biography for this artist yet.',
                style: AppText.ui(14, color: p.muted, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        children: [
          Text(label, style: AppText.ui(14, color: p.muted)),
          Text(
            value,
            style: AppText.ui(14, weight: FontWeight.w600, color: p.fg),
          ),
        ],
      ),
    );
  }
}
