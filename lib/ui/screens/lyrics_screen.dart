import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/library_controller.dart';
import '../../state/lyrics_controller.dart';
import '../../state/player_controller.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/lyrics_offset_dialog.dart';
import '../widgets/motion.dart';
import '../widgets/ribbon.dart';

/// Synced lyrics that follow the song, with translation and timing controls.
class LyricsScreen extends StatefulWidget {
  const LyricsScreen({super.key});

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  bool _timing = false;

  void _toggleTiming() => setState(() => _timing = !_timing);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final track = player.current;

    return ThemedScreen(
      child: Builder(
        builder: (context) => Scaffold(
          body: AppBackdrop(
            child: SafeArea(
              child: track == null
                  ? MessageView(
                      icon: Icons.lyrics_outlined,
                      title: 'Nothing playing',
                      subtitle: 'Play a song to see its lyrics.',
                      actionLabel: 'Close',
                      onAction: () => Navigator.pop(context),
                    )
                  : LayoutBuilder(
                      builder: (context, box) => _layout(box, track),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _layout(BoxConstraints box, Track track) {
    final header = _Header(
      track: track,
      timingOpen: _timing,
      onTiming: _toggleTiming,
    );
    final panel = _timing ? LyricsTimingPanel(onDone: _toggleTiming) : null;
    final lyrics = _LyricsPane(trackId: track.id);
    final controls = _Controls(track: track);

    // Short and wide: controls beside the lyrics, so the lines keep the height.
    if (box.maxWidth > box.maxHeight && box.maxHeight < 600) {
      return Row(
        children: [
          Expanded(child: lyrics),
          SizedBox(
            width: box.maxWidth * 0.46,
            child: SingleChildScrollView(
              child: Column(children: [header, ?panel, controls]),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        header,
        if (panel != null) Flexible(child: SingleChildScrollView(child: panel)),
        Expanded(child: lyrics),
        controls,
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.track,
    required this.timingOpen,
    required this.onTiming,
  });

  final Track track;
  final bool timingOpen;
  final VoidCallback onTiming;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasLyrics = context.select<LyricsController, bool>(
      (c) => c.lyrics?.isSynced ?? false,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          GlassIconButton(
            Icons.keyboard_arrow_down_rounded,
            tooltip: 'Close',
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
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
          if (hasLyrics) ...[
            const SizedBox(width: 8),
            GlassIconButton(
              timingOpen ? Icons.timer_rounded : Icons.timer_outlined,
              tooltip: timingOpen ? 'Hide lyric timing' : 'Adjust lyric timing',
              color: timingOpen ? p.accentText : null,
              onTap: onTiming,
            ),
          ],
          PopupMenuButton<void>(
            tooltip: 'More',
            icon: Icon(Icons.more_vert_rounded, color: p.fg),
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: context.read<LyricsController>().reload,
                child: const Text('Reload lyrics'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final lyrics = context.watch<LyricsController>();
    final liked = context.select<LibraryController, bool>(
      (l) => l.isLiked(track.id),
    );
    final hasTranslation = lyrics.lyrics?.hasTranslation == true;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: GlassCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: StreamBuilder<Duration>(
                stream: player.positionStream,
                // Seeks once, when the finger lifts.
                builder: (context, snap) => RibbonSeekBar(
                  position: snap.data ?? player.position,
                  duration: player.duration,
                  onSeek: player.seek,
                  playing: player.isPlaying,
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (hasTranslation)
                  _TranslationButton(
                    on: lyrics.showTranslation,
                    onTap: lyrics.toggleTranslation,
                  )
                else
                  const SizedBox(width: 48),
                IconBtn(
                  Icons.skip_previous_rounded,
                  size: 30,
                  tooltip: 'Previous',
                  onTap: player.previous,
                ),
                RoundPlayButton(
                  size: 56,
                  playing: player.isPlaying,
                  onTap: player.togglePlay,
                ),
                IconBtn(
                  Icons.skip_next_rounded,
                  size: 30,
                  tooltip: 'Next',
                  onTap: player.next,
                ),
                HeartButton(
                  liked: liked,
                  onTap: () =>
                      context.read<LibraryController>().toggleLike(track),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TranslationButton extends StatelessWidget {
  const _TranslationButton({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IconButton(
      onPressed: onTap,
      tooltip: on ? 'Hide translation' : 'Show translation',
      isSelected: on,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        side: on ? BorderSide(color: p.accentText) : null,
      ),
      icon: Icon(Icons.translate_rounded, color: on ? p.accentText : p.muted),
    );
  }
}

class _LyricsPane extends StatelessWidget {
  const _LyricsPane({required this.trackId});

  final String trackId;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<LyricsController>();
    final lyrics = ctrl.lyrics;

    if (lyrics == null && ctrl.loading) {
      return Semantics(
        label: 'Loading lyrics',
        child: const Center(child: LoadingView()),
      );
    }
    if (lyrics == null && ctrl.error != null) {
      return Center(
        child: MessageView(
          icon: Icons.wifi_off_rounded,
          title: "Couldn't load lyrics",
          subtitle: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: ctrl.reload,
        ),
      );
    }
    if (lyrics == null || lyrics.lines.isEmpty) {
      final instrumental = lyrics?.instrumental ?? false;
      return Center(
        child: MessageView(
          icon: Icons.lyrics_outlined,
          title: instrumental
              ? 'This song has no words'
              : 'No lyrics for this song',
          subtitle: instrumental
              ? 'It is marked as instrumental.'
              : 'We could not find the words yet.',
          actionLabel: instrumental ? null : 'Try again',
          onAction: instrumental ? null : ctrl.reload,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GlassCard(
        radius: 24,
        child: _LyricsBody(
          key: ValueKey(trackId),
          lyrics: lyrics,
          showTranslation: ctrl.showTranslation,
        ),
      ),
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
  final _lineKeys = <int, GlobalKey>{};
  int _followed = -1;

  /// Only ticks when the line or word changes.
  late final Stream<({int line, int word})> _changes = context
      .read<PlayerController>()
      .positionStream
      .map(_activeAt)
      .distinct();

  ({int line, int word}) _activeAt(Duration position) {
    final lines = widget.lyrics.lines;
    var low = 0, high = lines.length - 1, line = -1;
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
    if (line >= 0) {
      final words = lines[line].words;
      for (var i = 0; i < words.length; i++) {
        if (words[i].time <= position) word = i;
      }
    }
    return (line: line, word: word);
  }

  void _follow(int index) {
    if (index == _followed || index < 0) return;
    _followed = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _lineKeys[index]?.currentContext;
      if (!mounted || line == null) return;
      Scrollable.ensureVisible(
        line,
        alignment: 0.4,
        duration: Motion.reduced(context) ? Duration.zero : Motion.slow,
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final lines = widget.lyrics.lines;
    final synced = widget.lyrics.isSynced;

    return StreamBuilder<({int line, int word})>(
      stream: synced ? _changes : null,
      builder: (context, _) {
        final active = synced
            ? _activeAt(player.position)
            : (line: -1, word: -1);
        _follow(active.line);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < lines.length; i++)
                _Line(
                  key: _lineKeys.putIfAbsent(i, GlobalKey.new),
                  line: lines[i],
                  synced: synced,
                  active: i == active.line,
                  activeWord: i == active.line ? active.word : -1,
                  showTranslation: widget.showTranslation,
                  onTap: lines[i].time == null
                      ? null
                      : () => player.seek(lines[i].time!),
                ),
              if (_sourceName(widget.lyrics.source) case final source?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                  child: Text(
                    'Lyrics from $source',
                    style: AppText.ui(13, color: context.palette.muted),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String? _sourceName(LyricsSource source) => switch (source) {
  LyricsSource.cache => 'saved copy',
  LyricsSource.lrclib => 'LRCLIB',
  LyricsSource.lyricsOvh => 'lyrics.ovh',
  LyricsSource.embedded => 'the song file',
  LyricsSource.unknown => null,
};

class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.line,
    required this.synced,
    required this.active,
    required this.activeWord,
    required this.showTranslation,
    required this.onTap,
  });

  final LyricLine line;
  final bool synced;
  final bool active;
  final int activeWord;
  final bool showTranslation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = active
        ? AppText.ui(25, weight: FontWeight.w700, color: p.fg)
        : AppText.ui(
            20,
            weight: synced ? FontWeight.w600 : FontWeight.w400,
            color: synced ? p.muted : p.fg,
          );
    final translation = line.translation;

    final Widget words;
    if (active && line.hasWords) {
      words = Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < line.words.length; i++) ...[
              if (i > 0) const TextSpan(text: ' '),
              TextSpan(
                text: line.words[i].text,
                style: TextStyle(
                  color: i == activeWord
                      ? p.accentText
                      : (i < activeWord ? p.fg : p.muted),
                  decoration: i == activeWord
                      ? TextDecoration.underline
                      : TextDecoration.none,
                  decorationColor: p.accentText,
                ),
              ),
            ],
          ],
        ),
        style: style,
      );
    } else {
      words = Text(line.text.isEmpty ? '♪' : line.text, style: style);
    }

    return Semantics(
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? p.surface : null,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active ? p.glassBorder : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              words,
              if (showTranslation &&
                  translation != null &&
                  translation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    translation,
                    style: AppText.ui(active ? 16 : 15, color: p.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
