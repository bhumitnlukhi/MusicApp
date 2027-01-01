import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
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
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/ribbon.dart';
import 'home_shell.dart';

const _minArtists = 5;

/// Each language in its own script, shown above the English name.
const _nativeNames = {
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

bool _isOffline(Object e) =>
    e is SocketException ||
    e is TimeoutException ||
    (e is DioException &&
        (e.error is SocketException ||
            e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout));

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

  /// Why the last load or search failed. Null while things work.
  Object? _loadError;
  Object? _searchError;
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
    setState(() {
      _loadingArtists = true;
      _loadError = null;
    });
    Object? failure;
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
        } catch (e) {
          failure = e;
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
          if (a.id.isNotEmpty &&
              a.name.isNotEmpty &&
              seenIds.add(a.id) &&
              seenNames.add(nameKey)) {
            orderedList.add(a);
          }
        }
      } catch (e) {
        failure = e;
      }
    } catch (e) {
      failure = e;
      debugPrint('Taste artist suggestions failed: $e');
    }
    if (!mounted || token != _loadToken) return;
    setState(() {
      _suggestions = orderedList;
      _loadError = orderedList.isEmpty ? failure : null;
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
        _searchError = null;
      });
      return;
    }
    setState(() {
      _searchQuery = q;
      _searchingArtists = true;
      _searchError = null;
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
        _searchError = e;
      });
    }
  }

  /// What the button says while the step is not complete, else null.
  String? get _missing => switch (_step) {
    0 => _languages.isEmpty ? 'Pick 1 language' : null,
    1 =>
      _artists.length < _minArtists
          ? 'Pick ${_minArtists - _artists.length} more'
          : null,
    _ => _genres.isEmpty ? 'Pick 1 genre' : null,
  };

  Future<void> _next() async {
    if (_missing != null) return;
    if (_step == 0) {
      setState(() => _step = 1);
      await _loadArtists();
      return;
    }
    if (_step == 1) {
      _toGenres();
      return;
    }
    await _finish();
  }

  /// Also the way past step 2 when no artists could be loaded.
  void _toGenres() {
    FocusScope.of(context).unfocus();
    setState(() => _step = 2);
  }

  Future<void> _finish() async {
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
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );
    } else {
      Navigator.of(context).pop(true);
    }
  }

  void _toggleLanguage(String language) {
    if (!_languages.contains(language) && _languages.length >= 3) {
      showSnack(context, '3 of 3. Tap one to change it.');
      return;
    }
    setState(() {
      if (!_languages.remove(language)) _languages.add(language);
    });
  }

  void _toggleArtist(ArtistSummary artist) {
    setState(() {
      if (_artists.remove(artist.id) == null) _artists[artist.id] = artist;
    });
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
    // Back goes to the previous step first, with every pick still there.
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _back();
      },
      child: ThemedScreen(
        child: Builder(
          builder: (context) => Scaffold(
            body: AppBackdrop(
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: _saving ? _building(context) : _quiz(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Shown while the answers are saved.
  Widget _building(BuildContext context) {
    final p = context.palette;
    final names = [for (final a in _artists.values) a.name];
    final more = names.length - 2;
    final from = switch (names.length) {
      0 => '',
      1 => ' from ${names[0]}',
      2 => ' from ${names[0]} and ${names[1]}',
      _ => ' from ${names[0]}, ${names[1]} and $more more',
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 220,
                height: 64,
                child: RibbonWave(
                  active: true,
                  period: const Duration(milliseconds: 1400),
                  builder: (context, phase, amplitude, repaint) => CustomPaint(
                    painter: RibbonPainter(
                      phase: phase,
                      amplitude: amplitude,
                      progress: 1,
                      rest: p.border,
                      thickness: 7,
                      waves: 2,
                      repaint: repaint,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Text(
                'Building your mix$from',
                textAlign: TextAlign.center,
                style: AppText.display(20, color: p.fg),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quiz(BuildContext context) {
    final p = context.palette;
    final missing = _missing;
    // Short screens and large text keep the chosen artists in the scroll area.
    final scaler = MediaQuery.textScalerOf(context);
    final roomForChips =
        MediaQuery.sizeOf(context).height >= 560 && scaler.scale(1) <= 1.4;
    final chips = _step == 1 && _artists.isNotEmpty
        ? _ChosenArtists(
            artists: _artists.values.toList(),
            onRemove: _toggleArtist,
          )
        : null;

    final (title, helper) = switch (_step) {
      0 => (
        'What do you listen to?',
        _languages.length >= 3
            ? '3 of 3. Tap one to change it.'
            : 'Pick up to 3 languages',
      ),
      1 => ('Who do you play most?', 'Pick $_minArtists or more'),
      // The engine searches with the first three picks only.
      _ => (
        'What fits your day?',
        'Pick at least 1. Your first 3 picks shape your mix.',
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              if (_step > 0) ...[
                GlassIconButton(
                  Icons.chevron_left_rounded,
                  tooltip: 'Back',
                  onTap: _back,
                ),
                const SizedBox(width: 12),
              ] else if (!widget.replaceWithHome) ...[
                GlassIconButton(
                  Icons.close_rounded,
                  tooltip: 'Close',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  '${_step + 1} of 3',
                  style: AppText.ui(
                    14,
                    weight: FontWeight.w600,
                    color: p.muted,
                  ),
                ),
              ),
              TextButton(
                onPressed: _skip,
                style: TextButton.styleFrom(foregroundColor: p.fg),
                child: const Text('Skip'),
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            // Each step starts at the top.
            key: ValueKey(_step),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                sliver: SliverList.list(
                  children: [
                    // Already large: growing it further would push the
                    // choices off the screen.
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: DisplayTitle(title),
                    ),
                    const SizedBox(height: 4),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        helper,
                        style: AppText.ui(15, color: p.muted),
                      ),
                    ),
                    if (!roomForChips && chips != null) ...[
                      const SizedBox(height: 12),
                      chips,
                    ],
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: switch (_step) {
                  0 => SliverToBoxAdapter(
                    child: _LanguageStep(
                      selected: _languages,
                      onToggle: _toggleLanguage,
                    ),
                  ),
                  1 => _ArtistStep(
                    loading: _loadingArtists,
                    searching: _searchingArtists,
                    searchQuery: _searchQuery,
                    searchController: _searchController,
                    suggestions: _suggestions,
                    searchResults: _searchResults,
                    loadError: _loadError,
                    searchError: _searchError,
                    selected: _artists,
                    onSearchChanged: _onArtistSearchChanged,
                    onRetryLoad: _loadArtists,
                    onRetrySearch: () =>
                        unawaited(_performArtistSearch(_searchQuery)),
                    onSkipStep: _toGenres,
                    onToggle: _toggleArtist,
                  ),
                  _ => SliverToBoxAdapter(
                    child: _GenreStep(
                      selected: _genres,
                      onToggle: (genre) => setState(() {
                        if (!_genres.remove(genre)) _genres.add(genre);
                      }),
                    ),
                  ),
                },
              ),
            ],
          ),
        ),
        if (roomForChips && chips != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: chips,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: missing == null ? _next : null,
            child: Text(
              missing ??
                  switch (_step) {
                    2 =>
                      widget.replaceWithHome
                          ? 'Build my first mix'
                          : 'Update my mix',
                    _ => 'Continue',
                  },
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}

class _LanguageStep extends StatelessWidget {
  const _LanguageStep({required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final full = selected.length >= 3;

    Widget tile(String language) {
      final on = selected.contains(language);
      final quiet = full && !on;
      return Semantics(
        button: true,
        selected: on,
        child: GlassCard(
          selected: on,
          onTap: () => onToggle(language),
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nativeNames[language] ?? language,
                        style: AppText.ui(
                          16,
                          weight: FontWeight.w600,
                          color: quiet ? p.muted : p.fg,
                        ),
                      ),
                      Text(
                        MusicLanguages.label(language),
                        style: AppText.ui(13, color: p.muted),
                      ),
                    ],
                  ),
                ),
                if (on)
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: p.accentText,
                    size: 24,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // One column when large text would not fit in half the width.
        final columns =
            constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                240
            ? 1
            : 2;
        const all = MusicLanguages.supported;
        return Column(
          spacing: 8,
          children: [
            for (var i = 0; i < all.length; i += columns)
              IntrinsicHeight(
                child: Row(
                  spacing: 8,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++)
                      Expanded(
                        child: j < all.length ? tile(all[j]) : const SizedBox(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Chosen artists, each removable with one tap.
class _ChosenArtists extends StatelessWidget {
  const _ChosenArtists({required this.artists, required this.onRemove});

  final List<ArtistSummary> artists;
  final ValueChanged<ArtistSummary> onRemove;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: 8,
      children: [
        // Newest first, so the latest pick is in view.
        for (final artist in artists.reversed)
          Tooltip(
            message: 'Remove ${artist.name}',
            child: GlassChip(
              label: artist.name,
              icon: Icons.close_rounded,
              selected: false,
              onTap: () => onRemove(artist),
            ),
          ),
      ],
    ),
  );
}

/// Search field, then the artist grid or its loading, empty and error states.
class _ArtistStep extends StatelessWidget {
  const _ArtistStep({
    required this.loading,
    required this.searching,
    required this.searchQuery,
    required this.searchController,
    required this.suggestions,
    required this.searchResults,
    required this.loadError,
    required this.searchError,
    required this.selected,
    required this.onSearchChanged,
    required this.onRetryLoad,
    required this.onRetrySearch,
    required this.onSkipStep,
    required this.onToggle,
  });

  final bool loading;
  final bool searching;
  final String searchQuery;
  final TextEditingController searchController;
  final List<ArtistSummary> suggestions;
  final List<ArtistSummary> searchResults;
  final Object? loadError;
  final Object? searchError;
  final Map<String, ArtistSummary> selected;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onRetryLoad;
  final VoidCallback onRetrySearch;
  final VoidCallback onSkipStep;
  final ValueChanged<ArtistSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final query = searchQuery.isNotEmpty;
    final list = query ? searchResults : suggestions;
    final error = query ? searchError : loadError;

    final Widget body;
    if (query ? searching : loading) {
      body = const SliverToBoxAdapter(child: LoadingView());
    } else if (list.isEmpty && (error != null || !query)) {
      body = SliverToBoxAdapter(
        child: _Problem(
          offline: error != null && _isOffline(error),
          onRetry: query ? onRetrySearch : onRetryLoad,
          onSkipStep: onSkipStep,
        ),
      );
    } else if (list.isEmpty) {
      body = SliverToBoxAdapter(
        child: MessageView(
          icon: Icons.search_off_rounded,
          title: 'No artists found for "$searchQuery"',
          subtitle: 'Try another spelling.',
        ),
      );
    } else {
      final columns = MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 2 : 3;
      body = SliverList.builder(
        itemCount: (list.length / columns).ceil(),
        itemBuilder: (context, row) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              for (var i = row * columns; i < (row + 1) * columns; i++)
                Expanded(
                  child: i < list.length
                      ? _ArtistTile(
                          artist: list[i],
                          selected: selected.containsKey(list[i].id),
                          onTap: () => onToggle(list[i]),
                        )
                      : const SizedBox(),
                ),
            ],
          ),
        ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              textInputAction: TextInputAction.search,
              style: AppText.ui(15, color: p.fg),
              decoration: InputDecoration(
                hintText: 'Search any artist',
                prefixIcon: Icon(Icons.search_rounded, color: p.muted),
                suffixIcon: query
                    ? IconButton(
                        tooltip: 'Clear',
                        icon: Icon(Icons.close_rounded, color: p.muted),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),
        body,
      ],
    );
  }
}

/// Artists could not be loaded: retry, or go on without them.
class _Problem extends StatelessWidget {
  const _Problem({
    required this.offline,
    required this.onRetry,
    required this.onSkipStep,
  });

  final bool offline;
  final VoidCallback onRetry;
  final VoidCallback onSkipStep;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(
            offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
            size: 36,
            color: p.muted,
          ),
          const SizedBox(height: 12),
          Text(
            offline ? 'No internet' : "Couldn't load artists",
            textAlign: TextAlign.center,
            style: AppText.display(18, color: p.fg),
          ),
          const SizedBox(height: 4),
          Text(
            'You can pick artists later in Settings.',
            textAlign: TextAlign.center,
            style: AppText.ui(15, color: p.muted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onSkipStep,
            child: const Text('Skip this step'),
          ),
        ],
      ),
    );
  }
}

class _ArtistTile extends StatelessWidget {
  const _ArtistTile({
    required this.artist,
    required this.selected,
    required this.onTap,
  });

  final ArtistSummary artist;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? p.accentText : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Artwork(
                        url: artist.imageUrl,
                        circle: true,
                        icon: Icons.person_rounded,
                      ),
                    ),
                  ),
                  if (selected)
                    Align(
                      alignment: Alignment.topRight,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: p.accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: p.onAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              artist.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppText.ui(
                13,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? p.accentText : p.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GenreStep extends StatelessWidget {
  const _GenreStep({required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final genre in TasteOnboardingScreen.genres)
        GlassChip(
          label: genre,
          selected: selected.contains(genre),
          onTap: () => onToggle(genre),
        ),
    ],
  );
}
