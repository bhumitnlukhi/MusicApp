import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../state/home_controller.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/mini_player.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';
import 'library_screen.dart';

/// What a [CollectionScreen] shows.
sealed class CollectionSource {
  const CollectionSource();
}

class MixSource extends CollectionSource {
  const MixSource(this.mix);
  final Mix mix;
}

class AlbumSource extends CollectionSource {
  const AlbumSource(this.albumId);
  final String albumId;
}

class PlaylistSource extends CollectionSource {
  const PlaylistSource(this.playlistId);
  final String playlistId;
}

/// An editorial playlist from the catalog (a chart or an editor's pick).
class CatalogPlaylistSource extends CollectionSource {
  const CatalogPlaylistSource(this.playlist);
  final PlaylistSummary playlist;
}

class LikedSource extends CollectionSource {
  const LikedSource();
}

/// Everything the header + list needs, regardless of source.
class _CollectionData {
  const _CollectionData({
    required this.kind,
    required this.title,
    required this.coverUrl,
    required this.tracks,
    this.byline = '',
    this.year = '',
    this.album,
    this.playlist,
    this.mix,
  });

  /// Shown in the top bar until the title scrolls under it.
  final String kind;
  final String title;
  final String byline;
  final String year;
  final String coverUrl;
  final List<Track> tracks;
  final AlbumSummary? album;
  final UserPlaylist? playlist;
  final Mix? mix;
}

/// Track list screen used for mixes, albums, playlists and Liked songs.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, required this.source});

  final CollectionSource source;

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      child: Scaffold(
        extendBody: true,
        bottomNavigationBar: const BottomBarArea(child: MiniPlayer()),
        // The builder gives the body the theme and the mini player's height.
        body: Builder(
          builder: (context) => AppBackdrop(
            child: SafeArea(
              bottom: false,
              child: switch (source) {
                MixSource(:final mix) => _Loaded<List<Track>>(
                  load: () => context.read<MusicRepository>().mixTracks(mix),
                  builder: (_, tracks) => _CollectionBody(
                    data: _CollectionData(
                      kind: 'Mix for you',
                      title: mix.title,
                      byline: _fromArtists(tracks) ?? mix.subtitle,
                      coverUrl: tracks.firstOrNull?.imageUrl ?? '',
                      tracks: tracks,
                      mix: mix,
                    ),
                  ),
                ),
                AlbumSource(:final albumId) => _Loaded<AlbumDetails>(
                  load: () => context.read<MusicRepository>().album(albumId),
                  builder: (_, album) => _CollectionBody(
                    data: _CollectionData(
                      kind: 'Album',
                      title: album.summary.title,
                      byline: album.summary.artist,
                      year: album.summary.year,
                      coverUrl: album.summary.imageUrl,
                      tracks: album.tracks,
                      album: album.summary,
                    ),
                  ),
                ),
                CatalogPlaylistSource(:final playlist) =>
                  _Loaded<PlaylistDetails>(
                    load: () => context.read<MusicRepository>().catalogPlaylist(
                      playlist.id,
                      languages: context.read<HomeController>().languages,
                    ),
                    builder: (_, details) => _CollectionBody(
                      data: _CollectionData(
                        kind: 'Playlist',
                        title: details.summary.title.isEmpty
                            ? playlist.title
                            : details.summary.title,
                        byline: details.summary.subtitle,
                        coverUrl: details.summary.imageUrl.isEmpty
                            ? playlist.imageUrl
                            : details.summary.imageUrl,
                        tracks: details.tracks,
                      ),
                    ),
                  ),
                PlaylistSource(:final playlistId) =>
                  Consumer<LibraryController>(
                    builder: (context, library, _) {
                      final playlist = library.playlist(playlistId);
                      if (playlist == null) {
                        return MessageView(
                          icon: Icons.queue_music_rounded,
                          title: 'Playlist not found',
                          actionLabel: 'Go back',
                          onAction: () => Navigator.maybePop(context),
                        );
                      }
                      return _CollectionBody(
                        data: _CollectionData(
                          kind: 'Playlist',
                          title: playlist.name,
                          byline: 'Created by you',
                          coverUrl: playlist.tracks.firstOrNull?.imageUrl ?? '',
                          tracks: playlist.tracks,
                          playlist: playlist,
                        ),
                      );
                    },
                  ),
                LikedSource() => const _LikedBody(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// "From Meher, Ira Sen and 3 more", from the songs in the mix.
String? _fromArtists(List<Track> tracks) {
  final names = <String>{
    for (final track in tracks) track.artist.split(',').first.trim(),
  }..remove('');
  return switch (names.toList()) {
    [] => null,
    [final a] => 'From $a',
    [final a, final b] => 'From $a and $b',
    [final a, final b, ...final rest] => 'From $a, $b and ${rest.length} more',
  };
}

/// "54 min" or "1 hr 12 min". Empty when the songs have no length.
String _totalTime(List<Track> tracks) {
  final total = tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
  if (total == Duration.zero) return '';
  final hours = total.inHours;
  final minutes = total.inMinutes.remainder(60);
  return hours == 0 ? '${total.inMinutes} min' : '$hours hr $minutes min';
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final current = player.current;
    final isThisQueued =
        current != null && tracks.any((t) => t.id == current.id);
    final playing = isThisQueued && player.isPlaying;
    return FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(148, 52)),
      onPressed: () =>
          isThisQueued ? player.togglePlay() : player.playTracks(tracks),
      icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
      label: Text(playing ? 'Pause' : 'Play'),
    );
  }
}

/// A loader with a back button while there is no content to hold one.
class _Loaded<T> extends StatefulWidget {
  const _Loaded({required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<_Loaded<T>> createState() => _LoadedState<T>();
}

class _LoadedState<T> extends State<_Loaded<T>> {
  bool _loaded = false;

  Future<T> _load() async {
    final data = await widget.load();
    if (mounted) setState(() => _loaded = true);
    return data;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // Centered, so the error message sits mid screen.
      Center(
        child: AsyncView<T>(load: _load, builder: widget.builder),
      ),
      if (!_loaded)
        Positioned(
          top: 4,
          left: 8,
          child: IconBtn(
            Icons.arrow_back_rounded,
            tooltip: 'Back',
            onTap: () => Navigator.maybePop(context),
          ),
        ),
    ],
  );
}

class _CollectionBody extends StatefulWidget {
  const _CollectionBody({required this.data});

  final _CollectionData data;

  @override
  State<_CollectionBody> createState() => _CollectionBodyState();
}

class _CollectionBodyState extends State<_CollectionBody> {
  final _scroll = ScrollController();

  /// Space above the cover: card margin and card padding.
  static const _coverTop = 32.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _playlistMenu() async {
    final id = widget.data.playlist!.id;
    final library = context.read<LibraryController>();
    final route = ModalRoute.of(context);
    await showPlaylistMenu(context, widget.data.playlist!);
    // Deleted from here: leave the page.
    if (library.playlist(id) == null && (route?.isCurrent ?? false)) {
      route!.navigator?.pop();
    }
  }

  void _remove(Track track) {
    context.read<LibraryController>().removeFromPlaylist(
      widget.data.playlist!.id,
      track.id,
    );
    showSnack(context, 'Removed from ${widget.data.title}');
  }

  void _saveMix() {
    final library = context.read<LibraryController>();
    final playlist = library.createPlaylist(widget.data.title);
    for (final track in widget.data.tracks) {
      library.addToPlaylist(playlist.id, track);
    }
    showSnack(context, 'Saved to your library as ${playlist.name}');
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final tracks = data.tracks;
    final p = context.palette;
    final cover = (MediaQuery.sizeOf(context).height * 0.3).clamp(120.0, 176.0);
    // Offset at which the title has gone under the top bar.
    final titleGone =
        _coverTop + cover + 16 + MediaQuery.textScalerOf(context).scale(26);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconBtn(
                Icons.arrow_back_rounded,
                tooltip: 'Back',
                onTap: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _scroll,
                  builder: (context, _) {
                    final collapsed =
                        _scroll.hasClients && _scroll.offset > titleGone;
                    return Text(
                      collapsed ? data.title : data.kind,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppText.ui(
                        16,
                        weight: FontWeight.w600,
                        color: collapsed ? p.fg : p.muted,
                      ),
                    );
                  },
                ),
              ),
              if (data.playlist != null)
                IconBtn(
                  Icons.more_vert_rounded,
                  tooltip: 'Playlist options',
                  onTap: _playlistMenu,
                )
              else
                const SizedBox(width: 48),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(child: _header(context, cover)),
              if (tracks.isEmpty)
                SliverToBoxAdapter(
                  child: data.playlist != null
                      ? MessageView(
                          icon: Icons.music_note_rounded,
                          title: 'No songs yet',
                          subtitle: "Use Add to playlist from any song's menu.",
                          actionLabel: 'Find songs',
                          onAction: context.openSearch,
                        )
                      : const MessageView(
                          icon: Icons.music_note_rounded,
                          title: 'No songs here',
                          subtitle: 'Please try again later.',
                        ),
                )
              else
                SliverList.builder(
                  itemCount: tracks.length,
                  itemBuilder: (context, i) =>
                      Entrance(index: i, child: _row(context, i)),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 16 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, int i) {
    final data = widget.data;
    final track = data.tracks[i];
    void play() =>
        context.read<PlayerController>().playTracks(data.tracks, index: i);

    // Mixes and catalog playlists show covers, like any other song list.
    if (data.album == null && data.playlist == null) {
      return TrackTile(track: track, onTap: play);
    }

    return TrackTile(
      track: track,
      number: '${i + 1}',
      showArtwork: false,
      showDuration: true,
      onTap: play,
      onRemove: data.playlist == null ? null : () => _remove(track),
    );
  }

  /// Cover, names and buttons. One layout for albums, playlists and mixes.
  Widget _header(BuildContext context, double cover) {
    final data = widget.data;
    final tracks = data.tracks;
    final p = context.palette;
    final library = context.watch<LibraryController>();
    final player = context.read<PlayerController>();
    final album = data.album;
    final mix = data.mix;
    final saved = album != null && library.isAlbumSaved(album.id);
    final mixSaved =
        mix != null &&
        library.playlists.any(
          (x) =>
              x.name == data.title &&
              tracks.every((t) => x.tracks.any((s) => s.id == t.id)),
        );
    final meta = [
      data.year,
      songCount(tracks.length),
      _totalTime(tracks),
    ].where((s) => s.isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: GlassCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(16, _coverTop - 8, 16, 24),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              // The cover shrinks and fades inside its own space, so it never
              // reaches the title below.
              ListenableBuilder(
                listenable: _scroll,
                builder: (context, child) {
                  final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                  final gone = (offset / cover).clamp(0.0, 1.0);
                  return Opacity(
                    opacity: 1 - gone,
                    child: Transform.scale(
                      scale: Motion.reduced(context) ? 1 : 1 - gone * 0.4,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    ),
                  );
                },
                child: ExcludeSemantics(
                  child: Artwork(
                    url: data.coverUrl,
                    size: cover,
                    radius: 16,
                    icon: album != null
                        ? Icons.album_rounded
                        : Icons.queue_music_rounded,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  data.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppText.display(26, color: p.fg),
                ),
              ),
              if (data.byline.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  data.byline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppText.ui(
                    15,
                    weight: FontWeight.w600,
                    color: p.muted,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                meta,
                textAlign: TextAlign.center,
                style: AppText.ui(13, color: p.muted),
              ),
              if (tracks.isNotEmpty || album != null) ...[
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (tracks.isNotEmpty) _PlayButton(tracks: tracks),
                    if (mix != null && tracks.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: mixSaved ? null : _saveMix,
                        icon: Icon(
                          mixSaved ? Icons.check_rounded : Icons.save_outlined,
                        ),
                        label: Text(mixSaved ? 'Saved' : 'Save as playlist'),
                      ),
                    if (tracks.isNotEmpty)
                      GlassIconButton(
                        Icons.shuffle_rounded,
                        tooltip: 'Shuffle play',
                        onTap: () => player.shufflePlay(tracks),
                      ),
                    if (album != null)
                      GlassIconButton(
                        saved
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        tooltip: saved ? 'Remove saved album' : 'Save album',
                        color: saved ? p.accentText : null,
                        onTap: () => library.toggleSaveAlbum(album),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LikedBody extends StatelessWidget {
  const _LikedBody();

  @override
  Widget build(BuildContext context) {
    final liked = context.watch<LibraryController>().liked;
    final p = context.palette;
    final bottom = 16 + MediaQuery.paddingOf(context).bottom;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: ScreenHeader(
            title: 'Liked songs',
            subtitle: songCount(liked.length),
            onBack: () => Navigator.maybePop(context),
          ),
        ),
        if (liked.isEmpty)
          // Not MessageView: it cannot be measured by a fill sliver.
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GlassCard(
                    radius: 24,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.favorite_rounded,
                          size: 36,
                          color: p.accentText,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No liked songs yet',
                          textAlign: TextAlign.center,
                          style: AppText.display(18, color: p.fg),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Songs you like appear here. Tap the heart on any '
                          'song.',
                          textAlign: TextAlign.center,
                          style: AppText.ui(15, color: p.muted),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: context.openSearch,
                          child: const Text('Find songs'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PlayButton(tracks: liked),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(148, 52),
                    ),
                    onPressed: () =>
                        context.read<PlayerController>().shufflePlay(liked),
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Shuffle'),
                  ),
                ],
              ),
            ),
          ),
          SliverList.builder(
            itemCount: liked.length,
            itemBuilder: (context, i) => Entrance(
              index: i,
              child: LikedTrackRow(tracks: liked, index: i),
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: bottom)),
        ],
      ],
    );
  }
}

/// A liked song: filled heart to unlike, then the song menu.
class LikedTrackRow extends StatelessWidget {
  const LikedTrackRow({super.key, required this.tracks, required this.index});

  final List<Track> tracks;
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final track = tracks[index];
    return TrackTile(
      track: track,
      onTap: () =>
          context.read<PlayerController>().playTracks(tracks, index: index),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconBtn(
            Icons.favorite_rounded,
            tooltip: 'Unlike',
            color: p.accentText,
            onTap: () {
              // No Undo: the controller cannot put a song back in its old
              // place.
              showSnack(context, 'Removed from Liked songs');
              context.read<LibraryController>().toggleLike(track);
            },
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
