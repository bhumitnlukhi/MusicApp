import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../personalization/languages.dart';
import '../../personalization/location_source.dart';
import '../../personalization/personalization_controller.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import 'settings_screen.dart';

/// Each language written in its own script.
const _nativeNames = <String, String>{
  'hindi': 'हिन्दी',
  'english': 'English',
  'punjabi': 'ਪੰਜਾਬੀ',
  'gujarati': 'ગુજરાતી',
  'marathi': 'मराठी',
  'bengali': 'বাংলা',
  'tamil': 'தமிழ்',
  'telugu': 'తెలుగు',
  'kannada': 'ಕನ್ನಡ',
  'malayalam': 'മലയാളം',
  'bhojpuri': 'भोजपुरी',
  'haryanvi': 'हरियाणवी',
  'rajasthani': 'राजस्थानी',
  'odia': 'ଓଡ଼ିଆ',
  'assamese': 'অসমীয়া',
  'urdu': 'اردو',
};

/// Which languages Home, For You, and autoplay favor, and why.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Music languages',
      builder: (context) {
        final p = context.palette;
        final settings = context.watch<PersonalizationController>();
        final manual = settings.manualLanguages;

        return [
          Text(
            'Home, For You and autoplay follow these. On automatic, they come '
            'from what you play, your phone languages and, if you allow it, '
            'your region.',
            style: AppText.ui(15, color: p.muted),
          ),
          const SizedBox(height: 16),
          SettingsNote(
            icon: Icons.translate_rounded,
            iconColor: p.accentText,
            title: 'Using now',
            text: settings.summary,
          ),
          const SizedBox(height: 16),
          Text(
            manual.isEmpty ? 'Pick up to 3' : '${manual.length} of 3 picked',
            style: AppText.ui(16, weight: FontWeight.w600, color: p.muted),
          ),
          const SizedBox(height: 8),
          _Tile(
            title: 'Automatic',
            selected: manual.isEmpty,
            onTap: () => settings.setManualLanguages(const []),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              // One column when large text would not fit in two.
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final columns = (constraints.maxWidth / (140 * scale))
                  .floor()
                  .clamp(1, 4);
              final width =
                  (constraints.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final language in MusicLanguages.supported)
                    SizedBox(
                      width: width,
                      child: _Tile(
                        title:
                            _nativeNames[language] ??
                            MusicLanguages.label(language),
                        subtitle: MusicLanguages.label(language),
                        selected: manual.contains(language),
                        onTap: () =>
                            _toggle(context, settings, manual, language),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          SettingsGroup(
            children: [
              SettingsSwitchRow(
                title: 'Use my region',
                help: settings.useRegion
                    ? (settings.region == null
                          ? 'No region found for your location'
                          : 'Found ${settings.region!.name}')
                    : "Adds your state's language, like Gujarati in Gujarat",
                value: settings.useRegion,
                onChanged: (on) => _toggleRegion(context, settings, on),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const SettingsNote(
            icon: Icons.location_on_outlined,
            text:
                'Your approximate location is turned into a state name on '
                'this phone. Melofy does not save or send the coordinates. '
                'Only the language names are sent to the music service.',
          ),
        ];
      },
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

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GlassCard(
        selected: selected,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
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
                        color: p.fg,
                      ),
                    ),
                    if (subtitle != null)
                      Text(subtitle!, style: AppText.ui(13, color: p.muted)),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_outline_rounded, color: p.accentText),
            ],
          ),
        ),
      ),
    );
  }
}
