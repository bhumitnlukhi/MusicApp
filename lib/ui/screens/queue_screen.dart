import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import '../../state/player_controller.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';

/// Play queue (dark): now playing + multi-lane queue (Your Queue & Radio Tail).
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final recController = context.watch<RecommendationController?>();
    final current = player.current;
    final upNext = player.upNext;
    final session = player.session;

    final userIds = {
      for (final track in session?.userQueue ?? const <Track>[]) track.id,
    };
    final radioIds = {
      for (final track in session?.radioTail ?? const <Track>[]) track.id,
    };
    final userQueue = [
      for (final track in upNext)
        if (userIds.contains(track.id)) track,
    ];
    final radioTail = [
      for (final track in upNext)
        if (radioIds.contains(track.id)) track,
    ];
    final listQueue = [
      for (final track in upNext)
        if (!userIds.contains(track.id) && !radioIds.contains(track.id)) track,
    ];

    return ThemedScreen(
      dark: true,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          Widget label(String text, {Widget? trailing}) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    style: AppText.ui(12, weight: FontWeight.w600, color: p.fg),
                  ),
                ),
                ?trailing,
              ],
            ),
          );

          return Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                MoodBackdrop(
                  imageUrl: current?.imageUrl,
                  animate: player.isPlaying,
                  intensity: 0.8,
                ),
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            IconBtn(
                              Icons.keyboard_arrow_down_rounded,
                              size: 28,
                              tooltip: 'Close',
                              onTap: () => Navigator.pop(context),
                            ),
                            Expanded(
                              child: Text(
                                'QUEUE',
                                textAlign: TextAlign.center,
                                style: AppText.ui(
                                  11,
                                  weight: FontWeight.w600,
                                  color: p.fg,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 40),
                          ],
                        ),
                      ),
                      Divider(color: p.border),
                      if (current == null)
                        const Expanded(
                          child: Center(
                            child: MessageView(
                              icon: Icons.queue_music_rounded,
                              title: 'Queue is empty',
                            ),
                          ),
                        )
                      else ...[
                        label('Now Playing'),
                        TrackTile(
                          track: current,
                          onTap: () => Navigator.pop(context),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Divider(color: p.border),
                        ),
                        Expanded(
                          child: upNext.isEmpty
                              ? MessageView(
                                  icon: Icons.playlist_add_rounded,
                                  title: 'Nothing up next',
                                  subtitle:
                                      'Use "Add to queue" from any song\'s menu.',
                                )
                              : ListView(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  children: [
                                    if (userQueue.isNotEmpty) ...[
                                      label('Your Queue'),
                                      for (final track in userQueue)
                                        Dismissible(
                                          key: ObjectKey(track),
                                          direction: DismissDirection.endToStart,
                                          onDismissed: (_) =>
                                              player.removeAt(
                                                _queueIndexOf(player, track),
                                              ),
                                          child: TrackTile(
                                            track: track,
                                            onTap: () => player.jumpTo(
                                              _queueIndexOf(player, track),
                                            ),
                                          ),
                                        ),
                                      Padding(
                                        padding:
                                            const EdgeInsets.symmetric(horizontal: 20),
                                        child: Divider(color: p.border),
                                      ),
                                    ],
                                    if (radioTail.isNotEmpty) ...[
                                      label(
                                        'Radio from ${session?.anchor.title ?? current.title}',
                                        trailing: Row(
                                          children: [
                                            Text(
                                              'Autoplay',
                                              style: AppText.ui(11,
                                                  color: p.muted),
                                            ),
                                            const SizedBox(width: 6),
                                            Switch(
                                              value: recController?.autoplay ?? true,
                                              activeThumbColor: p.accent,
                                              onChanged: (val) =>
                                                  recController?.setAutoplay(val),
                                            ),
                                          ],
                                        ),
                                      ),
                                      for (final track in radioTail)
                                        Dismissible(
                                          key: ObjectKey(track),
                                          direction: DismissDirection.endToStart,
                                          onDismissed: (_) => player.removeAt(
                                            _queueIndexOf(player, track),
                                          ),
                                          child: TrackTile(
                                            track: track,
                                            onTap: () => player.jumpTo(
                                              _queueIndexOf(player, track),
                                            ),
                                          ),
                                        ),
                                    ],
                                    if (listQueue.isNotEmpty) ...[
                                      label('Next in Queue'),
                                      for (final track in listQueue)
                                        Dismissible(
                                          key: ObjectKey(track),
                                          direction: DismissDirection.endToStart,
                                          onDismissed: (_) => player.removeAt(
                                            _queueIndexOf(player, track),
                                          ),
                                          child: TrackTile(
                                            track: track,
                                            onTap: () => player.jumpTo(
                                              _queueIndexOf(player, track),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ],
                                ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: p.border)),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              _BarAction(
                                icon: Icons.clear_all_rounded,
                                label: 'Clear',
                                onTap: upNext.isEmpty
                                    ? null
                                    : player.clearUpNext,
                              ),
                              _BarAction(
                                icon: Icons.shuffle_rounded,
                                label: 'Shuffle',
                                active: player.shuffleEnabled,
                                onTap: player.toggleShuffle,
                              ),
                              _BarAction(
                                icon: player.loopMode == LoopMode.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                label: 'Repeat',
                                active: player.loopMode != LoopMode.off,
                                onTap: player.cycleRepeat,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

int _queueIndexOf(PlayerController player, Track track) {
  return player.queue.indexWhere((queued) => queued.id == track.id);
}

class _BarAction extends StatelessWidget {
  const _BarAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = onTap == null ? p.border : (active ? p.accent : p.fg);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 4),
              Text(label, style: AppText.ui(10.5, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
