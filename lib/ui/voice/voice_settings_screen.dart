import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../voice/speech_engine.dart';
import '../../voice/voice_controller.dart';
import '../screens/settings_screen.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import 'voice_examples.dart';
import 'voice_help_screen.dart';
import 'voice_setup.dart';
import 'voice_sheet.dart';

/// One line about voice, for Settings and the voice page.
String voiceStateLabel(VoiceController voice) {
  final progress = voice.installProgress;
  if (progress != null) return 'Setting up, ${(progress * 100).floor()}%';
  final size = voiceDownloadSize(voice.downloadBytes);
  return switch (voice.engineStatus) {
    null => 'Checking',
    SpeechEngineStatus.ready =>
      size.isEmpty ? 'On. Installed' : 'On. Installed, $size',
    SpeechEngineStatus.notInstalled =>
      size.isEmpty ? 'Off. Not installed' : 'Off. Not installed, $size',
    SpeechEngineStatus.failedSelfTest => 'Off. Does not run on this phone',
  };
}

void openVoiceHelp(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const VoiceHelpScreen()));

class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Voice',
      builder: (context) {
        final voice = context.watch<VoiceController>();
        final ready =
            voice.engineStatus == SpeechEngineStatus.ready &&
            voice.installProgress == null;
        return [
          SettingsGroup(
            children: [
              SettingsRow(title: 'Voice', value: voiceStateLabel(voice)),
              if (ready)
                SettingsRow(
                  title: 'Remove voice data',
                  value: 'Frees the space. You can set up voice again',
                  color: context.palette.error,
                  chevron: false,
                  onTap: () => _confirmRemove(context, voice),
                )
              else
                SettingsRow(
                  title: 'Set up voice',
                  value: 'One-time download, Wi-Fi recommended',
                  onTap: () => openVoice(context, setupOnly: true),
                ),
              SettingsRow(
                title: 'What you can say',
                value: 'Example requests',
                onTap: () => openVoiceHelp(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SettingsNote(
            icon: Icons.shield_outlined,
            title: 'Your voice stays on your phone',
            text:
                'The microphone is on only while the voice sheet is '
                'listening. No recordings, no upload. Song searches go to the '
                'music catalog, like when you type.',
          ),
          const SizedBox(height: 16),
          Text(
            voiceModelCredit,
            style: AppText.ui(13, color: context.palette.muted),
          ),
        ];
      },
    );
  }

  static void _confirmRemove(BuildContext context, VoiceController voice) {
    showGlassSheet<void>(
      context,
      title: 'Remove voice data?',
      subtitle: 'Voice needs the download again before you can use it.',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          FilledButton(
            onPressed: () async {
              Navigator.of(sheet).pop();
              await voice.uninstall();
              if (context.mounted) showSnack(context, 'Voice data removed');
            },
            child: const Text('Remove', textAlign: TextAlign.center),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(sheet).pop(),
            child: const Text('Keep it', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
