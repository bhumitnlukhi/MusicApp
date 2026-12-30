import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../recommendation/controller.dart';
import '../../state/home_controller.dart';
import '../../state/player_controller.dart';
import '../widgets/common.dart';
import 'motion.dart';

class MoodOption {
  const MoodOption(this.label, this.icon, this.moodKey);
  final String label;
  final IconData icon;
  final String moodKey;
}

class MoodPickerSheet extends StatefulWidget {
  const MoodPickerSheet({super.key});

  static const options = <MoodOption>[
    MoodOption('Chill', Icons.nightlife_rounded, 'chill'),
    MoodOption('Romantic', Icons.favorite_rounded, 'romantic'),
    MoodOption('Workout', Icons.fitness_center_rounded, 'workout'),
    MoodOption('Focus', Icons.center_focus_strong_rounded, 'focus'),
    MoodOption('Happy', Icons.wb_sunny_rounded, 'happy'),
    MoodOption('Party', Icons.celebration_rounded, 'party'),
    MoodOption('Sleep', Icons.bedtime_rounded, 'sleep'),
    MoodOption('Travel', Icons.directions_car_rounded, 'travel'),
    MoodOption('Relaxed', Icons.spa_rounded, 'relaxed'),
    MoodOption('Energetic', Icons.bolt_rounded, 'energetic'),
  ];

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const MoodPickerSheet(),
    );
  }

  @override
  State<MoodPickerSheet> createState() => _MoodPickerSheetState();
}

class _MoodPickerSheetState extends State<MoodPickerSheet> {
  bool _loading = false;
  String? _selectedMood;

  Future<void> _selectMood(MoodOption option) async {
    setState(() {
      _selectedMood = option.moodKey;
      _loading = true;
    });
    final reco = context.read<RecommendationController>();
    final player = context.read<PlayerController>();
    final messenger = ScaffoldMessenger.of(context);
    final home = context.read<HomeController>();
    try {
      final lang = home.activeLanguage;
      final tracks = await reco.moodMix(
        option.moodKey,
        languages: lang == null ? home.languages : [lang],
      );
      if (!mounted) return;
      if (tracks.isNotEmpty) {
        Navigator.of(context).pop();
        unawaited(player.playTracks(tracks, index: 0));
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Playing ${option.label} Mix'),
              duration: const Duration(seconds: 2),
            ),
          );
      } else {
        setState(() => _loading = false);
        showSnack(context, 'No ${option.label} tracks found');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showSnack(context, 'Could not load ${option.label} mix');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: p.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: p.accent, size: 20),
              const SizedBox(width: 8),
              Text(
                'MOOD & ACTIVITY MIX',
                style: AppText.ui(12, weight: FontWeight.w700, color: p.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'What vibe are you in the mood for?',
            style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final opt in MoodPickerSheet.options)
                  Pressable(
                    onTap: () => _selectMood(opt),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedMood == opt.moodKey
                            ? p.accentText.withValues(alpha: 0.18)
                            : p.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _selectedMood == opt.moodKey
                              ? p.accentText
                              : p.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            opt.icon,
                            size: 16,
                            color: _selectedMood == opt.moodKey
                                ? p.accentText
                                : p.fg,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            opt.label,
                            style: AppText.ui(
                              13,
                              weight: FontWeight.w600,
                              color: _selectedMood == opt.moodKey
                                  ? p.accentText
                                  : p.fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
