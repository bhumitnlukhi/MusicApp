import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/library_controller.dart';
import '../../state/lyrics_controller.dart';
import '../../state/player_controller.dart';
import '../widgets/common.dart';
import '../widgets/lyrics_offset_dialog.dart';
import '../widgets/motion.dart';

/// Synced lyrics with kinetic focus, word-level karaoke, timing offset,
/// and optional translation / romanization lines.
class LyricsScreen extends StatelessWidget {
  const LyricsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final track = player.current;

    return ThemedScreen(
      dark: false,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          return Scaffold(
            body: SafeArea(
              child: track == null
                  ? const Center(
                      child: MessageView(
                        icon: Icons.lyrics_outlined,
                        title: 'Nothing playing',
                      ),
                    )
                  : Column(
                      children: [
                        _Header(track: track),
                        _Toolbar(),
                        Expanded(child: _LyricsPane(trackId: track.id)),
                        const _BottomControls(),
                      ],
                    ),
            ),
            floatingActionButtonLocation:
                FloatingActionButtonLocation.centerFloat,
            floatingActionButton: track == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: 88),
                    child: _FloatingControls(palette: p),
                  ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final liked = context.select<LibraryController, bool>(
      (l) => l.isLiked(track.id),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
      child: Row(
        children: [
          Artwork(url: track.imageUrl, size: 44, radius: 3),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(14, weight: FontWeight.w600, color: p.fg),
                ),
                Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(11.5, color: p.muted),
                ),
              ],
            ),
          ),
          IconBtn(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            tooltip: liked ? 'Unlike' : 'Like',
            onTap: () => context.read<LibraryController>().toggleLike(track),
          ),
          IconBtn(
            Icons.keyboard_arrow_down_rounded,
            size: 28,
            tooltip: 'Close',
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final source = context.select<LyricsController, LyricsSource?>(
      (c) => c.lyrics?.source,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: p.border),
            bottom: BorderSide(color: p.border),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'LYRICS',
                style: AppText.ui(
                  11,
                  weight: FontWeight.w700,
                  color: p.fg,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            if (source != null && source != LyricsSource.unknown)
              Text(
                _sourceLabel(source),
                style: AppText.ui(10.5, color: p.muted),
              ),
          ],
        ),
      ),
    );
  }

  String _sourceLabel(LyricsSource source) => switch (source) {
        LyricsSource.cache => 'Offline cache',
        LyricsSource.lrclib => 'LRCLIB',
        LyricsSource.lyricsOvh => 'lyrics.ovh',
        LyricsSource.embedded => 'Embedded',
        LyricsSource.unknown => '',
      };
}

class _FloatingControls extends StatelessWidget {
  const _FloatingControls({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsController>();
    final hasTranslation = lyrics.lyrics?.hasTranslation == true;
    final p = palette;

    return Material(
      color: p.surface.withValues(alpha: 0.96),
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ChipBtn(
              icon: Icons.timer_outlined,
              label: lyrics.offsetLabel,
              tooltip: 'Adjust timing',
              onTap: () => showLyricsOffsetDialog(context),
            ),
            if (hasTranslation)
              _ChipBtn(
                icon: lyrics.showTranslation
                    ? Icons.translate_rounded
                    : Icons.translate_outlined,
                label: lyrics.showTranslation ? 'ON' : 'OFF',
                tooltip: 'Translation / romanization',
                active: lyrics.showTranslation,
                onTap: lyrics.toggleTranslation,
              ),
            _ChipBtn(
              icon: Icons.refresh_rounded,
              tooltip: 'Reload lyrics',
              onTap: lyrics.reload,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipBtn extends StatelessWidget {
  const _ChipBtn({
    required this.icon,
    required this.onTap,
    this.label,
    this.tooltip,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? label;
  final String? tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Tooltip(
        message: tooltip ?? '',
        child: Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 10 : 12),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: active ? p.accent.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: active ? p.accentText : p.fg),
              if (label != null) ...[
                const SizedBox(width: 6),
                Text(
                  label!,
                  style: AppText.ui(
                    11,
                    weight: FontWeight.w700,
                    color: active ? p.accentText : p.fg,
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

class _LyricsPane extends StatelessWidget {
  const _LyricsPane({required this.trackId});

  final String trackId;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<LyricsController>();
    if (ctrl.loading && ctrl.lyrics == null) {
      return const LoadingView();
    }
    if (ctrl.error != null && ctrl.lyrics == null) {
      return MessageView(
        icon: Icons.wifi_off_rounded,
        title: "Couldn't load lyrics",
        subtitle: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: ctrl.reload,
      );
    }
    final lyrics = ctrl.lyrics;
    if (lyrics == null) {
      return const Center(
        child: MessageView(
          icon: Icons.lyrics_outlined,
          title: 'No lyrics for this song',
          subtitle:
              'Tried LRCLIB and a plain-text fallback. '
              'Not every track has lyrics yet.',
        ),
      );
    }
    return _LyricsBody(
      key: ValueKey('$trackId-${ctrl.offsetMs}'),
      lyrics: lyrics,
      showTranslation: ctrl.showTranslation,
    );
  }
}

class _LyricsBody extends StatefulWidget {
  const _LyricsBody({
    super.key,
    required this.lyrics,
    required this.showTranslation,
  });

  final Lyrics lyrics;
  final bool showTranslation;

  @override
  State<_LyricsBody> createState() => _LyricsBodyState();
}

class _LyricsBodyState extends State<_LyricsBody> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  int _active = -1;
  int _activeWord = -1;

  late final Stream<({int line, int word})> _activeStream = context
      .read<PlayerController>()
      .positionStream
      .map(_activeAt)
      .distinct();

  GlobalKey _keyFor(int i) => _lineKeys.putIfAbsent(i, GlobalKey.new);

  ({int line, int word}) _activeAt(Duration position) {
    final lines = widget.lyrics.lines;
    if (lines.isEmpty || !widget.lyrics.isSynced) {
      return (line: -1, word: -1);
    }
    if (lines.first.time == null || lines.first.time! > position) {
      return (line: -1, word: -1);
    }
    int low = 0, high = lines.length - 1, line = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final time = lines[mid].time;
      if (time != null && time <= position) {
        line = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    var word = -1;
    if (line >= 0 && lines[line].hasWords) {
      final words = lines[line].words;
      for (var i = 0; i < words.length; i++) {
        if (words[i].time <= position) word = i;
      }
    }
    return (line: line, word: word);
  }

  void _follow(int index) {
    if (index == _active || index < 0) return;
    _active = index;
    final key = _lineKeys[index];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (_scrollController.hasClients) {
      final targetOffset = (index * 52.0).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final player = context.read<PlayerController>();
    final lines = widget.lyrics.lines;

    if (!widget.lyrics.isSynced) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 140),
        itemCount: lines.length,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(lines[i].text, style: AppText.mono(13.5, color: p.fg)),
              if (widget.showTranslation &&
                  lines[i].translation != null &&
                  lines[i].translation!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    lines[i].translation!,
                    style: AppText.ui(12, color: p.muted),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return StreamBuilder<({int line, int word})>(
      stream: _activeStream,
      initialData: _activeAt(player.position),
      builder: (context, snap) {
        final active = snap.data?.line ?? -1;
        final activeWord = snap.data?.word ?? -1;
        _activeWord = activeWord;
        _follow(active);
        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final isActive = i == active;
            final line = lines[i];
            final distance = active < 0 ? 2 : (i - active).abs();
            final opacity = isActive
                ? 1.0
                : distance == 0
                    ? 1.0
                    : distance == 1
                        ? 0.55
                        : distance == 2
                            ? 0.35
                            : 0.22;

            return RepaintBoundary(
              key: _keyFor(i),
              child: GestureDetector(
                onTap: () {
                  final t = line.time;
                  if (t != null) player.seek(t);
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: EdgeInsets.fromLTRB(isActive ? 12 : 0, 6, 8, 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                      left: BorderSide(
                        color: isActive ? p.accent : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    boxShadow: isActive
                        ? [
                            BoxShadow(
                              color: p.accent.withValues(alpha: 0.18),
                              blurRadius: 18,
                              spreadRadius: -4,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: AnimatedScale(
                    scale: isActive ? 1.05 : 1,
                    alignment: Alignment.centerLeft,
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isActive && line.hasWords)
                          _WordLine(
                            words: line.words,
                            activeWord: _activeWord,
                            accent: p.accent,
                            fg: p.fg,
                            muted: p.muted,
                          )
                        else
                          AnimatedDefaultTextStyle(
                            duration: Motion.medium,
                            style: AppText.mono(
                              13.5,
                              color: (isActive ? p.fg : p.muted)
                                  .withValues(alpha: opacity),
                              weight:
                                  isActive ? FontWeight.w700 : FontWeight.w400,
                            ),
                            child: Text(
                              line.text.isEmpty ? '♪' : line.text,
                            ),
                          ),
                        if (widget.showTranslation &&
                            line.translation != null &&
                            line.translation!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              line.translation!,
                              style: AppText.ui(
                                12,
                                color: p.muted.withValues(
                                  alpha: isActive ? 0.9 : opacity * 0.85,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _WordLine extends StatelessWidget {
  const _WordLine({
    required this.words,
    required this.activeWord,
    required this.accent,
    required this.fg,
    required this.muted,
  });

  final List<LyricWord> words;
  final int activeWord;
  final Color accent;
  final Color fg;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 5,
      runSpacing: 4,
      children: [
        for (var i = 0; i < words.length; i++)
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 160),
            style: AppText.mono(
              13.5,
              color: i <= activeWord ? fg : muted.withValues(alpha: 0.45),
              weight: i == activeWord ? FontWeight.w800 : FontWeight.w500,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: i == activeWord ? accent : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(words[i].text),
            ),
          ),
      ],
    );
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final player = context.watch<PlayerController>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        children: [
          RepaintBoundary(
            child: StreamBuilder<Duration>(
              stream: player.positionStream,
              builder: (context, snap) {
                final pos = snap.data ?? player.position;
                final total = player.duration;
                final max = total.inMilliseconds.toDouble();
                return Column(
                  children: [
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        activeTrackColor: p.accent,
                        inactiveTrackColor: p.border,
                        thumbColor: p.accent,
                        overlayShape: SliderComponentShape.noOverlay,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                      ),
                      child: Slider(
                        value: max == 0
                            ? 0
                            : pos.inMilliseconds.clamp(0, max).toDouble(),
                        max: max == 0 ? 1 : max,
                        onChanged: max == 0
                            ? null
                            : (v) => player.seek(
                                  Duration(milliseconds: v.round()),
                                ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          formatDuration(pos),
                          style: AppText.ui(11, color: p.muted),
                        ),
                        const Spacer(),
                        Text(
                          formatDuration(total),
                          style: AppText.ui(11, color: p.muted),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          RoundPlayButton(
            size: 56,
            playing: player.isPlaying,
            onTap: player.togglePlay,
          ),
        ],
      ),
    );
  }
}
