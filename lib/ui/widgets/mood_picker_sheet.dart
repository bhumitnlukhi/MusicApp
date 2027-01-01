import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../recommendation/controller.dart';
import '../../state/home_controller.dart';
import '../../state/player_controller.dart';
import 'common.dart';
import 'glass.dart';

class MoodOption {
  const MoodOption(this.label, this.icon, this.moodKey);
  final String label;
  final IconData icon;
  final String moodKey;
}

/// The ten moods. One tap starts a station.
class MoodPickerSheet extends StatefulWidget {
  const MoodPickerSheet({super.key});

  static const options = <MoodOption>[
    MoodOption('Chill', Icons.nightlife_outlined, 'chill'),
    MoodOption('Romantic', Icons.favorite_border_rounded, 'romantic'),
    MoodOption('Workout', Icons.fitness_center_outlined, 'workout'),
    MoodOption('Focus', Icons.center_focus_strong_outlined, 'focus'),
    MoodOption('Happy', Icons.wb_sunny_outlined, 'happy'),
    MoodOption('Party', Icons.celebration_outlined, 'party'),
    MoodOption('Sleep', Icons.bedtime_outlined, 'sleep'),
    MoodOption('Travel', Icons.directions_car_outlined, 'travel'),
    MoodOption('Relaxed', Icons.spa_outlined, 'relaxed'),
    MoodOption('Energetic', Icons.bolt_outlined, 'energetic'),
  ];

  static Future<void> show(BuildContext context) => showGlassSheet<void>(
    context,
    title: 'Start a station for',
    builder: (_) => const MoodPickerSheet(),
  );

  @override
  State<MoodPickerSheet> createState() => _MoodPickerSheetState();
}

class _MoodPickerSheetState extends State<MoodPickerSheet> {
  bool _loading = false;

  /// Shown inside the sheet: a snack bar would sit behind it.
  String? _error;

  Future<void> _selectMood(MoodOption option) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final reco = context.read<RecommendationController>();
    final player = context.read<PlayerController>();
    final messenger = ScaffoldMessenger.of(context);
    final home = context.read<HomeController>();
    final name = option.label.toLowerCase();
    try {
      final lang = home.activeLanguage;
      final tracks = await reco.moodMix(
        option.moodKey,
        languages: lang == null ? home.languages : [lang],
      );
      if (!mounted) return;
      if (tracks.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'No $name songs found. Try another mood.';
        });
        return;
      }
      Navigator.of(context).pop();
      unawaited(player.playTracks(tracks, index: 0));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Playing ${option.label} mix'),
            duration: const Duration(seconds: 2),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            "Couldn't load the $name mix. Check your connection and try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_loading) return const LoadingView();
    final error = _error;
    // One column when large text would split the names.
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13 ? 1 : 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: AppText.ui(14, color: p.error)),
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in MoodPickerSheet.options)
                  SizedBox(
                    width: width,
                    child: GlassCard(
                      onTap: () => _selectMood(option),
                      padding: const EdgeInsets.all(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 32),
                        child: Row(
                          children: [
                            Icon(option.icon, size: 22, color: p.fg),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                option.label,
                                style: AppText.ui(
                                  15,
                                  weight: FontWeight.w600,
                                  color: p.fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
