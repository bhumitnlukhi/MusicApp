import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../personalization/languages.dart';
import '../../recommendation/controller.dart';
import '../../recommendation/models.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import 'home_shell.dart';

/// Multi-step taste quiz: languages → artists → genres.
class TasteOnboardingScreen extends StatefulWidget {
  const TasteOnboardingScreen({super.key, this.replaceWithHome = true});

  /// When false (Settings retake), pops back instead of replacing with Home.
  final bool replaceWithHome;

  static const genres = <String>[
    'Bollywood',
    'Romantic',
    'Dance',
    'Devotional',
    'Indie',
    'Hip-Hop',
    'Classical',
    'Party',
    'Folk',
    'Workout',
  ];

  @override
  State<TasteOnboardingScreen> createState() => _TasteOnboardingScreenState();
}

class _TasteOnboardingScreenState extends State<TasteOnboardingScreen> {
  int _step = 0;
  final Set<String> _languages = {};
  final Map<String, ArtistSummary> _artists = {};
  final Set<String> _genres = {};
  List<ArtistSummary> _suggestions = const [];
  bool _loadingArtists = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final existing = context.read<RecommendationController>().tasteProfile;
      setState(() {
        _languages.addAll(existing.languages);
        _genres.addAll(existing.genres);
      });
    });
  }

  Future<void> _loadArtists() async {
    if (_languages.isEmpty) return;
    setState(() => _loadingArtists = true);
    final repo = context.read<MusicRepository>();
    final found = <String, ArtistSummary>{};
    try {
      for (final lang in _languages.take(2)) {
        final hits = await repo.searchArtists('popular $lang singers', limit: 12);
        for (final a in hits) {
          found.putIfAbsent(a.id, () => a);
        }
        try {
          final feed = await repo.homeFeed([lang]);
          for (final a in feed.artists) {
            found.putIfAbsent(a.id, () => a);
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Taste artist suggestions failed: $e');
    }
    if (!mounted) return;
    setState(() {
      _suggestions = found.values.take(24).toList();
      _loadingArtists = false;
    });
  }

  Future<void> _next() async {
    if (_step == 0) {
      if (_languages.isEmpty) {
        showSnack(context, 'Pick at least one language');
        return;
      }
      setState(() => _step = 1);
      await _loadArtists();
      return;
    }
    if (_step == 1) {
      if (_artists.length < 5) {
        showSnack(context, 'Pick at least 5 artists');
        return;
      }
      setState(() => _step = 2);
      return;
    }
    await _finish();
  }

  Future<void> _finish() async {
    if (_genres.isEmpty) {
      showSnack(context, 'Pick at least one genre');
      return;
    }
    setState(() => _saving = true);
    final profile = TasteProfile(
      languages: _languages.toList(),
      artistIds: _artists.keys.toList(),
      artistNames: [for (final a in _artists.values) a.name],
      genres: _genres.toList(),
    );
    await context.read<RecommendationController>().completeTasteOnboarding(
      profile,
    );
    if (!mounted) return;
    if (widget.replaceWithHome) {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 700),
          pageBuilder: (_, _, _) => const HomeShell(),
          transitionsBuilder: (_, a, _, child) {
            final t = Motion.decelerate.transform(a.value);
            return FadeTransition(
              opacity: a,
              child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
            );
          },
        ),
      );
    } else {
      Navigator.of(context).pop(true);
    }
  }

  void _skip() {
    if (widget.replaceWithHome) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeShell()),
      );
    } else {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final progress = (_step + 1) / 3;

    return ThemedScreen(
      dark: true,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    if (!widget.replaceWithHome)
                      IconBtn(
                        Icons.close_rounded,
                        tooltip: 'Close',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                    const Expanded(
                      child: ScreenLabel('TASTE // PERSONALIZE'),
                    ),
                    TextButton(
                      onPressed: _skip,
                      child: Text(
                        'Skip',
                        style: AppText.ui(13, color: p.muted),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DisplayTitle(
                      switch (_step) {
                        0 => 'LANGUAGES',
                        1 => 'ARTISTS',
                        _ => 'GENRES',
                      },
                      size: 34,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      switch (_step) {
                        0 => 'Pick 1–3 languages you listen to most.',
                        1 => 'Choose 5 or more artists you love.',
                        _ => 'Tap the moods and genres you enjoy.',
                      },
                      style: AppText.ui(13.5, color: p.muted, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: p.surface,
                        color: p.accentText,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  child: switch (_step) {
                    0 => _LanguageStep(
                        key: const ValueKey('lang'),
                        selected: _languages,
                        onToggle: (lang) {
                          setState(() {
                            if (_languages.contains(lang)) {
                              _languages.remove(lang);
                            } else if (_languages.length < 3) {
                              _languages.add(lang);
                            } else {
                              showSnack(context, 'Pick up to 3 languages');
                            }
                          });
                        },
                      ),
                    1 => _ArtistStep(
                        key: const ValueKey('artists'),
                        loading: _loadingArtists,
                        suggestions: _suggestions,
                        selected: _artists,
                        onToggle: (artist) {
                          setState(() {
                            if (_artists.containsKey(artist.id)) {
                              _artists.remove(artist.id);
                            } else {
                              _artists[artist.id] = artist;
                            }
                          });
                        },
                      ),
                    _ => _GenreStep(
                        key: const ValueKey('genres'),
                        selected: _genres,
                        onToggle: (genre) {
                          setState(() {
                            if (_genres.contains(genre)) {
                              _genres.remove(genre);
                            } else {
                              _genres.add(genre);
                            }
                          });
                        },
                      ),
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: _saving ? null : _next,
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accentText,
                      foregroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _step == 2 ? 'Finish' : 'Continue',
                            style: AppText.ui(
                              14,
                              weight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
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
}

class _LanguageStep extends StatelessWidget {
  const _LanguageStep({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.6,
      ),
      itemCount: MusicLanguages.supported.length,
      itemBuilder: (context, i) {
        final lang = MusicLanguages.supported[i];
        final on = selected.contains(lang);
        return Pressable(
          onTap: () => onToggle(lang),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: on ? p.accentText.withValues(alpha: 0.16) : p.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? p.accentText : p.border),
            ),
            alignment: Alignment.center,
            child: Text(
              MusicLanguages.label(lang),
              style: AppText.ui(
                14,
                weight: FontWeight.w600,
                color: on ? p.accentText : p.fg,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArtistStep extends StatelessWidget {
  const _ArtistStep({
    super.key,
    required this.loading,
    required this.suggestions,
    required this.selected,
    required this.onToggle,
  });

  final bool loading;
  final List<ArtistSummary> suggestions;
  final Map<String, ArtistSummary> selected;
  final ValueChanged<ArtistSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (suggestions.isEmpty) {
      return Center(
        child: Text(
          'Could not load artist suggestions. Continue with genres.',
          style: AppText.ui(13, color: p.muted),
          textAlign: TextAlign.center,
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.78,
      ),
      itemCount: suggestions.length,
      itemBuilder: (context, i) {
        final artist = suggestions[i];
        final on = selected.containsKey(artist.id);
        return Pressable(
          onTap: () => onToggle(artist),
          child: Column(
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: on ? p.accentText : Colors.transparent,
                      width: 2,
                    ),
                    boxShadow: on
                        ? [
                            BoxShadow(
                              color: p.accentText.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Artwork(
                    url: artist.imageUrl,
                    radius: 10,
                    icon: Icons.person_rounded,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppText.ui(
                  11.5,
                  weight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? p.accentText : p.fg,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GenreStep extends StatelessWidget {
  const _GenreStep({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final genre in TasteOnboardingScreen.genres)
            Pressable(
              onTap: () => onToggle(genre),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: selected.contains(genre)
                      ? p.accentText.withValues(alpha: 0.16)
                      : p.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: selected.contains(genre) ? p.accentText : p.border,
                  ),
                ),
                child: Text(
                  genre,
                  style: AppText.ui(
                    13.5,
                    weight: FontWeight.w600,
                    color: selected.contains(genre) ? p.accentText : p.fg,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
