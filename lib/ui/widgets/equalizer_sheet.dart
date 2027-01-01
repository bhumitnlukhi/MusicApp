import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/equalizer_controller.dart';
import 'common.dart';
import 'glass.dart';

/// Bottom sheet for the 5-band equalizer and its presets.
class EqualizerSheet extends StatelessWidget {
  const EqualizerSheet({super.key});

  static Future<void> show(BuildContext context) => showGlassSheet<void>(
    context,
    title: 'Equalizer',
    builder: (_) => const EqualizerSheet(),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final eq = context.watch<EqualizerController>();
    final gains = eq.gains;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  eq.enabled ? 'Equalizer on' : 'Equalizer off',
                  style: AppText.ui(15, color: p.muted),
                ),
              ),
              Switch(value: eq.enabled, onChanged: eq.setEnabled),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final preset in EqualizerPreset.values)
              GlassChip(
                label: preset.label,
                selected: eq.preset == preset,
                icon: eq.preset == preset ? Icons.check_rounded : null,
                onTap: eq.enabled ? () => eq.setPreset(preset) : null,
              ),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Large text does not fit five columns: use rows instead.
              final columns =
                  constraints.maxWidth / equalizerBands.length >=
                  MediaQuery.textScalerOf(context).scale(48);
              final bands = [
                for (var i = 0; i < equalizerBands.length; i++)
                  _Band(
                    band: equalizerBands[i],
                    gain: gains[i],
                    vertical: columns,
                    onChanged: eq.enabled ? (v) => eq.setBandGain(i, v) : null,
                  ),
              ];
              return columns
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [for (final b in bands) Expanded(child: b)],
                    )
                  : Column(children: bands);
            },
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton(
              onPressed: eq.enabled ? eq.reset : null,
              child: const Text('Reset'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Band extends StatelessWidget {
  const _Band({
    required this.band,
    required this.gain,
    required this.vertical,
    required this.onChanged,
  });

  final EqualizerBandInfo band;
  final double gain;
  final bool vertical;
  final ValueChanged<double>? onChanged;

  static String _db(double gain) {
    final n = gain.toStringAsFixed(gain == gain.roundToDouble() ? 0 : 1);
    return '${gain > 0 ? '+' : ''}$n dB';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = Text(
      _db(gain),
      style: AppText.ui(13, color: gain == 0 ? p.muted : p.accentText),
    );
    final frequency = Text(
      band.frequencyLabel,
      style: AppText.ui(13, weight: FontWeight.w600, color: p.fg),
    );
    final slider = Slider(
      value: gain,
      min: -12,
      max: 12,
      onChanged: onChanged,
      semanticFormatterCallback: (v) =>
          '${band.name}, ${band.frequencyLabel}, ${_db(v)}',
    );

    if (!vertical) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [frequency, value],
            ),
            slider,
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(fit: BoxFit.scaleDown, child: value),
        SizedBox(
          height: 150,
          width: 48,
          child: RotatedBox(quarterTurns: 3, child: slider),
        ),
        FittedBox(fit: BoxFit.scaleDown, child: frequency),
      ],
    );
  }
}
