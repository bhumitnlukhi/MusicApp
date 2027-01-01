import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../voice/speech_engine.dart';
import '../../voice/voice_controller.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'voice_examples.dart';
import 'voice_ribbon.dart';

/// "about 45 MB", or nothing when the size is not known.
String voiceDownloadSize(int bytes) =>
    bytes <= 0 ? '' : 'about ${(bytes / 1000000).round()} MB';

/// The state in a word, and the close button, on top of every voice sheet.
class VoiceSheetHeader extends StatelessWidget {
  const VoiceSheetHeader(
    this.status, {
    super.key,
    required this.onClose,
    this.announce,
  });

  final String status;
  final VoidCallback onClose;

  /// What a screen reader says when the state changes.
  final String? announce;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: announce ?? status,
              excludeSemantics: true,
              child: Text(
                status,
                style: AppText.ui(15, weight: FontWeight.w600, color: p.muted),
              ),
            ),
          ),
          IconBtn(Icons.close_rounded, tooltip: 'Close', onTap: onClose),
        ],
      ),
    );
  }
}

/// Everything before the first request: what voice does, the download, and
/// what can go wrong.
class VoiceSetup extends StatelessWidget {
  const VoiceSetup({super.key, required this.voice, required this.onClose});

  final VoiceController voice;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final progress = voice.installProgress;
    final error = voice.installError;
    final status = voice.engineStatus;

    Widget title(String text) =>
        Text(text, style: AppText.display(26, color: p.fg));
    Widget body(String text) =>
        Text(text, style: AppText.ui(15, color: p.muted));
    Widget column(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    Widget filled(String label, VoidCallback onTap) => FilledButton(
      onPressed: onTap,
      child: Text(label, textAlign: TextAlign.center),
    );
    Widget plain(String label, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      child: Text(label, textAlign: TextAlign.center),
    );

    if (progress != null) {
      final value = progress.clamp(0.0, 1.0);
      final percent = (value * 100).floor();
      return column([
        VoiceSheetHeader('Setting up voice', onClose: onClose),
        title('Getting voice ready'),
        const SizedBox(height: 16),
        Semantics(
          label: 'Voice setup',
          value: '$percent percent',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 8,
              backgroundColor: p.border,
              color: p.accent,
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Text('$percent%', style: AppText.ui(15, color: p.fg)),
        ),
        const SizedBox(height: 8),
        body('You can close this and keep using Melofy.'),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: voice.cancelInstall,
          child: const Text('Cancel download', textAlign: TextAlign.center),
        ),
      ]);
    }

    // The engine did not answer on this phone, now or at an earlier try.
    if (status == SpeechEngineStatus.failedSelfTest ||
        error == SpeechSetupFailure.selfTest) {
      return column([
        VoiceSheetHeader(
          'Not available',
          onClose: onClose,
          announce: 'Voice is not available on this phone',
        ),
        const VoiceRibbon(mode: VoiceRibbonMode.still, height: 40),
        const SizedBox(height: 8),
        title('Voice won\'t run on this phone'),
        const SizedBox(height: 8),
        body(
          'The voice engine gave no answer on this phone. Everything else in '
          'Melofy works as before.',
        ),
        const SizedBox(height: 16),
        filled('Test again', voice.install),
        const SizedBox(height: 4),
        plain('Close', onClose),
      ]);
    }

    if (status == null) {
      return column([
        VoiceSheetHeader('Checking voice', onClose: onClose),
        const LoadingView(height: 96),
      ]);
    }

    if (error != null) {
      final (heading, text) = switch (error) {
        SpeechSetupFailure.noInternet => (
          'No internet',
          'The download needs the internet. Check your connection and try '
              'again.',
        ),
        SpeechSetupFailure.noSpace => (
          'Not enough space',
          'Free some space on your phone and try again.',
        ),
        SpeechSetupFailure.damagedDownload => (
          'The download was damaged',
          'The file did not arrive complete. Try the download again.',
        ),
        // Handled above.
        SpeechSetupFailure.selfTest => ('', ''),
      };
      return column([
        VoiceSheetHeader(
          'Setup stopped',
          onClose: onClose,
          announce: 'Setup stopped. $heading. $text',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Icon(Icons.error_outline_rounded, size: 32, color: p.error),
        ),
        const SizedBox(height: 8),
        title(heading),
        const SizedBox(height: 8),
        body(text),
        const SizedBox(height: 16),
        filled('Try again', voice.install),
        const SizedBox(height: 4),
        plain('Not now', onClose),
      ]);
    }

    final size = voiceDownloadSize(voice.downloadBytes);
    return Entrance(
      child: column([
        VoiceSheetHeader('Voice', onClose: onClose),
        title('Hands full? Just say it.'),
        const SizedBox(height: 8),
        body(
          'Tap the microphone and say what you want, like '
          '"${voiceTryExamples[0]}" or "${voiceTryExamples[1]}".',
        ),
        const SizedBox(height: 16),
        const _Point(
          Icons.mic_none_rounded,
          'Only when you ask',
          'The microphone is on only while the voice sheet is listening.',
        ),
        const _Point(
          Icons.smartphone_rounded,
          'Your voice stays on your phone',
          'No recordings, no upload. Song searches go to the music catalog, '
              'like when you type.',
        ),
        _Point(
          Icons.download_rounded,
          size.isEmpty ? 'One-time download' : 'One-time download, $size',
          'Wi-Fi recommended. Melofy also refreshes a list of popular song '
              'names about once a week, a few MB.',
        ),
        const SizedBox(height: 4),
        filled('Set up voice', voice.install),
        const SizedBox(height: 4),
        plain('Not now', onClose),
      ]),
    );
  }
}

/// Shown when the setup has just finished.
class VoiceReady extends StatelessWidget {
  const VoiceReady({super.key, required this.onStart, required this.onClose});

  final VoidCallback onStart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VoiceSheetHeader('Ready', onClose: onClose, announce: 'Voice is ready'),
        Align(
          alignment: Alignment.centerLeft,
          child: Icon(
            Icons.check_circle_outline_rounded,
            size: 32,
            color: p.ok,
          ),
        ),
        const SizedBox(height: 8),
        Text('Voice is ready', style: AppText.display(26, color: p.fg)),
        const SizedBox(height: 8),
        Text(
          'Your phone may ask to use the microphone. Allow it to talk to '
          'Melofy.',
          style: AppText.ui(15, color: p.muted),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onStart,
          child: const Text('Start talking', textAlign: TextAlign.center),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: onClose,
          child: const Text('Later', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// One fact on the setup screen: icon, heading, explanation.
class _Point extends StatelessWidget {
  const _Point(this.icon, this.title, this.text);

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: p.accentText),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.ui(15, weight: FontWeight.w600, color: p.fg),
                ),
                Text(text, style: AppText.ui(14, color: p.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
