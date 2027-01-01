import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/backup_service.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';

const _email = 'bestminders@gmail.com';

/// The policy text. Keep it in step with privacy-policy.html and
/// docs/privacy-policy.html, and with what the code really does.
const _sections = <({String title, List<String> text})>[
  (
    title: 'What stays on your phone',
    text: [
      'Liked songs, playlists, saved albums, followed artists, recently '
          'played and recent searches.',
      'Listening history used for suggestions, taste quiz answers, hidden '
          'artists and songs, your settings, and saved lyrics and cover art.',
      'Melofy has no accounts and does not upload this library to a server '
          'of its own. If Android backup is on for your phone, Android may '
          'include app data in your backup.',
    ],
  ),
  (
    title: 'Usage and crash data',
    text: [
      'The Android app uses two Google Firebase services. Google processes '
          'this data.',
      'Firebase Analytics records how the app is used, such as first open '
          'and sessions, with your phone model, Android version, app version, '
          'language, a general area estimated from your IP address, and an '
          'app instance ID. It may also collect your Android advertising ID.',
      'Firebase Crashlytics sends crash and error reports: where the app '
          'failed, your phone model and system version, the state of the app '
          'and an installation ID. An error message can include technical '
          'details, such as a web address the app was loading, which may '
          'contain search words.',
      'Melofy does not add your name or email to this data. There is no '
          'switch in the app to turn these two services off.',
    ],
  ),
  (
    title: 'Music, covers and lyrics',
    text: [
      'To search and play music, Melofy contacts an outside music catalog '
          'service. It sends your search words, the languages you listen to, '
          'and song or artist details used to build suggestions and radio. '
          'Audio and cover pictures load from its servers.',
      'Lyrics come from LRCLIB, with lyrics.ovh as a backup. They receive the '
          'song title, artist and length. This includes songs from files on '
          'your phone when lyrics are loaded for them. Words you search may '
          'also be sent to LRCLIB to find songs by their lyrics.',
      'Like any internet service, these receive your IP address and basic '
          'connection details, and their own privacy terms apply. Your audio '
          'files are not uploaded.',
    ],
  ),
  (
    title: 'Location',
    text: [
      'Off unless you turn on "Use my region" in Music languages. Melofy then '
          'reads your approximate location and works out your state on the '
          'phone.',
      'Melofy does not save or send the coordinates. It keeps the state name '
          'and its languages, and sends the language names to the music '
          'service. Analytics separately estimates a general area from your '
          'IP address.',
    ],
  ),
  (
    title: 'Voice (optional)',
    text: [
      'Only on Android, and only if you set it up. The microphone is used '
          'only while the voice sheet is listening.',
      'Your speech is turned into text on your phone. No recording is kept or '
          'sent. The song or artist name Melofy understood goes to the music '
          'catalog as a search, like when you type.',
      'Setting up voice downloads the speech model once from Hugging Face '
          '(huggingface.co and its download servers). Like any internet '
          'service, it receives your IP address and basic connection details.',
      'Melofy also refreshes a list of popular song names about once a week, '
          'a few MB, from the music catalog. Removing voice data deletes it.',
    ],
  ),
  (
    title: 'Permissions',
    text: [
      'Internet and network state: streaming, lyrics, usage and crash data.',
      'Background playback, wake lock and notifications: keep music playing '
          'and show playback controls.',
      'Approximate location: only for "Use my region".',
      'Music and audio files: find and play songs already on your phone.',
      'Microphone: only for voice, asked only after you set it up.',
      'Advertising ID: added by Google\'s analytics library.',
      'Melofy does not ask for the camera or contacts.',
    ],
  ),
  (
    title: 'Your choices',
    text: [
      'In Settings you can turn off personal picks, reset taste and history, '
          'turn off region and clear saved lyrics. You can also remove voice '
          'data there.',
      'Clearing storage in Android settings, or uninstalling, removes the '
          'app data from your phone. A copy in an Android backup can remain '
          'and be restored.',
      'A backup you copy holds your library and recent searches as plain '
          'text. You decide where to paste it.',
      'These steps do not remove data already sent to Google or to the '
          'outside services. Write to us to ask about it.',
    ],
  ),
  (
    title: 'Ads and reviews',
    text: [
      'Melofy shows no ads and has no purchases.',
      'If you rate the app, Google Play shows its own review window and '
          'handles what you write there.',
    ],
  ),
  (
    title: 'Children',
    text: [
      'Melofy is made for a general audience. It does not ask for your name '
          'or age. The usage and crash data above is collected from everyone '
          'who uses the Android app.',
    ],
  ),
  (
    title: 'Copyright',
    text: [
      'Melofy does not own or host the music. Songs and covers come from '
          'outside services.',
      'If you own the rights to something you find in Melofy and want to '
          'report it, send the track and artist details to the email below.',
    ],
  ),
];

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Privacy policy',
      builder: (context) {
        final p = context.palette;
        final body = AppText.ui(16, color: p.muted, height: 1.5);
        Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Semantics(
            header: true,
            child: Text(text, style: AppText.display(18, color: p.fg)),
          ),
        );

        return [
          Text(
            'Effective: January 2027 · Version ${BackupService.version}',
            style: AppText.ui(14, color: p.muted),
          ),
          const SizedBox(height: 12),
          const SettingsNote(
            icon: Icons.shield_outlined,
            title: 'In short',
            text:
                'No account is needed and your library stays on your phone. '
                'To play music and show lyrics, Melofy talks to outside '
                'services. The Android app also sends usage and crash data '
                'to Google Firebase.',
          ),
          for (final (i, section) in _sections.indexed) ...[
            heading('${i + 1}. ${section.title}'),
            for (final paragraph in section.text)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(paragraph, style: body),
              ),
          ],
          heading('${_sections.length + 1}. Contact us'),
          Text('Questions about this policy:', style: body),
          const SizedBox(height: 12),
          SettingsGroup(
            children: [
              SettingsRow(
                title: _email,
                value: 'Tap to copy',
                trailing: Icon(Icons.copy_rounded, color: p.muted),
                onTap: () {
                  Clipboard.setData(const ClipboardData(text: _email));
                  showSnack(context, 'Email copied');
                },
              ),
              SettingsRow(
                title: 'Open Settings',
                value: 'Personal picks, languages and reset',
                onTap: context.openSettings,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _Footer(),
        ];
      },
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => Text(
    '© 2026 Melofy. All rights reserved.',
    textAlign: TextAlign.center,
    style: AppText.ui(13, color: context.palette.muted),
  );
}
