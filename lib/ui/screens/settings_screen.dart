import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/backup_service.dart';
import '../../data/lyrics_repository.dart';
import '../../data/music_repository.dart';
import '../../personalization/personalization_controller.dart';
import '../../recommendation/controller.dart';
import '../../state/equalizer_controller.dart';
import '../../state/player_controller.dart';
import '../../state/sleep_timer_controller.dart';
import '../../state/stream_quality_controller.dart';
import '../../state/theme_mode_controller.dart';
import '../../voice/voice_controller.dart';
import '../navigation.dart';
import '../voice/voice_button.dart';
import '../voice/voice_settings_screen.dart';
import '../widgets/common.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/glass.dart';
import '../widgets/playback_speed_sheet.dart';
import '../widgets/sleep_timer_dialog.dart';
import 'backup_screen.dart';

/// Version shown in the app. The number is the one written into backups.
const appVersionLabel = '${BackupService.version} (5)';

/// Frame of every settings page: header, then a quiet scrolling list.
/// [builder] gets a context that has the screen's theme.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.title, required this.builder});

  final String title;
  final List<Widget> Function(BuildContext context) builder;

  @override
  Widget build(BuildContext context) {
    return ThemedScreen(
      child: Scaffold(
        body: AppBackdrop(
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Builder(
                  builder: (context) => ListView(
                    padding: EdgeInsets.only(
                      bottom: 24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      ScreenHeader(
                        title: title,
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                      for (final child in builder(context))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: child,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Settings',
      builder: (context) {
        final theme = context.watch<ThemeModeController>();
        final quality = context.watch<StreamQualityController>();
        final reco = context.watch<RecommendationController>();
        final personalization = context.watch<PersonalizationController>();
        final equalizer = context.watch<EqualizerController>();
        final sleepTimer = context.watch<SleepTimerController>();
        final speed = context.watch<PlayerController>().speed;
        final hiddenArtists = reco.blockedArtists.length;
        final hiddenSongs = reco.blockedTracks.length;

        return [
          SettingsGroup(
            title: 'Look',
            children: [
              SettingsRow(
                title: 'Theme',
                value: theme.mode.label,
                onTap: () => _showThemeSheet(context),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Playback',
            children: [
              if (EqualizerController.isSupported)
                SettingsRow(
                  title: 'Equalizer',
                  value: equalizer.enabled
                      ? 'On · ${equalizer.preset.label}'
                      : 'Off',
                  onTap: () => EqualizerSheet.show(context),
                ),
              SettingsRow(
                title: 'Sleep timer',
                value: sleepTimer.isActive ? sleepTimer.preset.label : 'Off',
                onTap: () => SleepTimerDialog.show(context),
              ),
              SettingsRow(
                title: 'Playback speed',
                value: speed == 1
                    ? 'Normal'
                    : '${speed.toString().replaceAll(RegExp(r'\.0$'), '')}x',
                onTap: () => showPlaybackSpeedSheet(context),
              ),
              SettingsRow(
                title: 'Sound quality',
                value: quality.quality.label,
                onTap: () => _showQualitySheet(context),
              ),
              SettingsSwitchRow(
                title: 'Autoplay',
                help: 'Adds similar songs when the queue runs low',
                value: reco.autoplay,
                onChanged: reco.setAutoplay,
              ),
            ],
          ),
          if (voiceSupported(context))
            SettingsGroup(
              title: 'Voice',
              children: [
                SettingsRow(
                  title: 'Voice',
                  value: voiceStateLabel(context.watch<VoiceController>()),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const VoiceSettingsScreen(),
                    ),
                  ),
                ),
                SettingsRow(
                  title: 'What you can say',
                  value: 'Tap the microphone, then ask',
                  onTap: () => openVoiceHelp(context),
                ),
              ],
            ),
          SettingsGroup(
            title: 'Your music',
            children: [
              SettingsSwitchRow(
                title: 'Personal picks',
                help: 'Uses what you play on this phone to order suggestions',
                value: reco.personalization,
                onChanged: reco.setPersonalization,
              ),
              SettingsRow(
                title: 'Music languages',
                value: personalization.summary,
                onTap: context.openLanguages,
              ),
              SettingsRow(
                title: reco.tasteOnboarded
                    ? 'Retake taste quiz'
                    : 'Take the taste quiz',
                value: reco.tasteOnboarded
                    ? 'Done. Change your artists, genres and languages'
                    : 'Not done yet. Pick languages, artists and genres',
                onTap: () => context.openTasteOnboarding(),
              ),
              _TopArtists(
                names: [
                  for (final item in reco.topArtists(limit: 6)) item.artist,
                ],
              ),
              SettingsRow(
                title: 'Hidden artists',
                value: hiddenArtists == 0 ? 'None' : '$hiddenArtists hidden',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HiddenArtistsScreen(),
                  ),
                ),
              ),
              if (hiddenSongs > 0)
                SettingsRow(
                  title: 'Hidden songs',
                  value: '$hiddenSongs hidden. Tap to allow them again',
                  onTap: () => _showHiddenSongsSheet(context),
                ),
            ],
          ),
          SettingsGroup(
            title: 'Backup',
            children: [
              SettingsRow(
                title: 'Save a backup',
                value: 'Copy your library as text',
                onTap: () => openBackupSave(context),
              ),
              SettingsRow(
                title: 'Restore a backup',
                value: 'Paste a backup you copied',
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Clean up',
            children: [
              SettingsRow(
                title: 'Clear suggestions cache',
                value: 'Temporary music lists from the internet',
                chevron: false,
                onTap: () {
                  context.read<MusicRepository>().clearCache();
                  reco.engine.clearCache();
                  showSnack(context, 'Suggestions cache cleared');
                },
              ),
              SettingsRow(
                title: 'Clear lyrics cache',
                value: 'Saved lyrics and timing changes',
                chevron: false,
                onTap: () async {
                  await context.read<LyricsRepository>().clearCache();
                  if (context.mounted) {
                    showSnack(context, 'Lyrics cache cleared');
                  }
                },
              ),
              SettingsRow(
                title: 'Reset taste and history',
                value: 'Liked songs and playlists stay',
                color: context.palette.error,
                onTap: () => _showResetSheet(context),
              ),
            ],
          ),
          SettingsGroup(
            title: 'About',
            children: [
              const SettingsRow(title: 'Version', value: appVersionLabel),
              SettingsRow(
                title: 'Privacy policy',
                value: 'What stays on your phone and what is sent',
                onTap: context.openPrivacyPolicy,
              ),
              SettingsRow(
                title: 'Open source licences',
                value: 'Software and fonts used in Melofy',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Melofy',
                  applicationVersion: appVersionLabel,
                ),
              ),
            ],
          ),
        ];
      },
    );
  }

  static void _showThemeSheet(BuildContext context) {
    final controller = context.read<ThemeModeController>();
    showGlassSheet<void>(
      context,
      title: 'Theme',
      subtitle: 'Choose how Melofy looks on this phone.',
      builder: (sheet) => Column(
        spacing: 8,
        children: [
          for (final mode in AppThemeMode.values)
            _Option(
              leading: _ThemePreview(mode),
              title: mode.label,
              help: mode.description,
              selected: controller.mode == mode,
              onTap: () {
                controller.setMode(mode);
                Navigator.of(sheet).pop();
              },
            ),
        ],
      ),
    );
  }

  static void _showQualitySheet(BuildContext context) {
    final controller = context.read<StreamQualityController>();
    showGlassSheet<void>(
      context,
      title: 'Sound quality',
      subtitle:
          'For songs you stream. If a song does not load, a lower quality '
          'is tried.',
      builder: (sheet) => Column(
        spacing: 8,
        children: [
          for (final quality in StreamQuality.values)
            _Option(
              title: switch (quality) {
                StreamQuality.high => '320 kbps',
                StreamQuality.medium => '160 kbps',
                StreamQuality.saver => '96 kbps',
              },
              help: switch (quality) {
                StreamQuality.high => 'Best sound, uses the most data',
                StreamQuality.medium => 'Clear sound, uses less data',
                StreamQuality.saver => 'Uses the least data, for slow networks',
              },
              selected: controller.quality == quality,
              onTap: () {
                controller.setQuality(quality);
                Navigator.of(sheet).pop();
              },
            ),
        ],
      ),
    );
  }

  static void _showHiddenSongsSheet(BuildContext context) {
    final reco = context.read<RecommendationController>();
    showGlassSheet<void>(
      context,
      title: 'Allow hidden songs?',
      subtitle:
          'Songs you hid (${reco.blockedTracks.length}) can show up in '
          'suggestions again.',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          FilledButton(
            onPressed: () async {
              Navigator.of(sheet).pop();
              for (final id in reco.blockedTracks.toList()) {
                await reco.unblockTrack(id);
              }
              if (context.mounted) {
                showSnack(context, 'Hidden songs allowed again');
              }
            },
            child: const Text('Allow all again'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(sheet).pop(),
            child: const Text('Keep them hidden'),
          ),
        ],
      ),
    );
  }

  static void _showResetSheet(BuildContext context) {
    final reco = context.read<RecommendationController>();
    showGlassSheet<void>(
      context,
      title: 'Reset taste and history?',
      subtitle: 'Suggestions start fresh. This cannot be undone.',
      builder: (sheet) {
        final p = sheet.palette;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            SettingsNote(
              icon: Icons.delete_outline_rounded,
              iconColor: p.error,
              title: 'Deleted',
              text:
                  'Listening history used for suggestions, taste quiz '
                  'answers, and hidden artists and songs.',
            ),
            SettingsNote(
              icon: Icons.check_rounded,
              iconColor: p.ok,
              title: 'Stays',
              text:
                  'Liked songs, playlists, saved albums, followed artists, '
                  'recently played, recent searches, music languages and '
                  'your settings.',
            ),
            SettingsGroup(
              children: [
                SettingsRow(
                  title: 'Save a backup first',
                  value: 'Keeps your library, not your history or hidden items',
                  onTap: () => openBackupSave(context),
                ),
              ],
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.error,
                foregroundColor: p.bg,
              ),
              onPressed: () async {
                Navigator.of(sheet).pop();
                await reco.reset();
                if (context.mounted) {
                  showSnack(context, 'Taste and history reset');
                }
              },
              child: const Text('Reset', textAlign: TextAlign.center),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(sheet).pop(),
              child: const Text('Keep my taste', textAlign: TextAlign.center),
            ),
          ],
        );
      },
    );
  }
}

/// Artists hidden from suggestions, each with "Allow again".
class HiddenArtistsScreen extends StatelessWidget {
  const HiddenArtistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Hidden artists',
      builder: (context) {
        final p = context.palette;
        final reco = context.watch<RecommendationController>();
        final artists = reco.blockedArtists.toList()..sort();
        if (artists.isEmpty) {
          return [
            MessageView(
              icon: Icons.visibility_off_outlined,
              title: 'No hidden artists',
              subtitle: 'Artists you hide from a song show up here.',
              actionLabel: 'Browse music',
              onAction: () =>
                  Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ];
        }
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Suggestions leave these artists out.',
              style: AppText.ui(15, color: p.muted),
            ),
          ),
          SettingsGroup(
            children: [
              // Names are stored in lower case.
              for (final artist in artists)
                _HiddenArtist(
                  name: _titleCase(artist),
                  onAllow: () async {
                    await reco.unblockArtist(artist);
                    if (context.mounted) {
                      showSnack(
                        context,
                        '${_titleCase(artist)} can show up again',
                      );
                    }
                  },
                ),
            ],
          ),
        ];
      },
    );
  }

  static String _titleCase(String name) => name
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

class _HiddenArtist extends StatelessWidget {
  const _HiddenArtist({required this.name, required this.onAllow});

  final String name;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      // The button moves under the name when both do not fit.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            name,
            style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
          ),
          OutlinedButton(
            onPressed: onAllow,
            child: Text('Allow again', semanticsLabel: 'Allow $name again'),
          ),
        ],
      ),
    );
  }
}

/// A titled card of rows with thin lines between them.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Semantics(
              header: true,
              child: Text(
                title!,
                style: AppText.ui(16, weight: FontWeight.w600, color: p.muted),
              ),
            ),
          ),
        GlassCard(
          radius: 20,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) Divider(color: p.glassBorder),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One setting: name, current value under it, chevron when it opens something.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.value,
    this.onTap,
    this.color,
    this.chevron = true,
    this.trailing,
  });

  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Color? color;
  final bool chevron;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.ui(
                        16,
                        weight: FontWeight.w600,
                        color: color ?? p.fg,
                      ),
                    ),
                    if (value != null)
                      Text(value!, style: AppText.ui(14, color: p.muted)),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else if (onTap != null && chevron)
                Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row that switches something. The second line says On or Off.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.title,
    required this.help,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String help;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: SettingsRow(
        title: title,
        value: '${value ? 'On' : 'Off'} · $help',
        onTap: () => onChanged(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// A short explanation on glass, with an icon and an optional heading.
class SettingsNote extends StatelessWidget {
  const SettingsNote({
    super.key,
    required this.icon,
    required this.text,
    this.title,
    this.iconColor,
  });

  final IconData icon;
  final String text;
  final String? title;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: iconColor ?? p.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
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

class _TopArtists extends StatelessWidget {
  const _TopArtists({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top artists on this phone',
            style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
          ),
          if (names.isEmpty)
            Text(
              'None yet. Play some songs first',
              style: AppText.ui(14, color: p.muted),
            )
          else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in names)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: ShapeDecoration(
                      shape: StadiumBorder(side: BorderSide(color: p.border)),
                    ),
                    child: Text(name, style: AppText.ui(14, color: p.fg)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A choice in a sheet. The chosen one has an outline and a check mark.
class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.help,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String title;
  final String help;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GlassCard(
        selected: selected,
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
                  ),
                  Text(help, style: AppText.ui(14, color: p.muted)),
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              Icon(Icons.check_circle_outline_rounded, color: p.accentText),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small picture of a theme. "Follow phone" is half dark, half light.
class _ThemePreview extends StatelessWidget {
  const _ThemePreview(this.mode);

  final AppThemeMode mode;

  @override
  Widget build(BuildContext context) {
    Widget half(AppPalette p) => Expanded(
      child: ColoredBox(
        color: p.bg,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Container(
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: p.raised,
            ),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: p.accent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );

    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.palette.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (mode != AppThemeMode.light) half(AppPalette.dark),
            if (mode != AppThemeMode.dark) half(AppPalette.light),
          ],
        ),
      ),
    );
  }
}
