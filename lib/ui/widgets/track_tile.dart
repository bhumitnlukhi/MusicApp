import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import '../../recommendation/similarity.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import 'common.dart';
import 'explainability_bottom_sheet.dart';
import 'glass.dart';
import 'motion.dart';

/// A song row on glass: optional number, cover, title, artist and a menu.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.number,
    this.showArtwork = true,
    this.showDuration = false,
    this.subtitle,
    this.tag,
    this.onRemove,
    this.trailing,
  });

  final Track track;
  final VoidCallback onTap;

  /// Leading index, shown as given.
  final String? number;
  final bool showArtwork;

  /// Left out at large text sizes, where the title needs the room.
  final bool showDuration;

  /// Overrides the default subtitle (artist name).
  final String? subtitle;

  /// Optional algorithm explainability tag or match score (e.g. "98% Match").
  final String? tag;

  /// Adds "Remove from this playlist" to the menu.
  final VoidCallback? onRemove;

  /// Replaces the menu button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isCurrent = context.select<PlayerController, bool>(
      (c) => c.current?.id == track.id,
    );
    final playing = context.select<PlayerController, bool>(
      (c) => c.isPlaying && c.current?.id == track.id,
    );
    final duration =
        showDuration &&
        track.duration > Duration.zero &&
        MediaQuery.textScalerOf(context).scale(10) <= 13;
    final bars = EqualizerBars(
      playing: playing,
      size: 16,
      color: showArtwork ? Colors.white : p.accentText,
    );

    void menu() => showTrackActions(context, track, onRemove: onRemove);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Semantics(
        selected: isCurrent,
        child: GlassCard(
          selected: isCurrent,
          onTap: onTap,
          onLongPress: menu,
          padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                if (number != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 32),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: isCurrent && !showArtwork
                          ? bars
                          : Text(
                              number!,
                              textAlign: TextAlign.center,
                              style: AppText.ui(14, color: p.muted),
                            ),
                    ),
                  ),
                if (showArtwork) ...[
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Artwork(url: track.imageUrl, size: 48, radius: 12),
                      if (isCurrent)
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: bars,
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                ] else if (number == null) ...[
                  const SizedBox(width: 4),
                  if (isCurrent) ...[bars, const SizedBox(width: 8)],
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(
                          16,
                          weight: FontWeight.w600,
                          color: isCurrent ? p.accentText : p.fg,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle ?? track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(14, color: p.muted),
                      ),
                      if (tag != null && tag!.isNotEmpty)
                        Text(
                          tag!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.ui(
                            13,
                            weight: FontWeight.w600,
                            color: p.accentText,
                          ),
                        ),
                    ],
                  ),
                ),
                if (duration) ...[
                  const SizedBox(width: 8),
                  Text(
                    formatDuration(track.duration),
                    style: AppText.ui(13, color: p.muted),
                  ),
                ],
                trailing ??
                    IconBtn(
                      Icons.more_vert_rounded,
                      tooltip: 'More',
                      color: p.muted,
                      onTap: menu,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet of actions for a song.
Future<void> showTrackActions(
  BuildContext context,
  Track track, {
  VoidCallback? onRemove,
}) {
  final player = context.read<PlayerController>();
  final library = context.read<LibraryController>();
  // Screen context stays valid for snackbars/navigation after the sheet pops.
  final screen = context;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.sheetColor(context.palette),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheet) {
      final p = sheet.palette;
      final liked = library.isLiked(track.id);

      Widget action(
        IconData icon,
        String label,
        VoidCallback onTap, {
        Color? iconColor,
      }) => InkWell(
        onTap: () {
          Navigator.pop(sheet);
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 22, color: iconColor ?? p.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(label, style: AppText.ui(15, color: p.fg)),
                ),
              ],
            ),
          ),
        ),
      );

      Widget group(List<Widget> rows) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: GlassCard(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) Divider(color: p.glassBorder),
                  row,
                ],
              ],
            ),
          ),
        ),
      );

      return SafeArea(
        top: false,
        child: FitScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Artwork(url: track.imageUrl, size: 48, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            track.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.display(17, color: p.fg),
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
                  const SizedBox(width: 8),
                  GlassIconButton(
                    Icons.close_rounded,
                    tooltip: 'Close',
                    onTap: () => Navigator.pop(sheet),
                  ),
                ],
              ),
              group([
                action(Icons.playlist_play_rounded, 'Play next', () {
                  player.playNext(track);
                  showSnack(screen, 'Playing next');
                }),
                action(Icons.queue_music_rounded, 'Add to queue', () {
                  player.addToQueue(track);
                  showSnack(screen, 'Added to queue');
                }),
                action(
                  liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  liked ? 'Remove from liked songs' : 'Like',
                  () => library.toggleLike(track),
                  iconColor: p.accentText,
                ),
                action(
                  Icons.playlist_add_rounded,
                  'Add to playlist',
                  () => showAddToPlaylist(screen, track),
                ),
                if (onRemove != null)
                  action(
                    Icons.remove_circle_outline_rounded,
                    'Remove from this playlist',
                    onRemove,
                  ),
              ]),
              if (track.artistId != null || track.albumId.isNotEmpty)
                group([
                  if (track.artistId != null)
                    action(
                      Icons.person_outline_rounded,
                      'Go to artist',
                      () => screen.openArtist(track.artistId!),
                    ),
                  if (track.albumId.isNotEmpty)
                    action(
                      Icons.album_outlined,
                      'Go to album',
                      () => screen.openAlbum(track.albumId),
                    ),
                ]),
              group([
                action(
                  Icons.help_outline_rounded,
                  'Why this song?',
                  () => showWhyThisSong(screen, track),
                ),
                action(Icons.do_not_disturb_on_outlined, 'Less like this', () {
                  screen.read<RecommendationController>().lessLikeThis(track);
                  showSnack(screen, 'Got it, less like this');
                }),
                action(Icons.thumb_down_alt_outlined, 'Not interested', () {
                  final rec = screen.read<RecommendationController>();
                  // Undo must not lift a block that was there before.
                  final blocked = rec.blockedTracks.contains(track.id);
                  rec.markNotInterested(track);
                  showSnack(
                    screen,
                    "We won't recommend this song",
                    onUndo: blocked ? null : () => rec.unblockTrack(track.id),
                  );
                }),
                action(Icons.block_rounded, "Don't play this artist", () {
                  final rec = screen.read<RecommendationController>();
                  final artist = ContentSimilarity.primaryArtist(track);
                  final blocked = rec.blockedArtists.contains(artist);
                  rec.hideArtist(track);
                  showSnack(
                    screen,
                    'Artist hidden from recommendations',
                    onUndo: blocked || artist.isEmpty
                        ? null
                        : () => rec.unblockArtist(artist),
                  );
                }),
              ]),
            ],
          ),
        ),
      );
    },
  );
}

/// Sheet of playlists. A check mark shows which ones hold the song; tapping a
/// row adds or removes it.
Future<void> showAddToPlaylist(BuildContext context, Track track) {
  final screen = context;

  void add(LibraryController library, String playlistId) {
    if (!library.addToPlaylist(playlistId, track)) return;
    screen.read<RecommendationController>().noteSaved(track);
  }

  return showGlassSheet<void>(
    context,
    title: 'Add to playlist',
    subtitle: '${track.title} · ${track.artist}',
    builder: (sheet) {
      final p = sheet.palette;
      final library = sheet.watch<LibraryController>();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PlaylistRow(
            leading: SizedBox.square(
              dimension: 48,
              child: Icon(Icons.add_rounded, color: p.accentText),
            ),
            title: 'New playlist',
            onTap: () async {
              final created = await showCreatePlaylistDialog(sheet);
              if (created != null) add(library, created.id);
            },
          ),
          for (final playlist in library.playlists)
            Builder(
              builder: (_) {
                final added = playlist.tracks.any((t) => t.id == track.id);
                final count = playlist.tracks.length;
                return Semantics(
                  checked: added,
                  child: _PlaylistRow(
                    leading: Artwork(
                      url: playlist.tracks.firstOrNull?.imageUrl ?? '',
                      size: 48,
                      radius: 12,
                      icon: Icons.queue_music_rounded,
                    ),
                    title: playlist.name,
                    subtitle: count == 1 ? '1 song' : '$count songs',
                    trailing: Icon(
                      added
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: added ? p.accentText : p.muted,
                    ),
                    onTap: () => added
                        ? library.removeFromPlaylist(playlist.id, track.id)
                        : add(library, playlist.id),
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.pop(sheet),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: AppText.ui(14, color: p.muted)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Asks for a name and creates or renames the playlist. Returns null if
/// cancelled.
Future<UserPlaylist?> showCreatePlaylistDialog(
  BuildContext context, {
  UserPlaylist? renaming,
}) async {
  final library = context.read<LibraryController>();
  final name = await showGlassSheet<String>(
    context,
    title: renaming == null ? 'New playlist' : 'Rename playlist',
    builder: (_) => _PlaylistNameForm(initialName: renaming?.name),
  );
  if (name == null) return null;
  if (renaming != null) {
    library.renamePlaylist(renaming.id, name);
    return library.playlist(renaming.id);
  }
  return library.createPlaylist(name);
}

/// Owns its [TextEditingController] so it's disposed only after the sheet's
/// closing animation, while the field is still being rebuilt.
class _PlaylistNameForm extends StatefulWidget {
  const _PlaylistNameForm({this.initialName});

  final String? initialName;

  @override
  State<_PlaylistNameForm> createState() => _PlaylistNameFormState();
}

class _PlaylistNameFormState extends State<_PlaylistNameForm> {
  late final _controller = TextEditingController(text: widget.initialName);
  String? _error;

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Enter a playlist name');
    } else {
      Navigator.pop(context, text);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cancel = OutlinedButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Cancel'),
    );
    final confirm = FilledButton(
      onPressed: _submit,
      child: Text(widget.initialName == null ? 'Create' : 'Save'),
    );
    // Side by side buttons would break words at large text sizes.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Playlist name', style: AppText.ui(14, color: p.muted)),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          style: AppText.ui(16, color: p.fg),
          decoration: InputDecoration(
            hintText: 'Enter a name',
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        if (stacked) ...[
          confirm,
          const SizedBox(height: 8),
          cancel,
        ] else
          Row(
            children: [
              Expanded(child: cancel),
              const SizedBox(width: 8),
              Expanded(child: confirm),
            ],
          ),
      ],
    );
  }
}
