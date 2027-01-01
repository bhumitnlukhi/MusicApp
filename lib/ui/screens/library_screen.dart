import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/library_controller.dart';
import '../../state/local_audio_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';
import 'collection_screen.dart';

/// Library tab: playlists, liked songs, followed artists, saved albums and the
/// audio files on this phone.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  /// Bump the value to open the "On this phone" tab from elsewhere.
  static final ValueNotifier<int> deviceTabRequest = ValueNotifier(0);

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  static const _tabs = [
    'Playlists',
    'Liked',
    'Artists',
    'Albums',
    'On this phone',
  ];
  static const _onThisPhone = 4;

  int _tab = 0;

  /// False = recently added first, which is the stored order.
  bool _byName = false;

  @override
  void initState() {
    super.initState();
    LibraryScreen.deviceTabRequest.addListener(_showOnThisPhone);
  }

  @override
  void dispose() {
    LibraryScreen.deviceTabRequest.removeListener(_showOnThisPhone);
    super.dispose();
  }

  void _showOnThisPhone() => setState(() => _tab = _onThisPhone);

  List<T> _sorted<T>(List<T> items, String Function(T) name) => _byName
      ? ([...items]..sort(
          (a, b) => name(a).toLowerCase().compareTo(name(b).toLowerCase()),
        ))
      : items;

  Future<void> _chooseSort(BuildContext context) async {
    final byName = await showGlassSheet<bool>(
      context,
      title: 'Sort by',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final (value, label) in const [
            (false, 'Recently added'),
            (true, 'Name'),
          ])
            Semantics(
              button: true,
              selected: value == _byName,
              child: GlassCard(
                selected: value == _byName,
                onTap: () => Navigator.pop(sheet, value),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: AppText.ui(
                          16,
                          weight: FontWeight.w600,
                          color: sheet.palette.fg,
                        ),
                      ),
                    ),
                    if (value == _byName)
                      Icon(
                        Icons.check_rounded,
                        color: sheet.palette.accentText,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (byName != null && mounted) setState(() => _byName = byName);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final local = context.watch<LocalAudioController>();

    // One orange button per screen: the plus button steps back when the tab
    // below already has one.
    final tabHasMainAction = switch (_tab) {
      0 => library.playlists.isEmpty,
      1 => library.liked.isEmpty,
      2 => library.followedArtists.isEmpty,
      3 => library.savedAlbums.isEmpty,
      _ =>
        defaultTargetPlatform != TargetPlatform.iOS &&
            !local.hasPermission &&
            !local.isLoading,
    };

    return ThemedScreen(
      // The builder gives sheets and snackbars a context under the theme.
      child: Builder(
        builder: (context) => Scaffold(
          body: AppBackdrop(
            child: SafeArea(
              bottom: false,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: ScreenHeader(
                      title: 'Your library',
                      actions: [
                        if (_tab != _onThisPhone)
                          GlassIconButton(
                            Icons.swap_vert_rounded,
                            tooltip: 'Sort',
                            onTap: () => _chooseSort(context),
                          ),
                        GlassIconButton(
                          Icons.add_rounded,
                          tooltip: 'New playlist',
                          filled: !tabHasMainAction,
                          onTap: () => showCreatePlaylistDialog(context),
                        ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: PillTabs(
                      tabs: _tabs,
                      selected: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.only(
                      top: 12,
                      bottom: 16 + MediaQuery.paddingOf(context).bottom,
                    ),
                    sliver: switch (_tab) {
                      0 => _playlists(context, library),
                      1 => _liked(context, library),
                      2 => _artists(context, library),
                      3 => _albums(context, library),
                      _ => const _OnThisPhone(),
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _playlists(BuildContext context, LibraryController library) {
    final p = context.palette;
    final playlists = _sorted(library.playlists, (x) => x.name);
    return SliverList.list(
      children: [
        _LibraryRow(
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: p.raised,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.favorite_rounded, color: p.accentText),
          ),
          title: 'Liked songs',
          subtitle: 'Playlist · ${songCount(library.liked.length)}',
          trailing: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(Icons.chevron_right_rounded, color: p.muted),
          ),
          onTap: context.openLiked,
        ),
        for (final (i, playlist) in playlists.indexed)
          _LibraryRow(
            index: i + 1,
            leading: Artwork(
              url: playlist.tracks.firstOrNull?.imageUrl ?? '',
              size: 48,
              icon: Icons.queue_music_rounded,
            ),
            title: playlist.name,
            subtitle: 'Playlist · ${songCount(playlist.tracks.length)}',
            trailing: IconBtn(
              Icons.more_vert_rounded,
              tooltip: 'Playlist options',
              color: p.muted,
              onTap: () => showPlaylistMenu(context, playlist),
            ),
            onTap: () => context.openPlaylist(playlist.id),
            onLongPress: () => showPlaylistMenu(context, playlist),
          ),
        if (playlists.isEmpty)
          _EmptyCard(
            icon: Icons.queue_music_rounded,
            title: 'No playlists yet',
            subtitle: 'Save songs you love into your own playlists.',
            actionLabel: 'Create playlist',
            onAction: () => showCreatePlaylistDialog(context),
          ),
      ],
    );
  }

  Widget _liked(BuildContext context, LibraryController library) {
    final liked = _sorted(library.liked, (t) => t.title);
    if (liked.isEmpty) {
      return SliverToBoxAdapter(
        child: _EmptyCard(
          icon: Icons.favorite_rounded,
          title: 'No liked songs yet',
          subtitle: 'Songs you like appear here. Tap the heart on any song.',
          actionLabel: 'Find songs',
          onAction: context.openSearch,
        ),
      );
    }
    return SliverList.builder(
      itemCount: liked.length,
      itemBuilder: (context, i) => Entrance(
        index: i,
        child: LikedTrackRow(tracks: liked, index: i),
      ),
    );
  }

  Widget _artists(BuildContext context, LibraryController library) {
    final artists = _sorted(library.followedArtists, (a) => a.name);
    if (artists.isEmpty) {
      return SliverToBoxAdapter(
        child: _EmptyCard(
          icon: Icons.person_rounded,
          title: 'No artists yet',
          subtitle: 'Tap Follow on an artist to see them here.',
          actionLabel: 'Find artists',
          onAction: context.openSearch,
        ),
      );
    }
    return SliverList.builder(
      itemCount: artists.length,
      itemBuilder: (context, i) {
        final artist = artists[i];
        return _LibraryRow(
          index: i,
          leading: Artwork(
            url: artist.imageUrl,
            size: 48,
            circle: true,
            icon: Icons.person_rounded,
          ),
          title: artist.name,
          subtitle: 'Artist',
          onTap: () => context.openArtist(artist.id),
        );
      },
    );
  }

  Widget _albums(BuildContext context, LibraryController library) {
    final albums = _sorted(library.savedAlbums, (a) => a.title);
    if (albums.isEmpty) {
      return SliverToBoxAdapter(
        child: _EmptyCard(
          icon: Icons.album_rounded,
          title: 'No saved albums',
          subtitle: 'Tap the heart on an album to save it.',
          actionLabel: 'Find albums',
          onAction: context.openSearch,
        ),
      );
    }
    return SliverList.builder(
      itemCount: albums.length,
      itemBuilder: (context, i) {
        final album = albums[i];
        return _LibraryRow(
          index: i,
          leading: Artwork(
            url: album.imageUrl,
            size: 48,
            icon: Icons.album_rounded,
          ),
          title: album.title,
          subtitle: [
            album.artist,
            album.year,
          ].where((s) => s.isNotEmpty).join(' · '),
          onTap: () => context.openAlbum(album.id),
        );
      },
    );
  }
}

String songCount(int n) => n == 1 ? '1 song' : '$n songs';

enum _PlaylistAction { play, rename, delete }

/// Play, rename or delete one of the user's playlists.
Future<void> showPlaylistMenu(
  BuildContext context,
  UserPlaylist playlist,
) async {
  final library = context.read<LibraryController>();
  final player = context.read<PlayerController>();
  final action = await showGlassSheet<_PlaylistAction>(
    context,
    title: playlist.name,
    subtitle: songCount(playlist.tracks.length),
    builder: (sheet) {
      final p = sheet.palette;
      Widget row(IconData icon, String label, _PlaylistAction value) =>
          GlassCard(
            onTap: () => Navigator.pop(sheet, value),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: p.fg),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(label, style: AppText.ui(16, color: p.fg)),
                ),
              ],
            ),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (playlist.tracks.isNotEmpty)
            row(Icons.play_arrow_rounded, 'Play', _PlaylistAction.play),
          row(Icons.edit_outlined, 'Rename', _PlaylistAction.rename),
          row(
            Icons.delete_outline_rounded,
            'Delete playlist',
            _PlaylistAction.delete,
          ),
        ],
      );
    },
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case _PlaylistAction.play:
      player.playTracks(playlist.tracks);
    case _PlaylistAction.rename:
      await showCreatePlaylistDialog(context, renaming: playlist);
    case _PlaylistAction.delete:
      final confirmed = await showGlassSheet<bool>(
        context,
        title: 'Delete ${playlist.name}?',
        subtitle: 'The songs stay in the catalog.',
        builder: (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            FilledButton(
              onPressed: () => Navigator.pop(sheet, true),
              child: const Text('Delete playlist'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheet, false),
              child: const Text('Keep it'),
            ),
          ],
        ),
      );
      if (confirmed == true) library.deletePlaylist(playlist.id);
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: GlassCard(
      radius: 24,
      child: MessageView(
        icon: icon,
        title: title,
        subtitle: subtitle,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    ),
  );
}

class _LibraryRow extends StatelessWidget {
  const _LibraryRow({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onLongPress,
    this.trailing,
    this.index = 0,
  });

  /// Position in the list, for the staggered entrance.
  final int index;
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Entrance(
      index: index,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: GlassCard(
          onTap: onTap,
          onLongPress: onLongPress,
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            children: [
              ExcludeSemantics(child: leading),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.ui(
                        16,
                        weight: FontWeight.w600,
                        color: p.fg,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(14, color: p.muted),
                      ),
                  ],
                ),
              ),
              trailing ?? const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// The phone's own audio files, as a sliver.
class _OnThisPhone extends StatefulWidget {
  const _OnThisPhone();

  @override
  State<_OnThisPhone> createState() => _OnThisPhoneState();
}

class _OnThisPhoneState extends State<_OnThisPhone> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Picks up access the listener turned on in the phone settings.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final local = context.read<LocalAudioController>();
        if (!local.hasPermission) local.checkAndLoad();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final local = context.watch<LocalAudioController>();
    final p = context.palette;

    // Only Android has the code that reads audio files.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return const SliverToBoxAdapter(
        child: _EmptyCard(
          icon: Icons.audio_file_outlined,
          title: 'Not available on iPhone',
          subtitle: 'Melofy can play files saved on Android phones.',
        ),
      );
    }

    if (local.isLoading) {
      return const SliverToBoxAdapter(child: LoadingView());
    }

    if (!local.hasPermission) {
      final denied = local.error != null;
      return SliverToBoxAdapter(
        child: _EmptyCard(
          icon: denied ? Icons.info_outline_rounded : Icons.audio_file_outlined,
          title: denied ? 'Access is turned off' : 'On this phone',
          subtitle: denied
              ? 'To see your files, turn on audio access in your phone '
                    'settings: Apps, Melofy, Permissions.'
              : 'Play music files saved on this phone. Melofy needs access '
                    'to your audio files.',
          actionLabel: 'Allow access',
          onAction: local.requestAndLoad,
        ),
      );
    }

    final tracks = local.tracks;
    if (tracks.isEmpty) {
      final failed = local.error != null;
      return SliverToBoxAdapter(
        child: _EmptyCard(
          icon: failed
              ? Icons.error_outline_rounded
              : Icons.audio_file_outlined,
          title: failed ? "Couldn't read your files" : 'No audio files found',
          subtitle: failed
              ? 'Something went wrong while reading this phone.'
              : 'Add music files to this phone, then scan again.',
          actionLabel: failed ? 'Try again' : 'Scan again',
          onAction: local.loadTracks,
        ),
      );
    }

    final player = context.read<PlayerController>();
    return SliverList.builder(
      itemCount: tracks.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    songCount(tracks.length),
                    style: AppText.ui(14, color: p.muted),
                  ),
                ),
                IconBtn(
                  Icons.shuffle_rounded,
                  tooltip: 'Shuffle all',
                  onTap: () => player.shufflePlay(tracks),
                ),
                IconBtn(
                  Icons.refresh_rounded,
                  tooltip: 'Scan again',
                  onTap: local.loadTracks,
                ),
              ],
            ),
          );
        }
        final track = tracks[i - 1];
        return TrackTile(
          track: track,
          onTap: () => player.playTracks(tracks, index: i - 1),
        );
      },
    );
  }
}
