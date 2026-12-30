import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../personalization/languages.dart';
import '../../recommendation/controller.dart';
import '../../personalization/personalization_controller.dart';
import '../../recommendation/models.dart';
import '../../search/text_match.dart';
import '../../state/library_controller.dart';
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
  List<ArtistSummary> _searchResults = const [];
  String _searchQuery = '';
  bool _loadingArtists = false;
  bool _searchingArtists = false;
  bool _saving = false;
  Timer? _searchDebounce;

  /// Newest suggestion load and newest search. Older answers are ignored.
  int _loadToken = 0;
  int _searchToken = 0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final existing = context.read<RecommendationController>().tasteProfile;
      setState(() {
        _languages.addAll(existing.languages);
        _genres.addAll(existing.genres);
        // A retake starts from the last answers, without photos until the
        // suggestions load.
        for (final (i, id) in existing.artistIds.indexed) {
          if (i >= existing.artistNames.length) break;
          _artists[id] = ArtistSummary(
            id: id,
            name: existing.artistNames[i],
            imageUrl: '',
          );
        }
      });
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadArtists() async {
    if (_languages.isEmpty) return;
    final token = ++_loadToken;
    setState(() => _loadingArtists = true);
    final repo = context.read<MusicRepository>();
    final orderedList = <ArtistSummary>[];
    final seenIds = <String>{};
    final seenNames = <String>{};

    try {
      final topArtistNames = MusicLanguages.topArtistsFor(_languages.toList());

      // 1. Fetch top curated artists preserving exact priority list order
      final artistFutures = topArtistNames.map((name) async {
        try {
          return artistNamed(name, await repo.searchArtists(name, limit: 5));
        } catch (_) {
          return null;
        }
      });

      final results = await Future.wait(artistFutures);
      for (final artist in results) {
        if (artist != null && artist.id.isNotEmpty && artist.name.isNotEmpty) {
          final nameKey = artist.name.toLowerCase().trim();
          if (seenIds.add(artist.id) && seenNames.add(nameKey)) {
            orderedList.add(artist);
          }
        }
      }

      // 2. Supplement with artists from localized home feed at the end
      try {
        final feed = await repo.homeFeed(_languages.toList());
        for (final a in feed.artists) {
          final nameKey = a.name.toLowerCase().trim();
          if (a.id.isNotEmpty && a.name.isNotEmpty && seenIds.add(a.id) && seenNames.add(nameKey)) {
            orderedList.add(a);
          }
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('Taste artist suggestions failed: $e');
    }
    if (!mounted || token != _loadToken) return;
    setState(() {
      _suggestions = orderedList;
      _loadingArtists = false;
    });
  }

  void _onArtistSearchChanged(String query) {
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      unawaited(_performArtistSearch(''));
      return;
    }
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_performArtistSearch(query)),
    );
  }

  Future<void> _performArtistSearch(String query) async {
    if (!mounted) return;
    final token = ++_searchToken;
    final q = query.trim();
    if (q.isEmpty) {
      setState(() {
        _searchQuery = '';
        _searchResults = const [];
        _searchingArtists = false;
      });
      return;
    }
    setState(() {
      _searchQuery = q;
      _searchingArtists = true;
    });
    try {
      final repo = context.read<MusicRepository>();
      final hits = await repo.searchArtists(q, limit: 18);
      if (!mounted || token != _searchToken) return;
      setState(() {
        // Joint credits are not a person to follow.
        _searchResults = [
          for (final a in hits)
            if (a.id.isNotEmpty && !a.name.contains(RegExp(r'[,|]'))) a,
        ];
        _searchingArtists = false;
      });
    } catch (e) {
      debugPrint('Artist search error: $e');
      if (!mounted || token != _searchToken) return;
      setState(() {
        _searchResults = const [];
        _searchingArtists = false;
      });
      showSnack(context, "Couldn't search. Check your connection.");
    }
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
    final library = context.read<LibraryController>();
    try {
      await context.read<RecommendationController>().completeTasteOnboarding(
        profile,
      );
      if (widget.replaceWithHome) await library.completeOnboarding();
    } catch (e) {
      debugPrint('Saving the taste quiz failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, "Couldn't save your picks. Try again.");
      return;
    }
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

  void _back() {
    FocusScope.of(context).unfocus();
    setState(() => _step--);
  }

  Future<void> _skip() async {
    if (widget.replaceWithHome) {
      final library = context.read<LibraryController>();
      final settings = context.read<PersonalizationController?>();
      // Languages already picked are worth keeping even without the rest.
      if (_languages.isNotEmpty) {
        await settings?.setManualLanguages(_languages.toList());
      }
      await library.completeOnboarding();
      if (!mounted) return;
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

    // Back goes to the previous step first, with every pick still there.
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _back();
      },
      child: ThemedScreen(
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
                    if (_step > 0)
                      IconBtn(
                        Icons.arrow_back_rounded,
                        tooltip: 'Back',
                        onTap: _saving ? null : _back,
                      )
                    else if (!widget.replaceWithHome)
                      IconBtn(
                        Icons.close_rounded,
                        tooltip: 'Close',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                    const Expanded(
                      child: ScreenLabel('TASTE // PERSONALIZE'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _skip,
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
                  // Short steps start under the header, not mid-screen.
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, ?current],
                  ),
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
                        searching: _searchingArtists,
                        searchQuery: _searchQuery,
                        searchController: _searchController,
                        suggestions: _suggestions,
                        searchResults: _searchResults,
                        selected: _artists,
                        onSearchChanged: _onArtistSearchChanged,
                        onRetry: _loadArtists,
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
    required this.searching,
    required this.searchQuery,
    required this.searchController,
    required this.suggestions,
    required this.searchResults,
    required this.selected,
    required this.onSearchChanged,
    required this.onRetry,
    required this.onToggle,
  });

  final bool loading;
  final bool searching;
  final String searchQuery;
  final TextEditingController searchController;
  final List<ArtistSummary> suggestions;
  final List<ArtistSummary> searchResults;
  final Map<String, ArtistSummary> selected;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onRetry;
  final ValueChanged<ArtistSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final displayList = searchQuery.isNotEmpty ? searchResults : suggestions;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.border),
            ),
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              style: AppText.ui(14, color: p.fg),
              decoration: InputDecoration(
                hintText: 'Search any artist...',
                hintStyle: AppText.ui(13.5, color: p.muted),
                prefixIcon: Icon(Icons.search_rounded, color: p.muted, size: 20),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close_rounded, color: p.muted, size: 18),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                searchQuery.isNotEmpty
                    ? 'SEARCH RESULTS'
                    : 'TOP LANGUAGE ARTISTS',
                style: AppText.ui(11, weight: FontWeight.w700, color: p.muted),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: selected.length >= 5
                      ? p.accentText.withValues(alpha: 0.18)
                      : p.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected.length >= 5 ? p.accentText : p.border,
                  ),
                ),
                child: Text(
                  selected.length >= 5
                      ? '${selected.length} selected'
                      : '${selected.length} of 5 selected',
                  style: AppText.ui(
                    11,
                    weight: FontWeight.w600,
                    color: selected.length >= 5 ? p.accentText : p.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: loading || searching
              ? const Center(child: CircularProgressIndicator())
              : displayList.isEmpty
                  ? searchQuery.isNotEmpty
                        ? Center(
                            child: Text(
                              'No artists found for "$searchQuery"',
                              style: AppText.ui(13, color: p.muted),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : SingleChildScrollView(
                            child: MessageView(
                              icon: Icons.wifi_off_rounded,
                              title: "Couldn't load artists",
                              subtitle: 'Check your connection, or skip for now.',
                              actionLabel: 'Retry',
                              onAction: onRetry,
                            ),
                          )
                  : GridView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: displayList.length,
                      itemBuilder: (context, i) {
                        final artist = displayList[i];
                        final on = selected.containsKey(artist.id);
                        return Pressable(
                          onTap: () => onToggle(artist),
                          child: Column(
                            children: [
                              Expanded(
                                child: Stack(
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: on
                                              ? p.accentText
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                        boxShadow: on
                                            ? [
                                                BoxShadow(
                                                  color: p.accentText
                                                      .withValues(alpha: 0.35),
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
                                    if (on)
                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: p.accentText,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                      ),
                                  ],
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
                                  weight:
                                      on ? FontWeight.w700 : FontWeight.w500,
                                  color: on ? p.accentText : p.fg,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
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
    return SingleChildScrollView(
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
