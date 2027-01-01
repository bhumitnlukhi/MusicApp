import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../screens/settings_screen.dart';
import 'voice_examples.dart';

/// What you can say, grouped. Every command also has a button in the app.
class VoiceHelpScreen extends StatelessWidget {
  const VoiceHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'What you can say',
      builder: (context) {
        final p = context.palette;
        return [
          Text(
            'Tap the microphone, then say one of these. Use any song or '
            'artist name.',
            style: AppText.ui(15, color: p.muted),
          ),
          for (final (title, phrases) in voiceExamples)
            SettingsGroup(
              title: title,
              children: [
                for (final phrase in phrases)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Text(
                        '"$phrase"',
                        style: AppText.ui(16, color: p.fg),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          Text(
            'Voice never deletes songs or playlists. Do that by hand.',
            style: AppText.ui(14, color: p.muted),
          ),
        ];
      },
    );
  }
}
