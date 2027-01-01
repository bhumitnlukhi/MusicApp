import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/player_controller.dart';
import 'glass.dart';

const playbackSpeeds = [0.5, 0.8, 1.0, 1.25, 1.5, 2.0];

/// "1x", "1.25x".
String speedLabel(double speed) {
  final text = speed.toStringAsFixed(2);
  return '${text.replaceFirst(RegExp(r'\.?0+$'), '')}x';
}

Future<void> showPlaybackSpeedSheet(BuildContext context) =>
    showGlassSheet<void>(
      context,
      title: 'Playback speed',
      subtitle: 'Choose how fast songs play.',
      builder: (_) => const _SpeedChoices(),
    );

class _SpeedChoices extends StatelessWidget {
  const _SpeedChoices();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // One per row when large text would split a label.
            final columns =
                constraints.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(260)
                ? 2
                : 1;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final speed in playbackSpeeds)
                  SizedBox(
                    width: (constraints.maxWidth - 8 * (columns - 1)) / columns,
                    child: _SpeedChip(
                      label: speed == 1
                          ? '${speedLabel(speed)} Normal'
                          : speedLabel(speed),
                      selected: (player.speed - speed).abs() < 0.01,
                      onTap: () => player.setSpeed(speed),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GlassCard(
        radius: 24,
        selected: selected,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                Icon(Icons.check_rounded, size: 20, color: p.accentText),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppText.ui(16, weight: FontWeight.w600, color: p.fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
