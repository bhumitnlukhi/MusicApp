import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../personalization/languages.dart';
import '../../personalization/location_source.dart';
import '../../personalization/personalization_controller.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

/// Which languages Home, For You, and autoplay favor, and why.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = context.watch<PersonalizationController>();
    final manual = settings.manualLanguages;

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
                      const Expanded(child: ScreenLabel('PERSONALIZATION')),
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
                        const DisplayTitle('MUSIC LANGUAGES', size: 32),
                        const SizedBox(height: 8),
                        Text(
                          'Home, For You and autoplay follow these. Left on '
                          'automatic, they come from what you play, your '
                          'device languages and, if you allow it, your region.',
                          style: AppText.ui(13.5, color: p.muted, height: 1.5),
                        ),
                        const SizedBox(height: 16),
                        _Panel(
                          child: Row(
                            children: [
                              Icon(Icons.translate_rounded, color: p.accent),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  settings.summary,
                                  style: AppText.ui(
                                    14,
                                    weight: FontWeight.w600,
                                    color: p.fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          manual.isEmpty
                              ? 'Automatic'
                              : 'Your picks (${manual.length}/3)',
                          style: AppText.ui(
                            12,
                            weight: FontWeight.w600,
                            color: p.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _LanguageChip(
                              label: 'Automatic',
                              selected: manual.isEmpty,
                              onTap: () =>
                                  settings.setManualLanguages(const []),
                            ),
                            for (final language in MusicLanguages.supported)
                              _LanguageChip(
                                label: MusicLanguages.label(language),
                                selected: manual.contains(language),
                                onTap: () => _toggle(
                                  context,
                                  settings,
                                  manual,
                                  language,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Material(
                                type: MaterialType.transparency,
                                child: SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    'Use my region',
                                    style: AppText.ui(14, color: p.fg),
                                  ),
                                  subtitle: Text(
                                    settings.useRegion
                                        ? (settings.region == null
                                              ? 'No region found for your location.'
                                              : 'Detected: ${settings.region!.name}')
                                        : 'Add your state\'s language, like '
                                              'Gujarati in Gujarat.',
                                    style: AppText.ui(12, color: p.muted),
                                  ),
                                  value: settings.useRegion,
                                  onChanged: (on) =>
                                      _toggleRegion(context, settings, on),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Your approximate location is turned into a '
                                'state name on this device, once. The '
                                'coordinates are never saved or sent. Only the '
                                'language names reach the music service.',
                                style: AppText.ui(
                                  11.5,
                                  color: p.muted,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggle(
    BuildContext context,
    PersonalizationController settings,
    List<String> manual,
    String language,
  ) {
    final next = [...manual];
    if (next.remove(language)) {
      settings.setManualLanguages(next);
      return;
    }
    if (next.length >= 3) {
      showSnack(context, 'Pick up to 3 languages');
      return;
    }
    settings.setManualLanguages([...next, language]);
  }

  Future<void> _toggleRegion(
    BuildContext context,
    PersonalizationController settings,
    bool on,
  ) async {
    final status = await settings.setUseRegion(on);
    if (!context.mounted || status == LocationStatus.ok) return;
    showSnack(context, switch (status) {
      LocationStatus.denied => 'Location permission was not granted',
      LocationStatus.deniedForever =>
        'Location is blocked. Allow it in system settings.',
      LocationStatus.serviceOff => 'Turn on location services first',
      _ => "Couldn't get your location right now",
    });
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: child,
    );
  }
}

class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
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
    return Pressable(
      onTap: onTap,
      scale: 0.95,
      tilt: 0,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.accent : p.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? p.accent : p.border),
        ),
        child: Text(
          label,
          style: AppText.ui(
            12.5,
            weight: FontWeight.w600,
            color: selected ? AppColors.ink : p.fg,
          ),
        ),
      ),
    );
  }
}
