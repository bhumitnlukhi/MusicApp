import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/backup_service.dart';
import '../../data/models.dart';
import '../../data/search_history_store.dart';
import '../../state/library_controller.dart';
import '../widgets/glass.dart';
import 'settings_screen.dart';

Future<void> openBackupSave(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const BackupSaveScreen()));

Future<void> openBackupRestore(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const BackupRestoreScreen()));

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// Shows what a backup holds, then copies it as text.
class BackupSaveScreen extends StatefulWidget {
  const BackupSaveScreen({super.key});

  @override
  State<BackupSaveScreen> createState() => _BackupSaveScreenState();
}

class _BackupSaveScreenState extends State<BackupSaveScreen> {
  /// Null until the button is pressed.
  bool? _copied;

  Future<void> _copy(BuildContext context) async {
    var ok = true;
    try {
      await Clipboard.setData(
        ClipboardData(text: BackupService.exportBackupJson(context)),
      );
    } catch (e) {
      // Android refuses very large clipboard text.
      debugPrint('Copy backup failed: $e');
      ok = false;
    }
    if (mounted) setState(() => _copied = ok);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Save a backup',
      builder: (context) {
        final p = context.palette;
        final library = context.watch<LibraryController>();
        final searches = context.watch<SearchHistoryStore>().history.length;
        return [
          Text(
            'Copy your backup, then paste it somewhere safe, like a note or '
            'a message to yourself.',
            style: AppText.ui(15, color: p.muted),
          ),
          SettingsGroup(
            title: 'What is included',
            children: [
              _Item('Liked songs', '${library.liked.length}'),
              _Item('Playlists', '${library.playlists.length}'),
              _Item('Saved albums', '${library.savedAlbums.length}'),
              _Item('Followed artists', '${library.followedArtists.length}'),
              _Item('Recently played', '${library.recent.length}'),
              _Item('Recent searches', '$searches'),
              const _Item('Settings', 'Equalizer, sound quality'),
            ],
          ),
          const SizedBox(height: 16),
          const SettingsNote(
            icon: Icons.info_outline_rounded,
            text:
                'Not included: theme, music languages, listening history, '
                'hidden items, lyrics and audio files on your phone.',
          ),
          const SizedBox(height: 16),
          if (_copied != null) ...[
            Semantics(
              liveRegion: true,
              child: _copied!
                  ? SettingsNote(
                      icon: Icons.check_circle_outline_rounded,
                      iconColor: p.ok,
                      title: 'Backup copied',
                      text:
                          'Paste it somewhere safe now. Copying something '
                          'else replaces it.',
                    )
                  : SettingsNote(
                      icon: Icons.error_outline_rounded,
                      iconColor: p.error,
                      title: "Couldn't copy the backup",
                      text:
                          'It may be too large for the clipboard of this '
                          'phone.',
                    ),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton.icon(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy backup'),
          ),
        ];
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.name, this.value);

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(
            name,
            style: AppText.ui(15, weight: FontWeight.w600, color: p.fg),
          ),
          Text(value, style: AppText.ui(14, color: p.muted)),
        ],
      ),
    );
  }
}

/// What restoring a pasted backup would add to this phone.
class _Preview {
  _Preview(this.json, this.savedOn, this.added);

  final String json;
  final DateTime? savedOn;

  /// Lines like "3 liked songs". Empty when the library has it all.
  final List<String> added;

  /// Null when [text] is not a Melofy backup or is damaged.
  static _Preview? read(String text, LibraryController library) {
    try {
      final data = jsonDecode(text);
      if (data is! Map<String, dynamic> ||
          data['version'] is! String ||
          data['likedTracks'] is! List ||
          data['playlists'] is! List) {
        return null;
      }
      List<T> list<T>(String key, T Function(Map<String, dynamic>) fromJson) =>
          [
            for (final item in (data[key] as List?) ?? const [])
              fromJson(item as Map<String, dynamic>),
          ];
      int fresh(Iterable<String> incoming, Iterable<String> have) =>
          incoming.toSet().difference(have.toSet()).length;

      final playlists = list('playlists', UserPlaylist.fromJson);
      var songsIntoPlaylists = 0;
      for (final saved in playlists) {
        final here = library.playlist(saved.id);
        if (here == null) continue;
        songsIntoPlaylists += fresh(
          saved.tracks.map((t) => t.id),
          here.tracks.map((t) => t.id),
        );
      }
      final liked = fresh(
        list('likedTracks', Track.fromJson).map((t) => t.id),
        library.liked.map((t) => t.id),
      );
      final newPlaylists = fresh(
        playlists.map((p) => p.id),
        library.playlists.map((p) => p.id),
      );
      final albums = fresh(
        list('savedAlbums', AlbumSummary.fromJson).map((a) => a.id),
        library.savedAlbums.map((a) => a.id),
      );
      final artists = fresh(
        list('followedArtists', ArtistSummary.fromJson).map((a) => a.id),
        library.followedArtists.map((a) => a.id),
      );
      // Checked here so a damaged list is reported before anything changes.
      list('recentTracks', Track.fromJson);

      return _Preview(text, DateTime.tryParse('${data['exportedAt']}'), [
        if (liked > 0) _count(liked, 'liked song'),
        if (newPlaylists > 0) _count(newPlaylists, 'playlist'),
        if (songsIntoPlaylists > 0)
          '${_count(songsIntoPlaylists, 'song')} in your playlists',
        if (albums > 0) _count(albums, 'saved album'),
        if (artists > 0) _count(artists, 'followed artist'),
      ]);
    } catch (e) {
      debugPrint('Not a backup: $e');
      return null;
    }
  }
}

enum _Step { start, nothingPasted, notBackup, ready, restoring, done, failed }

/// Paste a backup, see what it adds, then restore it.
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  _Step _step = _Step.start;
  _Preview? _preview;

  Future<void> _paste() async {
    final library = context.read<LibraryController>();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    setState(() {
      _preview = text.isEmpty ? null : _Preview.read(text, library);
      _step = text.isEmpty
          ? _Step.nothingPasted
          : _preview == null
          ? _Step.notBackup
          : _Step.ready;
    });
  }

  Future<void> _restore(BuildContext context) async {
    setState(() => _step = _Step.restoring);
    final ok = await BackupService.restoreBackupJson(context, _preview!.json);
    if (mounted) setState(() => _step = ok ? _Step.done : _Step.failed);
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Restore a backup',
      builder: (context) {
        final p = context.palette;
        final preview = _preview;
        final ready = _step == _Step.ready || _step == _Step.restoring;
        final saved = preview?.savedOn;

        Widget state(IconData icon, Color color, String title, String text) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Semantics(
                liveRegion: true,
                child: SettingsNote(
                  icon: icon,
                  iconColor: color,
                  title: title,
                  text: text,
                ),
              ),
            );

        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Copy your backup text first, then paste it here. Nothing '
              'changes until you choose Restore.',
              style: AppText.ui(15, color: p.muted),
            ),
          ),
          if (_step == _Step.nothingPasted)
            state(
              Icons.content_paste_off_rounded,
              p.error,
              'Nothing to paste',
              'Copy your backup text, then try again.',
            ),
          if (_step == _Step.notBackup)
            state(
              Icons.error_outline_rounded,
              p.error,
              'This is not a Melofy backup',
              'Copy the whole backup text, then paste it again.',
            ),
          if (_step == _Step.failed)
            state(
              Icons.error_outline_rounded,
              p.error,
              "Couldn't finish restoring",
              'Some items may be restored. Check your library, then try again.',
            ),
          if (_step == _Step.done)
            state(
              Icons.check_circle_outline_rounded,
              p.ok,
              'Backup restored',
              preview!.added.isEmpty
                  ? 'Your library already had everything in it.'
                  : 'Added:\n${preview.added.join('\n')}',
            ),
          if (ready)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Text(
                      saved == null
                          ? 'Melofy backup'
                          : 'Melofy backup from ${saved.day} '
                                '${_months[saved.month - 1]} ${saved.year}',
                      style: AppText.ui(
                        16,
                        weight: FontWeight.w600,
                        color: p.fg,
                      ),
                    ),
                    Text(
                      preview!.added.isEmpty
                          ? 'Your library already has everything in it.'
                          : 'Will be added:\n${preview.added.join('\n')}',
                      style: AppText.ui(15, color: p.fg),
                    ),
                    Text(
                      'Your equalizer and sound quality change to match the '
                      'backup. Its recent searches are added. Nothing is '
                      'removed from your library.',
                      style: AppText.ui(14, color: p.muted),
                    ),
                    const SizedBox(height: 4),
                    FilledButton(
                      onPressed: _step == _Step.ready
                          ? () => _restore(context)
                          : null,
                      child: Text(
                        _step == _Step.ready ? 'Restore' : 'Restoring...',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Only one filled button at a time.
          if (_step == _Step.done)
            FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Done'),
            )
          else if (ready)
            OutlinedButton.icon(
              onPressed: _step == _Step.ready ? _paste : null,
              icon: const Icon(Icons.content_paste_rounded),
              label: const Text('Paste a different one'),
            )
          else
            FilledButton.icon(
              onPressed: _paste,
              icon: const Icon(Icons.content_paste_rounded),
              label: const Text('Paste backup'),
            ),
        ];
      },
    );
  }
}
