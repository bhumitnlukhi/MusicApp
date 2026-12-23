import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/equalizer_controller.dart';
import 'motion.dart';

/// Bottom sheet dialog for adjusting the 5-band Equalizer and presets.
class EqualizerSheet extends StatelessWidget {
  const EqualizerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const EqualizerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final eq = context.watch<EqualizerController>();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: p.border),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.paddingOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: p.muted.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Header Row
          Row(
            children: [
              Icon(Icons.equalizer_rounded, color: p.accentText, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AUDIO EQUALIZER',
                  style: AppText.ui(
                    16,
                    weight: FontWeight.w800,
                    color: p.fg,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Switch(
                value: eq.enabled,
                activeThumbColor: p.accentText,
                onChanged: eq.setEnabled,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Preset Chips Carousel
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final preset in EqualizerPreset.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: eq.enabled ? () => eq.setPreset(preset) : null,
                      child: AnimatedContainer(
                        duration: Motion.medium,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: eq.preset == preset && eq.enabled
                              ? p.accent.withValues(alpha: 0.2)
                              : p.bg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: eq.preset == preset && eq.enabled
                                ? p.accent
                                : p.border,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          preset.label,
                          style: AppText.ui(
                            12.5,
                            weight: eq.preset == preset && eq.enabled
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: eq.preset == preset && eq.enabled
                                ? p.accentText
                                : p.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 5-Band Equalizer Sliders
          Opacity(
            opacity: eq.enabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !eq.enabled,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < equalizerBands.length; i++)
                      _BandSliderColumn(
                        band: equalizerBands[i],
                        gainDb: eq.gains[i],
                        onChanged: (val) => eq.setBandGain(i, val),
                      ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),
          // Footer Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: eq.enabled ? eq.reset : null,
                icon: Icon(Icons.refresh_rounded, size: 16, color: p.muted),
                label: Text(
                  'RESET TO FLAT',
                  style: AppText.ui(
                    12,
                    weight: FontWeight.w600,
                    color: p.muted,
                  ),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'DONE',
                  style: AppText.ui(13, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BandSliderColumn extends StatelessWidget {
  const _BandSliderColumn({
    required this.band,
    required this.gainDb,
    required this.onChanged,
  });

  final EqualizerBandInfo band;
  final double gainDb;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final gainText = '${gainDb >= 0 ? "+" : ""}${gainDb.toStringAsFixed(1)}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          gainText,
          style: AppText.mono(
            10,
            weight: FontWeight.w600,
            color: gainDb != 0 ? p.accentText : p.muted,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 140,
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: p.accent,
                inactiveTrackColor: p.border,
                thumbColor: p.accent,
              ),
              child: Slider(
                value: gainDb,
                min: -12.0,
                max: 12.0,
                onChanged: onChanged,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          band.frequencyLabel,
          style: AppText.ui(11, weight: FontWeight.w700, color: p.fg),
        ),
        Text(
          band.name,
          style: AppText.ui(9.5, color: p.muted),
        ),
      ],
    );
  }
}
