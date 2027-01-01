import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/equalizer_controller.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../../state/sleep_timer_controller.dart';
import '../navigation.dart';
import '../voice/voice_button.dart';
import '../widgets/audio_spectrum_visualizer.dart';
import '../widgets/common.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/explainability_bottom_sheet.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/playback_speed_sheet.dart';
import '../widgets/ribbon.dart';
import '../widgets/sleep_timer_dialog.dart';
import '../widgets/track_tile.dart';
import 'queue_screen.dart';

/// Full-screen player over the song's colors. Drag down anywhere to close.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  SheetPageRoute<dynamic>? get _sheet {
    final route = ModalRoute.of(context);
    return route is SheetPageRoute ? route : null;
  }

  /// Drag moves the route itself, so the close animation and the finger are
  /// the same motion. A second transform on top of the route made the sheet
  /// jump when the system back button or the chevron finished the pop.
  void _onDragUpdate(DragUpdateDetails d) {
    final height = MediaQuery.sizeOf(context).height;
    if (height <= 0) return;
    _sheet?.dragBy(d.delta.dy / height);
  }

  void _onDragEnd(DragEndDetails d) {
    final height = MediaQuery.sizeOf(context).height;
    final velocity = height <= 0 ? 0.0 : (d.primaryVelocity ?? 0) / height;
    _sheet?.endDrag(velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final track = player.current;

    return ThemedScreen(
      songColors: true,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          if (track == null) {
            // Queue was cleared while this screen was open.
            return Scaffold(
              body: AppBackdrop(
                child: SafeArea(
                  child: MessageView(
                    icon: Icons.music_off_rounded,
                    title: 'Nothing playing',
                    subtitle: 'Pick a song to start listening.',
                    actionLabel: 'Close',
                    onAction: () => Navigator.pop(context),
                  ),
                ),
              ),
            );
          }

          return GestureDetector(
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  MoodBackdrop(
                    imageUrl: track.imageUrl,
                    animate: player.isPlaying,
                  ),
                  // Keeps text readable over any cover.
                  ColoredBox(
                    color: p.bg.withValues(alpha: p.isDark ? 0.5 : 0.62),
                  ),
                  SafeArea(
                    child: _PlayerLayout(player: player, track: track),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Portrait: cover above the controls. Landscape: cover beside them.
/// Tablet: the player with the queue next to it.
class _PlayerLayout extends StatefulWidget {
  const _PlayerLayout({required this.player, required this.track});

  final PlayerController player;
  final Track track;

  @override
  State<_PlayerLayout> createState() => _PlayerLayoutState();
}

class _PlayerLayoutState extends State<_PlayerLayout> {
  bool _showVisualizer = false;

  void _toggleVisualizer() =>
      setState(() => _showVisualizer = !_showVisualizer);

  Future<void> _showOptions() {
    final track = widget.track;
    // The screen stays mounted after the sheet closes.
    VoidCallback open(BuildContext sheet, VoidCallback next) => () {
      Navigator.of(sheet).pop();
      if (mounted) next();
    };

    return showGlassSheet<void>(
      context,
      title: 'Playback options',
      subtitle: '${track.title} · ${track.artist}',
      builder: (sheet) {
        final eq = sheet.watch<EqualizerController>();
        final timer = sheet.watch<SleepTimerController>();
        final player = sheet.watch<PlayerController>();
        final remaining = timer.remaining;
        final rows = [
          if (EqualizerController.isSupported)
            _Option(
              Icons.tune_rounded,
              'Equalizer',
              value: eq.enabled ? eq.preset.label : 'Off',
              onTap: open(sheet, () => EqualizerSheet.show(context)),
            ),
          _Option(
            Icons.bedtime_outlined,
            'Sleep timer',
            value: timer.isEndOfTrack
                ? 'End of song'
                : remaining != null
                ? '${formatDuration(remaining)} left'
                : 'Off',
            onTap: open(sheet, () => SleepTimerDialog.show(context)),
          ),
          _Option(
            Icons.speed_rounded,
            'Speed',
            value: speedLabel(player.speed),
            onTap: open(sheet, () => showPlaybackSpeedSheet(context)),
          ),
          _Option(
            Icons.waves_rounded,
            'Visualizer',
            value: _showVisualizer ? 'On' : 'Off',
            onTap: open(sheet, _toggleVisualizer),
          ),
          _Option(
            Icons.help_outline_rounded,
            'Why this song?',
            onTap: open(sheet, () => showWhyThisSong(context, track)),
          ),
          _Option(
            Icons.playlist_add_rounded,
            'Add to playlist',
            onTap: open(sheet, () => showAddToPlaylist(context, track)),
          ),
          _Option(
            Icons.more_horiz_rounded,
            'More for this song',
            onTap: open(sheet, () => showTrackActions(context, track)),
          ),
        ];
        return GlassCard(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) const Divider(),
                  row,
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final player = widget.player;
    final size = MediaQuery.sizeOf(context);
    // A phone on its side: everything is packed tighter to fit.
    final short = size.width > size.height && size.height < 500;
    final track = widget.track;
    final liked = context.select<LibraryController, bool>(
      (l) => l.isLiked(track.id),
    );
    final (label, from) = track.album.isEmpty
        ? ('Artist', track.artist)
        : ('Album', track.album);

    final topBar = Padding(
      padding: EdgeInsets.fromLTRB(16, short ? 4 : 8, 16, short ? 4 : 8),
      child: Row(
        children: [
          GlassIconButton(
            Icons.keyboard_arrow_down_rounded,
            tooltip: 'Close',
            onTap: () => Navigator.pop(context),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(13, color: p.muted),
                  ),
                  Text(
                    from,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(15, weight: FontWeight.w600, color: p.fg),
                  ),
                ],
              ),
            ),
          ),
          GlassIconButton(
            Icons.more_vert_rounded,
            tooltip: 'More',
            onTap: _showOptions,
          ),
        ],
      ),
    );

    final artwork = _showVisualizer
        ? RibbonVisualizer(playing: player.isPlaying, onTap: _toggleVisualizer)
        : _ArtworkStage(player: player, track: track);

    final titleRow = Row(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.slow,
            switchInCurve: Motion.decelerate,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: GestureDetector(
              key: ValueKey(track.id),
              behavior: HitTestBehavior.opaque,
              onTap: track.artistId == null
                  ? null
                  : () => context.openArtist(track.artistId!),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: short ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.display(short ? 22 : 24, color: p.fg),
                    // Keeps the controls on screen with very large text.
                    textScaler: MediaQuery.textScalerOf(
                      context,
                    ).clamp(maxScaleFactor: 1.4),
                  ),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(16, color: p.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        HeartButton(
          liked: liked,
          size: 28,
          onTap: () => context.read<LibraryController>().toggleLike(track),
        ),
      ],
    );

    final seekBar = RepaintBoundary(
      child: StreamBuilder<Duration>(
        stream: player.positionStream,
        builder: (context, snap) => RibbonSeekBar(
          position: snap.data ?? player.position,
          duration: player.duration,
          onSeek: player.seek,
          playing: player.isPlaying,
        ),
      ),
    );

    final voice = voiceSupported(context);

    Widget pageButton(String label, IconData icon, VoidCallback onTap) =>
        LayoutBuilder(
          builder: (context, box) {
            // Beside the microphone on a narrow phone, the words come first.
            final scale = math.max(
              1.0,
              MediaQuery.textScalerOf(context).scale(16) / 16,
            );
            final tight = voice && box.maxWidth < 132 * scale;
            final text = Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
            return OutlinedButton(
              style: tight
                  ? OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    )
                  : null,
              onPressed: onTap,
              child: tight
                  ? FittedBox(fit: BoxFit.scaleDown, child: text)
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 20),
                        const SizedBox(width: 8),
                        Flexible(child: text),
                      ],
                    ),
            );
          },
        );

    final pages = GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) context.openLyrics();
      },
      child: Row(
        children: [
          Expanded(
            child: pageButton(
              'Lyrics',
              Icons.lyrics_outlined,
              context.openLyrics,
            ),
          ),
          if (voice) ...[
            const SizedBox(width: 8),
            const VoiceButton(),
            const SizedBox(width: 8),
          ] else
            const SizedBox(width: 12),
          Expanded(
            child: pageButton(
              'Queue',
              Icons.queue_music_rounded,
              context.openQueue,
            ),
          ),
        ],
      ),
    );

    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        titleRow,
        SizedBox(height: short ? 0 : 8),
        seekBar,
        SizedBox(height: short ? 0 : 4),
        PlayerTransport(playSize: short ? 56 : 76),
        SizedBox(height: short ? 4 : 12),
        pages,
      ],
    );

    // Cover as large as the height allows, controls below. Scrolls when the
    // screen is too short for both.
    Widget stacked(BuildContext context, BoxConstraints box) {
      final controlsHeight =
          232 + MediaQuery.textScalerOf(context).scale(86).toDouble();
      final side = math.max(
        144.0,
        math.min(box.maxWidth - 48, box.maxHeight - controlsHeight - 16),
      );
      return FitScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              SizedBox.square(dimension: side, child: artwork),
              Padding(
                // The microphone makes the last row a little taller.
                padding: EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: voice && box.maxHeight < 520 ? 4 : 12,
                ),
                child: controls,
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final tablet =
            constraints.maxWidth >= 700 && constraints.maxHeight >= 500;
        final landscape =
            !tablet && constraints.maxWidth > constraints.maxHeight;
        return Column(
          children: [
            topBar,
            Expanded(
              child: tablet
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: LayoutBuilder(builder: stacked)),
                        const Expanded(child: _UpNextCard()),
                      ],
                    )
                  : landscape
                  ? Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                          child: AspectRatio(aspectRatio: 1, child: artwork),
                        ),
                        Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
                              child: controls,
                            ),
                          ),
                        ),
                      ],
                    )
                  : LayoutBuilder(builder: stacked),
            ),
          ],
        );
      },
    );
  }
}

class _Option extends StatelessWidget {
  const _Option(this.icon, this.label, {required this.onTap, this.value});

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 22, color: p.fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(label, style: AppText.ui(16, color: p.fg)),
                      if (value != null)
                        Text(value!, style: AppText.ui(14, color: p.muted)),
                    ],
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

/// The queue beside the player on a tablet.
class _UpNextCard extends StatelessWidget {
  const _UpNextCard();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(0, 8, 16, 16),
    child: GlassCard(
      radius: 24,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(child: DisplayTitle('Up next', size: 18)),
                  ClearQueueButton(),
                ],
              ),
            ),
            Expanded(child: QueuePanel()),
          ],
        ),
      ),
    ),
  );
}

/// The cover in 3D: floats gently while playing, shrinks back when paused,
/// tilts toward your finger, and can be flung sideways like a card to skip.
/// When the song changes it slides in from the side it came from.
class _ArtworkStage extends StatefulWidget {
  const _ArtworkStage({required this.player, required this.track});

  final PlayerController player;
  final Track track;

  @override
  State<_ArtworkStage> createState() => _ArtworkStageState();
}

class _ArtworkStageState extends State<_ArtworkStage>
    with TickerProviderStateMixin {
  /// Horizontal card position as a fraction of the width (0 = centered).
  late final _swipe = AnimationController.unbounded(vsync: this);

  /// Idle float loop while playing.
  late final _float = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  /// How strongly the cover tilts toward [_touch] (0..1).
  late final _press = AnimationController(vsync: this);
  Offset _touch = Offset.zero;

  late String _shownId = widget.track.id;
  int? _lastIndex;

  /// Set while waiting for the player to change song after a fling:
  /// +1 = next (new cover enters from the right), -1 = previous.
  int? _pendingDir;
  Timer? _pendingTimeout;

  late final _merged = Listenable.merge([_swipe, _float, _press]);

  @override
  void initState() {
    super.initState();
    _lastIndex = widget.player.currentIndex;
    widget.player.addListener(_onPlayer);
  }

  void _onPlayer() {
    final player = widget.player;
    final current = player.current;
    if (current == null || current.id == _shownId) {
      _syncFloat();
      return;
    }
    final index = player.currentIndex ?? 0;
    final dir = _pendingDir ?? (index >= (_lastIndex ?? 0) ? 1 : -1);
    _pendingDir = null;
    _pendingTimeout?.cancel();
    _shownId = current.id;
    _lastIndex = index;
    // Start the new cover off to the side, then glide it in.
    _swipe.value = dir * 1.1;
    _swipe.animateTo(
      0,
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
    );
    _syncFloat();
  }

  void _syncFloat() {
    if (!mounted) return;
    final run = widget.player.isPlaying && !Motion.reduced(context);
    if (run && !_float.isAnimating) _float.repeat();
    if (!run && _float.isAnimating) _float.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFloat();
  }

  void _onDragEnd(DragEndDetails d, double width) {
    final x = _swipe.value;
    final v = (d.primaryVelocity ?? 0) / width;
    final dir = (x < -0.28 || v < -1.2)
        ? 1
        : (x > 0.28 || v > 1.2)
        ? -1
        : 0;
    if (dir == 0) {
      _swipe.animateTo(0, duration: Motion.medium, curve: Curves.easeOutCubic);
      return;
    }
    // Fling the card out, then change song; it comes back in via _onPlayer.
    _pendingDir = dir;
    _swipe
        .animateTo(
          -dir * 1.1,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeIn,
        )
        .whenCompleteOrCancel(() {
          if (!mounted) return;
          dir == 1 ? widget.player.next() : widget.player.previous();
          // No song change (end of queue / restart): bounce back.
          _pendingTimeout?.cancel();
          _pendingTimeout = Timer(const Duration(milliseconds: 700), () {
            if (!mounted || _pendingDir == null) return;
            _pendingDir = null;
            _swipe.value = dir * 1.1;
            _swipe.animateTo(
              0,
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
            );
          });
        });
  }

  void _setTouch(Offset local, Size size) {
    _touch = Offset(
      (local.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
      (local.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
    );
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    _pendingTimeout?.cancel();
    _swipe.dispose();
    _float.dispose();
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final playing = widget.player.isPlaying;

    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.max(
          0.0,
          math.min(constraints.maxWidth, constraints.maxHeight),
        );
        final stageSize = Size.square(side);
        return Center(
          child: Listener(
            onPointerDown: (e) {
              _setTouch(e.localPosition, stageSize);
              _press.animateTo(1, duration: Motion.fast, curve: Curves.easeOut);
            },
            onPointerMove: (e) => _setTouch(e.localPosition, stageSize),
            onPointerUp: (_) => _press.animateTo(
              0,
              duration: Motion.medium,
              curve: Curves.easeOutCubic,
            ),
            onPointerCancel: (_) =>
                _press.animateTo(0, duration: Motion.medium),
            child: GestureDetector(
              onHorizontalDragStart: (_) {
                _pendingDir = null;
                _swipe.stop();
              },
              onHorizontalDragUpdate: (d) =>
                  _swipe.value += d.delta.dx / math.max(side, 1),
              onHorizontalDragEnd: (d) => _onDragEnd(d, math.max(side, 1)),
              child: AnimatedScale(
                // Paused covers sit back a little, like Apple Music.
                scale: playing ? 1 : 0.92,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                child: AnimatedBuilder(
                  animation: _merged,
                  builder: (context, child) => _transformed(child!, side),
                  // Cached layer: the float/tilt only moves it, so the
                  // cover and its big glow shadow aren't redrawn each frame.
                  child: RepaintBoundary(
                    child: _Cover(
                      track: widget.track,
                      side: side,
                      glow: p.glow,
                      playing: playing,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _transformed(Widget child, double side) {
    final x = _swipe.value;
    final ax = x.abs().clamp(0.0, 1.2);
    final f = _float.value * 2 * math.pi;
    final press = _press.value;

    final tiltX = math.sin(f) * 0.05 + _touch.dy * 0.22 * press;
    final tiltY = math.cos(f) * 0.07 - _touch.dx * 0.22 * press - x * 0.9;
    final s = 1 - ax * 0.2 - press * 0.03;

    return Opacity(
      opacity: (1.2 - ax).clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.center,
        transform: Motion.perspective()
          ..translateByDouble(x * side * 0.85, math.sin(f * 2) * 4, 0, 1)
          ..rotateX(tiltX)
          ..rotateY(tiltY)
          ..scaleByDouble(s, s, 1, 1),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            // Specular sheen that slides across as the cover turns.
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-1.5 + tiltY * 4, -1 + tiltX * 3),
                        end: Alignment(1.5 + tiltY * 4, 1 + tiltX * 3),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.14),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0.3, 0.5, 0.7],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({
    required this.track,
    required this.side,
    required this.glow,
    required this.playing,
  });

  final Track track;
  final double side;
  final Color glow;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOutCubic,
      width: side,
      height: side,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: glow.withValues(alpha: playing ? 0.45 : 0.2),
            blurRadius: playing ? 60 : 30,
            spreadRadius: -10,
            offset: const Offset(0, 24),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Hero(
        tag: 'artwork',
        child: Artwork(url: track.imageUrl, radius: 24),
      ),
    );
  }
}

/// Shuffle, previous, play, next, repeat. Also used on the queue screen.
class PlayerTransport extends StatelessWidget {
  const PlayerTransport({super.key, this.playSize = 76});

  final double playSize;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final repeat = player.loopMode;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ToggleIcon(
          icon: Icons.shuffle_rounded,
          tooltip: player.shuffleEnabled ? 'Shuffle on' : 'Shuffle off',
          active: player.shuffleEnabled,
          onTap: player.toggleShuffle,
        ),
        GlassIconButton(
          Icons.skip_previous_rounded,
          tooltip: 'Previous',
          onTap: player.previous,
        ),
        _BigPlayButton(player: player, size: playSize),
        GlassIconButton(
          Icons.skip_next_rounded,
          tooltip: 'Next',
          onTap: player.next,
        ),
        _ToggleIcon(
          icon: repeat == LoopMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          tooltip: switch (repeat) {
            LoopMode.off => 'Repeat off',
            LoopMode.all => 'Repeat all songs',
            LoopMode.one => 'Repeat this song',
          },
          active: repeat != LoopMode.off,
          onTap: player.cycleRepeat,
        ),
      ],
    );
  }
}

/// Shuffle / repeat: accent color and a dot when on.
class _ToggleIcon extends StatelessWidget {
  const _ToggleIcon({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IconBtn(
          icon,
          tooltip: tooltip,
          color: active ? p.accentText : p.muted,
          onTap: onTap,
        ),
        if (active)
          Positioned(
            bottom: 4,
            child: IgnorePointer(
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: p.accentText,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BigPlayButton extends StatelessWidget {
  const _BigPlayButton({required this.player, required this.size});

  final PlayerController player;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (!player.isBuffering) {
      return RoundPlayButton(
        size: size,
        playing: player.isPlaying,
        onTap: player.togglePlay,
      );
    }
    return Semantics(
      button: true,
      label: 'Loading',
      child: Pressable(
        onTap: player.togglePlay,
        tilt: 0,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.3),
          decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
          child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onAccent),
        ),
      ),
    );
  }
}
