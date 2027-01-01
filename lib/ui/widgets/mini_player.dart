import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../../state/sleep_timer_controller.dart';
import '../navigation.dart';
import 'common.dart';
import 'glass.dart';
import 'motion.dart';

/// Compact "now playing" bar, floating above the navigation bar and on detail
/// screens. Tap or swipe up to open the player, swipe sideways to skip. It
/// keeps an 8 px gap below itself.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final track = context.select<PlayerController, Track?>((c) => c.current);

    // Grows in from nothing when the first song starts.
    return AnimatedSize(
      duration: Motion.slow,
      curve: Motion.decelerate,
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      child: track == null
          ? const SizedBox(width: double.infinity)
          : _MiniPlayerBar(track: track),
    );
  }
}

class _MiniPlayerBar extends StatefulWidget {
  const _MiniPlayerBar({required this.track});

  final Track track;

  @override
  State<_MiniPlayerBar> createState() => _MiniPlayerBarState();
}

class _MiniPlayerBarState extends State<_MiniPlayerBar>
    with SingleTickerProviderStateMixin {
  /// Horizontal drag offset in pixels (springs back to 0).
  late final _drag = AnimationController.unbounded(vsync: this);

  void _onDragEnd(DragEndDetails d) {
    final player = context.read<PlayerController>();
    final v = d.primaryVelocity ?? 0;
    final dx = _drag.value;
    if (dx < -70 || v < -600) {
      player.next();
    } else if (dx > 70 || v > 600) {
      player.previous();
    }
    _drag.animateTo(0, duration: Motion.medium, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final player = context.watch<PlayerController>();
    final track = widget.track;
    final liked = context.select<LibraryController, bool>(
      (l) => l.isLiked(track.id),
    );
    final sleeping = context.watch<SleepTimerController?>()?.isActive ?? false;
    final subtitle = player.isBuffering
        ? 'Loading song…'
        : track.id.startsWith('local_')
        ? '${track.artist} · On this phone'
        : track.artist;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: GestureDetector(
        onTap: context.openNowPlaying,
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -200) context.openNowPlaying();
        },
        onHorizontalDragUpdate: (d) => _drag.value += d.delta.dx,
        onHorizontalDragEnd: _onDragEnd,
        child: AnimatedBuilder(
          animation: _drag,
          builder: (context, child) {
            final dx = _drag.value;
            return Transform(
              alignment: Alignment.center,
              transform: Motion.perspective()
                ..translateByDouble(dx * 0.6, 0, 0, 1)
                ..rotateY(-dx / 900),
              child: child,
            );
          },
          child: GlassBar(
            radius: 22,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 5),
                  child: Row(
                    children: [
                      Hero(
                        tag: 'artwork',
                        child: _FlipSwitcher(
                          id: track.id,
                          child: Artwork(
                            url: track.imageUrl,
                            size: 48,
                            radius: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Motion.medium,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(
                                begin: const Offset(0, 0.4),
                                end: Offset.zero,
                              ).animate(a),
                              child: child,
                            ),
                          ),
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          child: Column(
                            key: ValueKey(track.id),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.ui(
                                  15,
                                  weight: FontWeight.w600,
                                  color: p.fg,
                                ),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.ui(13, color: p.muted),
                                    ),
                                  ),
                                  if (sleeping) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.bedtime_rounded,
                                      size: 14,
                                      color: p.accentText,
                                      semanticLabel: 'Sleep timer on',
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      HeartButton(
                        liked: liked,
                        size: 22,
                        onTap: () =>
                            context.read<LibraryController>().toggleLike(track),
                      ),
                      _PlayButton(player: player),
                    ],
                  ),
                ),
                // Position ticks repaint just this line, not the screen.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                  child: RepaintBoundary(child: _ProgressLine(player: player)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pause while playing, a filled play button while paused, and a ring around
/// it while the song loads.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final playing = player.isPlaying;
    final buffering = player.isBuffering;
    final filled = !playing && !buffering;
    return Stack(
      alignment: Alignment.center,
      children: [
        IconButton(
          onPressed: player.togglePlay,
          tooltip: playing ? 'Pause' : 'Play',
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            backgroundColor: filled ? p.accent : null,
          ),
          icon: ExcludeSemantics(
            child: PlayPauseIcon(
              playing: playing,
              size: 26,
              color: filled ? p.onAccent : p.fg,
            ),
          ),
        ),
        if (buffering)
          const IgnorePointer(
            child: SizedBox.square(
              dimension: 40,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Loading song',
              ),
            ),
          ),
      ],
    );
  }
}

/// Thin progress line in the ribbon colors.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 3,
        child: StreamBuilder<Duration>(
          stream: player.positionStream,
          builder: (context, snap) {
            final total = player.duration.inMilliseconds;
            final pos = snap.data?.inMilliseconds ?? 0;
            final f = total == 0 ? 0.0 : (pos / total).clamp(0.0, 1.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: p.fg.withValues(alpha: 0.16)),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: f,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: AppColors.ribbon),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Flips its child around the Y axis like a card whenever [id] changes.
class _FlipSwitcher extends StatelessWidget {
  const _FlipSwitcher({required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.slow,
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, a) => AnimatedBuilder(
      animation: a,
      child: child,
      builder: (context, child) {
        final incoming = child?.key == ValueKey(id);
        // Only the second half of each side is visible: the old cover turns
        // away, then the new one turns in.
        final turn = (1 - a.value) * (incoming ? -1 : 1) * 3.1416;
        return Opacity(
          opacity: a.value < 0.5 ? 0 : 1,
          child: Transform(
            alignment: Alignment.center,
            transform: Motion.perspective()..rotateY(turn),
            child: child,
          ),
        );
      },
    ),
    child: KeyedSubtree(key: ValueKey(id), child: child),
  );
}
