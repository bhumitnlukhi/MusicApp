import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/sleep_timer_dialog.dart';

/// App Settings: theme, streaming quality, personalization, cache, legal.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final themeController = context.watch<ThemeModeController>();
    final qualityController = context.watch<StreamQualityController>();
    final recoController = context.watch<RecommendationController>();
    final personalization = context.watch<PersonalizationController>();
    final equalizer = context.watch<EqualizerController>();
    final sleepTimer = context.watch<SleepTimerController>();
    final player = context.watch<PlayerController>();
    final repo = context.read<MusicRepository>();

    return ThemedScreen(
      dark: p.isDark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      IconBtn(
                        Icons.arrow_back_rounded,
                        tooltip: 'Back',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: ScreenLabel('SETTINGS // CONFIGURATION'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Entrance(
                    offset: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const DisplayTitle('SETTINGS', size: 36),
                        const SizedBox(height: 6),
                        Text(
                          'Configure visual theme, audio preferences, and on-device recommendations.',
                          style: AppText.ui(13.5, color: p.muted, height: 1.5),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _SettingsSection(
                      title: 'APPEARANCE & THEME',
                      children: [
                        _SettingsTile(
                          icon: Icons.palette_outlined,
                          title: 'Theme Mode',
                          subtitle: themeController.mode.label,
                          trailing: _Chip(label: themeController.mode.label),
                          onTap: () => _showThemeModeDialog(context),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text(
                            themeController.mode.description,
                            style: AppText.ui(11.5, color: p.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SettingsSection(
                      title: 'PLAYBACK & AUDIO',
                      children: [
                        _SettingsTile(
                          icon: Icons.equalizer_rounded,
                          title: 'Audio Equalizer (DSP)',
                          subtitle: equalizer.enabled
                              ? 'Enabled · ${equalizer.preset.label} preset'
                              : 'Disabled · Tap to configure 5-band EQ',
                          trailing: _Chip(
                            label: equalizer.enabled ? equalizer.preset.label : 'Off',
                          ),
                          onTap: () => EqualizerSheet.show(context),
                        ),
                        _SettingsTile(
                          icon: Icons.bedtime_rounded,
                          title: 'Sleep Timer',
                          subtitle: sleepTimer.isActive
                              ? 'Active · ${sleepTimer.preset.label}'
                              : 'Off · Auto-pause playback',
                          trailing: _Chip(
                            label: sleepTimer.isActive ? sleepTimer.preset.label : 'Off',
                          ),
                          onTap: () => SleepTimerDialog.show(context),
                        ),
                        _SettingsTile(
                          icon: Icons.speed_rounded,
                          title: 'Playback Speed',
                          subtitle: '${player.speed.toStringAsFixed(1)}x normal speed',
                          trailing: _Chip(
                            label: '${player.speed.toStringAsFixed(1)}x',
                          ),
                          onTap: () => _showSpeedDialog(context, player),
                        ),
                        _SettingsTile(
                          icon: Icons.high_quality_rounded,
                          title: 'Streaming Bitrate',
                          subtitle:
                              '${qualityController.quality.label} · falls back on load failure',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: () => _showBitrateDialog(context),
                        ),
                        _SettingsSwitchTile(
                          icon: Icons.queue_music_rounded,
                          title: 'Autoplay Queue',
                          subtitle:
                              'Automatically add similar tracks when the queue is nearly empty.',
                          value: recoController.autoplay,
                          onChanged: recoController.setAutoplay,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SettingsSection(
                      title: 'ON-DEVICE PERSONALIZATION',
                      children: [
                        _SettingsSwitchTile(
                          icon: Icons.psychology_outlined,
                          title: 'Personalization Engine',
                          subtitle:
                              'Rank discovery feeds from your local listening signals.',
                          value: recoController.personalization,
                          onChanged: recoController.setPersonalization,
                        ),
                        _SettingsTile(
                          icon: Icons.translate_rounded,
                          title: 'Music Languages',
                          subtitle: personalization.summary,
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: context.openLanguages,
                        ),
                        _SettingsTile(
                          icon: Icons.auto_awesome_rounded,
                          title: recoController.tasteOnboarded
                              ? 'Retake Taste Quiz'
                              : 'Personalize Recommendations',
                          subtitle: recoController.tasteOnboarded
                              ? 'Update seed artists, genres, and languages.'
                              : 'Pick languages, artists, and genres for cold start.',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: () => context.openTasteOnboarding(),
                        ),
                        if (recoController.topArtists().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Top artists (on-device)',
                                  style: AppText.ui(
                                    11.5,
                                    weight: FontWeight.w600,
                                    color: p.muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final item
                                        in recoController.topArtists(limit: 6))
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.bg,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Text(
                                          item.artist,
                                          style: AppText.ui(
                                            12,
                                            color: p.fg,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        if (recoController.blockedArtists.isNotEmpty)
                          _SettingsTile(
                            icon: Icons.person_off_outlined,
                            title: 'Blocked Artists',
                            subtitle:
                                '${recoController.blockedArtists.length} hidden · tap to manage',
                            onTap: () => _showBlockedArtists(context),
                          ),
                        if (recoController.blockedTracks.isNotEmpty)
                          _SettingsTile(
                            icon: Icons.block_rounded,
                            title: 'Blocked Tracks',
                            subtitle:
                                '${recoController.blockedTracks.length} hidden · tap to clear all',
                            onTap: () => _confirmClearBlockedTracks(context),
                          ),
                        _SettingsTile(
                          icon: Icons.cleaning_services_outlined,
                          title: 'Clear Candidate Cache',
                          subtitle:
                              'Wipe temporary network responses and API buffers.',
                          onTap: () {
                            repo.clearCache();
                            recoController.engine.clearCache();
                            showSnack(context, 'Candidate cache cleared');
                          },
                        ),
                        _SettingsTile(
                          icon: Icons.lyrics_outlined,
                          title: 'Clear Lyrics Cache',
                          subtitle:
                              'Remove offline synced lyrics and timing offsets.',
                          onTap: () async {
                            await context.read<LyricsRepository>().clearCache();
                            if (context.mounted) {
                              showSnack(context, 'Lyrics cache cleared');
                            }
                          },
                        ),
                        _SettingsTile(
                          icon: Icons.restart_alt_rounded,
                          title: 'Reset Taste & History',
                          subtitle:
                              'Clear listening events and blocked items. Liked songs remain.',
                          textColor: Colors.redAccent,
                          onTap: () => _confirmResetDialog(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SettingsSection(
                      title: 'PRIVACY & LEGAL',
                      children: [
                        _SettingsTile(
                          icon: Icons.privacy_tip_outlined,
                          title: 'Privacy Policy & Disclosures',
                          subtitle:
                              'No accounts · on-device library · what leaves the device.',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: context.openPrivacyPolicy,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SettingsSection(
                      title: 'BACKUP & RESTORE DATA',
                      children: [
                        _SettingsTile(
                          icon: Icons.upload_file_rounded,
                          title: 'Export Backup JSON',
                          subtitle:
                              'Export liked songs, playlists, history, and equalizer presets.',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: () => _showExportBackupDialog(context),
                        ),
                        _SettingsTile(
                          icon: Icons.download_rounded,
                          title: 'Restore from JSON Backup',
                          subtitle:
                              'Import and restore library data from a JSON backup payload.',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: p.muted,
                          ),
                          onTap: () => _showRestoreBackupDialog(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SettingsSection(
                      title: 'ABOUT MELOFY',
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Melofy',
                                    style: AppText.display(24, color: p.fg),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.surface,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: p.border),
                                    ),
                                    child: Text(
                                      'v1.4.0+4',
                                      style: AppText.mono(10, color: p.muted),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'A privacy-first, language-aware, design-led music player with an on-device recommendation engine.',
                                style: AppText.ui(
                                  12,
                                  color: p.muted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _showExportBackupDialog(BuildContext context) {
    final p = context.palette;
    final jsonStr = BackupService.exportBackupJson(context);

    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Export Library Backup',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Copy this JSON backup payload to transfer your library across devices:',
                style: AppText.ui(12, color: p.muted),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      jsonStr,
                      style: AppText.mono(10.5, color: p.fg),
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text('CLOSE', style: AppText.ui(12, color: p.muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: AppColors.ink,
              ),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: jsonStr));
                Navigator.of(dialog).pop();
                showSnack(context, 'Backup JSON copied to clipboard');
              },
              child: Text(
                'COPY TO CLIPBOARD',
                style: AppText.ui(12, weight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  static void _showRestoreBackupDialog(BuildContext context) {
    final p = context.palette;
    final textController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Restore Library Backup',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Paste your JSON backup payload below to restore likes, playlists, and settings:',
                style: AppText.ui(12, color: p.muted),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: textController,
                maxLines: 5,
                style: AppText.mono(11, color: p.fg),
                decoration: InputDecoration(
                  hintText: 'Paste backup JSON here...',
                  filled: true,
                  fillColor: p.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: p.border),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text('CANCEL', style: AppText.ui(12, color: p.muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: AppColors.ink,
              ),
              onPressed: () async {
                final input = textController.text.trim();
                if (input.isNotEmpty) {
                  final ok = await BackupService.restoreBackupJson(context, input);
                  if (dialog.mounted) Navigator.of(dialog).pop();
                  if (context.mounted) {
                    showSnack(
                      context,
                      ok ? 'Library restored successfully!' : 'Invalid backup JSON format',
                    );
                  }
                }
              },
              child: Text(
                'RESTORE',
                style: AppText.ui(12, weight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  static void _showSpeedDialog(BuildContext context, PlayerController player) {
    final p = context.palette;
    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Playback Speed',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final speed in [0.5, 0.8, 1.0, 1.25, 1.5, 2.0])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${speed}x',
                    style: AppText.ui(14, color: p.fg, weight: FontWeight.w600),
                  ),
                  trailing: (player.speed - speed).abs() < 0.01
                      ? Icon(Icons.check_circle_rounded, color: p.accentText)
                      : null,
                  onTap: () {
                    player.setSpeed(speed);
                    Navigator.of(dialog).pop();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  static void _showThemeModeDialog(BuildContext context) {
    final p = context.palette;
    final controller = context.read<ThemeModeController>();

    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Select Theme Mode',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in AppThemeMode.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    mode.label,
                    style: AppText.ui(
                      14,
                      weight: FontWeight.w600,
                      color: p.fg,
                    ),
                  ),
                  subtitle: Text(
                    mode.description,
                    style: AppText.ui(11.5, color: p.muted),
                  ),
                  trailing: Icon(
                    controller.mode == mode
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: controller.mode == mode ? p.accentText : p.muted,
                  ),
                  onTap: () {
                    controller.setMode(mode);
                    Navigator.of(dialog).pop();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  static void _showBitrateDialog(BuildContext context) {
    final p = context.palette;
    final controller = context.read<StreamQualityController>();

    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Audio Bitrate Target',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final quality in StreamQuality.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    quality.label,
                    style: AppText.ui(14, color: p.fg),
                  ),
                  trailing: Icon(
                    controller.quality == quality
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: controller.quality == quality
                        ? p.accentText
                        : p.muted,
                  ),
                  onTap: () {
                    controller.setQuality(quality);
                    Navigator.of(dialog).pop();
                    showSnack(
                      context,
                      'Bitrate preference set to ${quality.label}',
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  static void _confirmResetDialog(BuildContext context) {
    final p = context.palette;
    final recoController = context.read<RecommendationController>();

    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Reset Listening History?',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Text(
            'This permanently deletes local recommendation events and blocked tracks/artists. Liked songs and playlists stay.',
            style: AppText.ui(13, color: p.muted, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text('CANCEL', style: AppText.ui(13, color: p.muted)),
            ),
            TextButton(
              onPressed: () {
                recoController.reset();
                Navigator.of(dialog).pop();
                showSnack(context, 'Listening history reset successfully');
              },
              child: Text(
                'RESET',
                style: AppText.ui(
                  13,
                  weight: FontWeight.w700,
                  color: Colors.redAccent,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static void _showBlockedArtists(BuildContext context) {
    final p = context.palette;
    final reco = context.read<RecommendationController>();
    final artists = reco.blockedArtists.toList()..sort();

    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Text(
                  'Blocked artists',
                  style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
                ),
              ),
              for (final artist in artists)
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    title: Text(artist, style: AppText.ui(14, color: p.fg)),
                    trailing: TextButton(
                      onPressed: () async {
                        await reco.unblockArtist(artist);
                        if (sheet.mounted) Navigator.of(sheet).pop();
                        if (context.mounted) {
                          showSnack(context, 'Unblocked $artist');
                        }
                      },
                      child: Text(
                        'Unblock',
                        style: AppText.ui(13, color: p.accentText),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static void _confirmClearBlockedTracks(BuildContext context) {
    final p = context.palette;
    final reco = context.read<RecommendationController>();
    showDialog<void>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border),
          ),
          title: Text(
            'Clear blocked tracks?',
            style: AppText.ui(18, weight: FontWeight.w700, color: p.fg),
          ),
          content: Text(
            'Unblock all ${reco.blockedTracks.length} tracks hidden from recommendations.',
            style: AppText.ui(13, color: p.muted, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text('CANCEL', style: AppText.ui(13, color: p.muted)),
            ),
            TextButton(
              onPressed: () async {
                for (final id in reco.blockedTracks.toList()) {
                  await reco.unblockTrack(id);
                }
                if (dialog.mounted) Navigator.of(dialog).pop();
                if (context.mounted) {
                  showSnack(context, 'Blocked tracks cleared');
                }
              },
              child: Text(
                'CLEAR',
                style: AppText.ui(
                  13,
                  weight: FontWeight.w700,
                  color: p.accentText,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: p.border),
      ),
      child: Text(
        label,
        style: AppText.mono(11, color: p.accentText, weight: FontWeight.w600),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              title,
              style: AppText.ui(
                11,
                weight: FontWeight.w700,
                color: p.accentText,
                letterSpacing: 0.5,
              ),
            ),
          ),
          Divider(height: 1, color: p.border),
          ...children,
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.textColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final Color? textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: textColor ?? p.fg),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.ui(
                      14,
                      weight: FontWeight.w600,
                      color: textColor ?? p.fg,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppText.ui(11.5, color: p.muted)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: Switch(
        value: value,
        activeThumbColor: p.accentText,
        onChanged: onChanged,
      ),
      onTap: () => onChanged(!value),
    );
  }
}
