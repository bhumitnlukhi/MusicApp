import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import '../../state/player_controller.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/track_tile.dart';
import 'now_playing_screen.dart';

/// Play queue: the current song, the songs the listener added, then the rest.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final current = player.current;
    final short = MediaQuery.sizeOf(context).height < 500;

    return ThemedScreen(
      child: Builder(
        builder: (context) => Scaffold(
          body: AppBackdrop(
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      short ? 0 : 8,
                      16,
                      short ? 0 : 8,
                    ),
                    child: Row(
                      children: [
                        GlassIconButton(
                          Icons.keyboard_arrow_down_rounded,
                          tooltip: 'Close',
                          onTap: () => Navigator.pop(context),
                        ),
                        const Expanded(
                          child: Center(child: DisplayTitle('Queue', size: 20)),
                        ),
                        const ClearQueueButton(),
                      ],
                    ),
                  ),
                  Expanded(
                    child: current == null
                        ? MessageView(
                            icon: Icons.queue_music_rounded,
                            title: 'Queue is empty',
                            subtitle: 'Play a song to start a queue.',
                            actionLabel: 'Close',
                            onAction: () => Navigator.pop(context),
                          )
                        : QueuePanel(
                            onCurrentTap: () => Navigator.pop(context),
                          ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: current == null
              ? null
              : ColoredBox(
                  color: context.palette.bg,
                  child: SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, short ? 0 : 8),
                      child: GlassCard(
                        radius: 24,
                        padding: EdgeInsets.all(short ? 0 : 4),
                        child: PlayerTransport(playSize: short ? 48 : 56),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Removes every upcoming song. Disabled when there is none.
class ClearQueueButton extends StatelessWidget {
  const ClearQueueButton({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final empty = player.current == null || player.upNext.isEmpty;
    return TextButton(
      onPressed: empty ? null : player.clearUpNext,
      child: const Text('Clear'),
    );
  }
}

/// One place in the queue. The same song can be queued more than once, so
/// rows are told apart by this and never by song id.
class _Entry {
  _Entry(this.track) : key = UniqueKey();

  final Track track;
  final Key key;
}

/// The queue list. Also shown beside the player on tablets.
class QueuePanel extends StatefulWidget {
  const QueuePanel({super.key, this.onCurrentTap});

  final VoidCallback? onCurrentTap;

  @override
  State<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends State<QueuePanel> {
  /// Mirrors [PlayerController.queue], one entry per position.
  List<_Entry> _entries = [];

  void _sync(List<Track> queue) {
    final old = Map<Track, List<_Entry>>.identity();
    for (final entry in _entries) {
      (old[entry.track] ??= []).add(entry);
    }
    _entries = [
      for (final track in queue)
        (old[track]?.isNotEmpty ?? false)
            ? old[track]!.removeAt(0)
            : _Entry(track),
    ];
  }

  void _remove(_Entry entry) {
    final player = context.read<PlayerController>();
    final index = _entries.indexOf(entry);
    if (index < 0) return;
    if (index <= (player.currentIndex ?? -1)) {
      // It started playing while being swiped away: show it again.
      setState(() => _entries[index] = _Entry(entry.track));
      return;
    }
    setState(() => _entries.removeAt(index));
    player.removeAt(index);
    showSnack(
      context,
      'Removed ${entry.track.title}',
      onUndo: () => player.restoreAt(index, entry.track),
    );
  }

  void _reorder(List<Object> items, int from, int to) {
    final moved = items[from];
    if (moved is! _Entry) return;
    final player = context.read<PlayerController>();
    final reordered = List.of(items)
      ..removeAt(from)
      ..insert(to, moved);
    final target =
        player.currentIndex! +
        1 +
        reordered.take(to).whereType<_Entry>().length;
    final at = _entries.indexOf(moved);
    if (at < 0 || at == target) return;
    setState(() {
      _entries.removeAt(at);
      _entries.insert(target, moved);
    });
    player.move(at, target);
  }

  /// How many of the upcoming songs sit before the last one the listener
  /// added. Play order is kept, so a song dragged up there counts too.
  int _userCount(List<_Entry> upcoming, List<Track> added) {
    final left = <String, int>{};
    for (final track in added) {
      left[track.id] = (left[track.id] ?? 0) + 1;
    }
    var count = 0;
    for (var i = 0; i < upcoming.length; i++) {
      final id = upcoming[i].track.id;
      if ((left[id] ?? 0) > 0) {
        left[id] = left[id]! - 1;
        count = i + 1;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final player = context.watch<PlayerController>();
    final recommendations = context.watch<RecommendationController?>();
    final current = player.current;
    if (current == null) {
      return const MessageView(
        icon: Icons.queue_music_rounded,
        title: 'Queue is empty',
      );
    }
    _sync(player.queue);

    final session = player.session;
    final upcoming = _entries.sublist(player.currentIndex! + 1);
    final userCount = _userCount(upcoming, session?.userQueue ?? const []);
    final later = upcoming.sublist(userCount);
    final radioIds = {
      for (final track in session?.radioTail ?? const <Track>[]) track.id,
    };
    final hasRadio = later.any((e) => radioIds.contains(e.track.id));
    final autoplay = recommendations?.autoplay ?? true;

    final items = <Object>[
      if (userCount > 0) 'Next in queue',
      ...upcoming.take(userCount),
      if (later.isNotEmpty) 'Coming up',
      ...later,
    ];

    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: AppText.ui(16, weight: FontWeight.w700, color: p.muted),
        ),
      ),
    );

    final autoplaySwitch = recommendations == null
        ? null
        : MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hasRadio && session != null
                          ? 'Autoplay, similar to ${session.anchor.title}'
                          : 'Autoplay similar songs',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.ui(14, color: p.muted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: autoplay,
                    onChanged: recommendations.setAutoplay,
                  ),
                ],
              ),
            ),
          );

    return ReorderableListView.builder(
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, _, _) =>
          Material(type: MaterialType.transparency, child: child),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title('Now playing'),
          _QueueRow(track: current, current: true, onTap: widget.onCurrentTap),
          if (upcoming.isEmpty)
            const MessageView(
              icon: Icons.playlist_add_rounded,
              title: 'Nothing up next',
              subtitle: 'Use "Add to queue" from any song\'s menu.',
            ),
        ],
      ),
      // Lets the listener turn autoplay back on once its songs are gone.
      footer: !autoplay && !hasRadio ? autoplaySwitch : null,
      itemCount: items.length,
      onReorderItem: (from, to) => _reorder(items, from, to),
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is! _Entry) {
          final text = item as String;
          return Column(
            key: ValueKey(text),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title(text),
              if (text == 'Coming up' && hasRadio) ?autoplaySwitch,
            ],
          );
        }
        return Dismissible(
          key: item.key,
          direction: DismissDirection.endToStart,
          onDismissed: (_) => _remove(item),
          background: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 32),
              child: Icon(Icons.delete_outline_rounded, color: p.error),
            ),
          ),
          child: _QueueRow(
            track: item.track,
            dragIndex: i,
            onTap: () => player.jumpTo(_entries.indexOf(item)),
            onRemove: () => _remove(item),
          ),
        );
      },
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.track,
    required this.onTap,
    this.current = false,
    this.dragIndex,
    this.onRemove,
  });

  final Track track;
  final VoidCallback? onTap;
  final bool current;
  final int? dragIndex;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final index = dragIndex;
    // With large text on a narrow phone the title needs the cover's room.
    final artwork =
        MediaQuery.textScalerOf(context).scale(1) < 1.5 ||
        MediaQuery.sizeOf(context).width >= 360;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Semantics(
        selected: current,
        child: GlassCard(
          selected: current,
          onTap: onTap,
          onLongPress: () => showTrackActions(context, track),
          padding: EdgeInsets.fromLTRB(index == null ? 8 : 0, 8, 0, 8),
          child: Row(
            children: [
              if (index != null)
                ReorderableDragStartListener(
                  index: index,
                  child: Semantics(
                    label: 'Drag to reorder',
                    child: SizedBox.square(
                      dimension: 48,
                      child: Icon(
                        Icons.drag_handle_rounded,
                        color: p.muted,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              if (artwork) ...[
                ExcludeSemantics(
                  child: Artwork(url: track.imageUrl, size: 48, radius: 10),
                ),
                const SizedBox(width: 10),
              ] else if (index == null)
                const SizedBox(width: 8),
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
                        color: current ? p.accentText : p.fg,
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
              if (current)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    color: p.accentText,
                    semanticLabel: 'Now playing',
                  ),
                ),
              if (onRemove != null)
                IconBtn(
                  Icons.close_rounded,
                  tooltip: 'Remove from queue',
                  color: p.muted,
                  onTap: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
