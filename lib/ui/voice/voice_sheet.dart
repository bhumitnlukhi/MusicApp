import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../state/player_controller.dart';
import '../../voice/speech_engine.dart';
import '../../voice/voice_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'voice_button.dart';
import 'voice_examples.dart';
import 'voice_help_screen.dart';
import 'voice_navigation.dart';
import 'voice_ribbon.dart';
import 'voice_setup.dart';

/// Opens the voice sheet: setup the first time, then one spoken request.
/// With [setupOnly] nothing is heard until the listener asks for it.
/// Closing the sheet in any way frees the microphone.
Future<void> openVoice(BuildContext context, {bool setupOnly = false}) {
  final voice = context.read<VoiceController>();
  // Keeps the theme of the screen that opened the sheet.
  final theme = Theme.of(context);
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.sheetColor(context.palette),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => Theme(
      data: theme,
      child: _VoiceSheet(voice: voice, setupOnly: setupOnly),
    ),
  ).whenComplete(voice.close);
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet({required this.voice, required this.setupOnly});

  final VoiceController voice;
  final bool setupOnly;

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  /// Start listening as soon as the engine is known to be ready. Not after a
  /// setup: a long download must not end with a microphone opening by itself.
  late bool _autoStart = !widget.setupOnly;

  /// A request is running or has run in this sheet.
  bool _active = false;

  /// What was on screen last, kept while the sheet slides away.
  Widget? _last;

  VoiceController get voice => widget.voice;

  @override
  void initState() {
    super.initState();
    voice.addListener(_onChange);
    voice.destination.addListener(_onDestination);
    // start() notifies listeners, which is not allowed during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onChange());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    voice.screenReader = MediaQuery.accessibleNavigationOf(context);
  }

  @override
  void dispose() {
    voice.removeListener(_onChange);
    voice.destination.removeListener(_onDestination);
    super.dispose();
  }

  bool get _isOpen => ModalRoute.of(context)?.isCurrent ?? false;

  /// A request ran here and the controller went back to rest. Without a ready
  /// engine the sheet stays, to show the setup instead.
  bool get _finished =>
      _active &&
      voice.phase == VoicePhase.idle &&
      voice.engineStatus == SpeechEngineStatus.ready &&
      voice.installProgress == null;

  void _onChange() {
    if (!mounted || !_isOpen) return;
    final status = voice.engineStatus;
    if (status == SpeechEngineStatus.notInstalled ||
        status == SpeechEngineStatus.failedSelfTest) {
      _autoStart = false;
    }
    if (voice.phase != VoicePhase.idle) {
      _active = true;
      _autoStart = false;
    } else if (_autoStart && status == SpeechEngineStatus.ready) {
      _autoStart = false;
      voice.start();
    } else if (_finished) {
      // The request ended by itself. Wait a frame: a destination may follow.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isOpen && _finished) _close();
      });
      WidgetsBinding.instance.scheduleFrame();
      // The sheet keeps its last picture while it slides away.
      return;
    }
    setState(() {});
  }

  void _onDestination() {
    final destination = voice.destination.value;
    if (destination == null || !mounted || !_isOpen) return;
    voice.destination.value = null;
    final navigator = Navigator.of(context)..pop();
    goToVoiceDestination(navigator.context, destination);
  }

  void _close() => Navigator.of(context).pop();

  void _typeIt() {
    final navigator = Navigator.of(context)..pop();
    navigator.context.openSearch();
  }

  void _showHelp() {
    final navigator = Navigator.of(context)..pop();
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const VoiceHelpScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Closing makes the controller idle. Do not redraw on the way out.
    if (_last != null && (!_isOpen || _finished)) {
      return _last!;
    }
    final short = MediaQuery.sizeOf(context).height < 500;
    // With no time to run, AnimatedSize would redo layout during layout.
    final content = Motion.reduced(context)
        ? _content(short)
        : AnimatedSize(
            duration: Motion.medium,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _content(short),
          );
    return _last = SafeArea(
      top: false,
      child: FitScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: content,
      ),
    );
  }

  Widget _content(bool short) {
    final status = voice.engineStatus;
    if (voice.phase == VoicePhase.idle &&
        (status != SpeechEngineStatus.ready || voice.installProgress != null)) {
      return VoiceSetup(voice: voice, onClose: _close);
    }
    return switch (voice.phase) {
      // Right after a setup there is nothing to show yet.
      VoicePhase.idle when !_autoStart => VoiceReady(
        onStart: voice.start,
        onClose: _close,
      ),
      // Listening for "the first one" keeps the songs on screen.
      VoicePhase.preparing ||
      VoicePhase.listening ||
      VoicePhase.hearing when voice.choices.isNotEmpty => _choosing(),
      VoicePhase.idle ||
      VoicePhase.preparing ||
      VoicePhase.listening ||
      VoicePhase.hearing ||
      VoicePhase.finding ||
      VoicePhase.done => _wave(short),
      VoicePhase.choosing => _choosing(),
      VoicePhase.notUnderstood => _notUnderstood(),
      VoicePhase.offline => _problem(
        status: 'No internet',
        icon: Icons.wifi_off_rounded,
        title: 'Can\'t reach the music',
        text: _or(
          voice.message,
          'Finding songs needs the internet. Check your connection and try '
          'again.',
        ),
        action: 'Say it again',
        onAction: voice.start,
        other: 'Close',
        onOther: _close,
      ),
      VoicePhase.microphoneBlocked => _problem(
        status: 'Microphone is off',
        icon: Icons.mic_off_rounded,
        title: 'Melofy can\'t hear you',
        text:
            'Microphone access is off for Melofy. Open phone settings, tap '
            'Permissions, then allow Microphone.',
        action: 'Open phone settings',
        onAction: voice.openMicrophoneSettings,
        other: 'Try again',
        onOther: voice.start,
        last: 'Keep using touch',
        onLast: _close,
      ),
      VoicePhase.microphoneBusy => _problem(
        status: 'Microphone is busy',
        icon: Icons.mic_off_rounded,
        title: 'The microphone is busy',
        text: 'Another app or a call is using it. Try again after your call.',
        action: 'Try again',
        onAction: voice.start,
        other: 'Close',
        onOther: _close,
      ),
      VoicePhase.failed => _problem(
        status: 'Something went wrong',
        icon: Icons.error_outline_rounded,
        title: 'Voice stopped working',
        text: _or(
          voice.message,
          'Melofy could not listen this time. Try again.',
        ),
        action: 'Try again',
        onAction: voice.start,
        other: 'Type it',
        onOther: _typeIt,
      ),
    };
  }

  static String _or(String text, String fallback) =>
      text.isEmpty ? fallback : text;

  Widget _title(String text) =>
      Text(text, style: AppText.display(26, color: context.palette.fg));

  /// Listening, hearing, finding and done: one layout, so the ribbon moves
  /// from one state to the next instead of being replaced.
  Widget _wave(bool short) {
    final p = context.palette;
    final player = context.read<PlayerController>();
    final phase = voice.phase;
    final done = phase == VoicePhase.done;
    final track = voice.track;
    final heard = voice.heard;
    final status = switch (phase) {
      VoicePhase.listening => 'Listening',
      VoicePhase.hearing => 'Hearing you',
      VoicePhase.finding => 'Finding it',
      VoicePhase.done => 'Done',
      _ => 'Getting ready',
    };

    final Widget title = switch (phase) {
      VoicePhase.done when track != null => _Song(
        track: track,
        message: voice.message,
      ),
      VoicePhase.done => _title(_or(voice.message, 'Done')),
      VoicePhase.hearing when heard.isNotEmpty => _heard(heard),
      VoicePhase.finding => _title(_or(heard, 'One moment')),
      VoicePhase.idle => _title('One moment'),
      _ => _title('What do you want to hear?'),
    };

    final hint = switch (phase) {
      VoicePhase.listening =>
        'Try saying "${voiceTryExamples[0]}" or "${voiceTryExamples[1]}"',
      VoicePhase.hearing => 'Stops by itself when you finish',
      _ => null,
    };
    final softer =
        (phase == VoicePhase.listening || phase == VoicePhase.hearing) &&
        player.isPlaying;
    final current = done && track != null && player.current?.id == track.id;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VoiceSheetHeader(
          status,
          onClose: _close,
          announce: done ? '$status. ${voice.message}' : status,
        ),
        title,
        Padding(
          padding: EdgeInsets.symmetric(vertical: short ? 4 : 8),
          child: StreamBuilder<Duration>(
            stream: current ? player.positionStream : null,
            builder: (context, snap) {
              final length = current ? player.duration.inMilliseconds : 0;
              return VoiceRibbon(
                mode: switch (phase) {
                  VoicePhase.hearing => VoiceRibbonMode.hearing,
                  VoicePhase.finding => VoiceRibbonMode.finding,
                  VoicePhase.done => VoiceRibbonMode.done,
                  _ => VoiceRibbonMode.listening,
                },
                level: voice.level,
                progress: length > 0
                    ? (snap.data ?? player.position).inMilliseconds / length
                    : null,
                height: short
                    ? 48
                    : done
                    ? 40
                    : 96,
              );
            },
          ),
        ),
        if (done)
          Row(
            children: [
              Expanded(
                child: track != null
                    ? OutlinedButton(
                        onPressed: voice.reject,
                        child: const Text(
                          'Not this one',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : Text(
                        'Tap the microphone to say more',
                        style: AppText.ui(14, color: p.muted),
                      ),
              ),
              const SizedBox(width: 12),
              VoiceButton(onTap: voice.start),
            ],
          ),
        if (hint != null) Text(hint, style: AppText.ui(15, color: p.muted)),
        if (softer)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(Icons.volume_down_rounded, size: 20, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Music is softer while you talk',
                    style: AppText.ui(14, color: p.muted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The last word can still change, so it is drawn quieter.
  Widget _heard(String heard) {
    final p = context.palette;
    final text = heard.trimRight();
    final cut = text.lastIndexOf(' ');
    return Text.rich(
      TextSpan(
        children: [
          if (cut >= 0) TextSpan(text: text.substring(0, cut + 1)),
          TextSpan(
            text: text.substring(cut + 1),
            style: TextStyle(color: p.muted),
          ),
        ],
      ),
      style: AppText.display(26, color: p.fg),
    );
  }

  Widget _choosing() {
    final p = context.palette;
    final songs = voice.choices;
    final listening = voice.phase != VoicePhase.choosing;
    final opening = voice.phase == VoicePhase.preparing;
    final single = songs.length == 1;
    final found = single ? 'I found 1 song' : 'I found ${songs.length} songs';
    final question = single ? 'Did you mean this?' : 'Which one?';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VoiceSheetHeader(
          opening
              ? 'Getting ready'
              : listening
              ? 'Listening'
              : found,
          onClose: _close,
        ),
        _title(listening ? question : _or(voice.message, question)),
        const SizedBox(height: 8),
        for (final (i, track) in songs.indexed)
          _Choice(
            number: i + 1,
            track: track,
            onTap: () => voice.choose(track),
          ),
        const SizedBox(height: 12),
        if (listening)
          VoiceRibbon(
            mode: voice.phase == VoicePhase.hearing
                ? VoiceRibbonMode.hearing
                : VoiceRibbonMode.listening,
            level: voice.level,
            height: 48,
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  single
                      ? 'Tap it, or tap the microphone and say "yes"'
                      : 'Tap one, or tap the microphone and say "the first one"',
                  style: AppText.ui(14, color: p.muted),
                ),
              ),
              const SizedBox(width: 12),
              VoiceButton(onTap: voice.start),
            ],
          ),
      ],
    );
  }

  Widget _notUnderstood() {
    final p = context.palette;
    final heard = voice.heard.trim();
    final again = FilledButton(
      onPressed: voice.start,
      child: const Text('Say it again', textAlign: TextAlign.center),
    );
    final type = OutlinedButton(
      onPressed: _typeIt,
      child: const Text('Type it', textAlign: TextAlign.center),
    );
    final text = heard.isEmpty
        ? 'Move closer or try a quieter place.'
        : _or(
            voice.message,
            'Say it again a little slower, or search by typing.',
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VoiceSheetHeader(
          'Didn\'t catch that',
          onClose: _close,
          announce: 'Didn\'t catch that. $text',
        ),
        if (heard.isNotEmpty) ...[
          Text('I heard', style: AppText.ui(14, color: p.muted)),
          _title('"$heard"'),
        ] else
          _title('I did not hear anything'),
        const SizedBox(height: 8),
        Text(text, style: AppText.ui(15, color: p.fg)),
        const SizedBox(height: 16),
        // Side by side only where both labels fit on one line.
        LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth >= 320 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 20
              ? Row(
                  children: [
                    Expanded(child: again),
                    const SizedBox(width: 12),
                    Expanded(child: type),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [again, type],
                ),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _showHelp,
          child: const Text(
            'See what you can say',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _problem({
    required String status,
    required IconData icon,
    required String title,
    required String text,
    required String action,
    required VoidCallback onAction,
    required String other,
    required VoidCallback onOther,
    String? last,
    VoidCallback? onLast,
  }) {
    final p = context.palette;
    // On its side the phone needs the room for the buttons.
    final short = MediaQuery.sizeOf(context).height < 500;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VoiceSheetHeader(status, onClose: _close, announce: '$status. $text'),
        if (!short) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Icon(icon, size: 32, color: p.error),
          ),
          const SizedBox(height: 8),
        ],
        _title(title),
        const SizedBox(height: 8),
        Text(text, style: AppText.ui(15, color: p.muted)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onAction,
          child: Text(action, textAlign: TextAlign.center),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: onOther,
          child: Text(other, textAlign: TextAlign.center),
        ),
        if (last != null)
          TextButton(
            onPressed: onLast,
            child: Text(last, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

/// The song that was started.
class _Song extends StatelessWidget {
  const _Song({required this.track, required this.message});

  final Track track;
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Artwork(url: track.imageUrl, size: 64, radius: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.isEmpty ? track.title : message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppText.display(20, color: p.fg),
              ),
              Text(
                track.artist,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.ui(15, color: p.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One of several matching songs.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.number,
    required this.track,
    required this.onTap,
  });

  final int number;
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 24),
                  child: Text(
                    '$number',
                    style: AppText.display(16, color: p.muted),
                  ),
                ),
                const SizedBox(width: 8),
                Artwork(url: track.imageUrl, size: 48),
                const SizedBox(width: 12),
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
                          color: p.fg,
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
                Icon(Icons.play_arrow_rounded, color: p.fg, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
