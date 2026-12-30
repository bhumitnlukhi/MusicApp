import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/music_repository.dart';
import '../../personalization/location_source.dart';
import '../../personalization/personalization_controller.dart';
import '../../recommendation/controller.dart';
import '../../state/home_controller.dart';
import '../../state/in_app_review_controller.dart';
import '../../state/library_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/mood_picker_sheet.dart';
import '../widgets/motion.dart';
import '../widgets/track_tile.dart';

/// Home tab (dark): single unified filter bar, rededigned hero carousel,
/// personalized glass banners, and highly optimized decoupled section rendering.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _scrollController = ScrollController();
  String _lastSelection = 'All';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTopIfNeeded(String currentSelection) {
    if (_lastSelection != currentSelection) {
      _lastSelection = currentSelection;
      if (_scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((c) => c.isPlaying);
    final greeting = context.select<HomeController, String>((h) => h.greeting);
    final activeSel = context.select<HomeController, String>((h) => h.activeSelection);
    final isOverview = activeSel == 'All' || activeSel == 'Overview' || activeSel.isEmpty;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scrollToTopIfNeeded(activeSel);
        try {
          final reviewCtrl = context.read<InAppReviewController?>();
          if (reviewCtrl != null && reviewCtrl.shouldPrompt) {
            unawaited(reviewCtrl.triggerNativeReview());
          }
        } catch (_) {}
      }
    });

    return ThemedScreen(
      dark: true,
      child: Scaffold(
        body: Stack(
          children: [
            // Ambient mood glow behind the header.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 440,
              child: MoodBackdrop(intensity: 0.6, animate: playing),
            ),
            SafeArea(
              bottom: false,
              child: RefreshIndicator(
                color: context.palette.accent,
                backgroundColor: context.palette.surface,
                onRefresh: () =>
                    context.read<HomeController>().refresh(force: true),
                child: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    SliverToBoxAdapter(
                      child: ScreenHeader(
                        label: '01',
                        title: greeting,
                        actions: [
                          IconBtn(
                            Icons.search_rounded,
                            tooltip: 'Search',
                            onTap: widget.onOpenSearch,
                          ),
                          IconBtn(
                            Icons.settings_rounded,
                            tooltip: 'Settings',
                            onTap: context.openSettings,
                          ),
                        ],
                      ),
                    ),
                    const SliverToBoxAdapter(
                      child: _UnifiedFilterBar(),
                    ),
                    SliverToBoxAdapter(
                      child: AnimatedSwitcher(
                        duration: Motion.slow,
                        switchInCurve: Motion.decelerate,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: child,
                        ),
                        child: isOverview
                            ? const _AllContent(key: ValueKey('all'))
                            : _FilteredTracks(
                                key: ValueKey(activeSel),
                                mix: context
                                        .read<HomeController>()
                                        .filters[activeSel] ??
                                    Catalog.discoverFilters[activeSel] ??
                                    Mix(
                                      id: 'filter_$activeSel',
                                      title: activeSel,
                                      subtitle: 'Curated $activeSel songs',
                                      queries: [activeSel],
                                    ),
                              ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Single consolidated filter bar combining Category/Vibe pills,
/// a Language filter dropdown, and a Mood Radio trigger.
class _UnifiedFilterBar extends StatelessWidget {
  const _UnifiedFilterBar();

  static const categories = [
    'Overview',
    '🔥 Trending',
    '✨ For You',
    '📊 Charts',
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final home = context.watch<HomeController>();
    final active = home.activeSelection;
    final selectedLang = home.selectedLanguageFilter;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            // Language Selection Pill
            Pressable(
              onTap: () => _LanguageBottomSheet.show(context),
              tilt: 0,
              scale: 0.96,
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: selectedLang == 'All'
                      ? p.surface
                      : p.accentText.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selectedLang == 'All' ? p.border : p.accentText,
                    width: selectedLang == 'All' ? 1.0 : 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.language_rounded,
                      size: 15,
                      color: selectedLang == 'All' ? p.muted : p.accentText,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      selectedLang == 'All' ? 'Languages' : selectedLang,
                      style: AppText.ui(
                        12,
                        weight: selectedLang == 'All' ? FontWeight.w500 : FontWeight.w700,
                        color: selectedLang == 'All' ? p.fg : p.accentText,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: selectedLang == 'All' ? p.muted : p.accentText,
                    ),
                  ],
                ),
              ),
            ),

            // Mood Radio Trigger Pill
            Pressable(
              onTap: () => MoodPickerSheet.show(context),
              tilt: 0,
              scale: 0.96,
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 14, color: p.accentText),
                    const SizedBox(width: 6),
                    Text(
                      'Mood Radio',
                      style: AppText.ui(12, weight: FontWeight.w600, color: p.fg),
                    ),
                  ],
                ),
              ),
            ),

            // Category & Vibe Pills
            for (final cat in categories) ...[
              Builder(
                builder: (context) {
                  final rawName = cat.replaceAll(RegExp(r'^[^\w\s]+'), '').trim();
                  final isSelected = active.toLowerCase() == rawName.toLowerCase() ||
                      (rawName == 'Overview' && (active == 'All' || active == 'Overview' || active.isEmpty));
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: () => home.setSelection(rawName == 'Overview' ? 'All' : rawName),
                      tilt: 0,
                      scale: 0.96,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? p.accentText.withValues(alpha: 0.18)
                              : p.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected ? p.accentText : p.border,
                            width: isSelected ? 1.2 : 1.0,
                          ),
                        ),
                        child: Text(
                          cat,
                          style: AppText.ui(
                            12,
                            weight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? p.accentText : p.fg,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Quick language filter modal sheet.
class _LanguageBottomSheet extends StatelessWidget {
  const _LanguageBottomSheet();

  static const languages = [
    'All',
    'Hindi',
    'English',
    'Gujarati',
    'Punjabi',
    'Tamil',
    'Telugu',
    'Marathi',
    'Bhojpuri',
  ];

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const _LanguageBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final home = context.watch<HomeController>();
    final current = home.selectedLanguageFilter;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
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
                color: p.muted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.language_rounded, color: p.accentText, size: 20),
              const SizedBox(width: 8),
              Text(
                'Filter by Music Language',
                style: AppText.ui(16, weight: FontWeight.w700, color: p.fg),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.openLanguages();
                },
                child: Text('Settings', style: AppText.ui(13, color: p.accentText, weight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final lang in languages) ...[
                Pressable(
                  onTap: () {
                    home.selectedLanguageFilter = lang;
                    Navigator.pop(context);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: current.toLowerCase() == lang.toLowerCase()
                          ? p.accentText.withValues(alpha: 0.2)
                          : p.bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: current.toLowerCase() == lang.toLowerCase()
                            ? p.accentText
                            : p.border,
                        width: current.toLowerCase() == lang.toLowerCase() ? 1.4 : 1.0,
                      ),
                    ),
                    child: Text(
                      lang,
                      style: AppText.ui(
                        13,
                        weight: current.toLowerCase() == lang.toLowerCase()
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: current.toLowerCase() == lang.toLowerCase()
                            ? p.accentText
                            : p.fg,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AllContent extends StatelessWidget {
  const _AllContent({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TasteBanner(),
        _RegionPrompt(),
        _FeaturedSection(),
        _TrendingSection(),
        _RecentlyPlayedSection(),
        _PickedForYouSection(),
        _DynamicMixesSection(),
        _BecausePlayedSection(),
        _BecauseSearchedSection(),
        _ChartsSection(),
        _AlbumsSection(),
        _YourMixesSection(),
        _ArtistsSection(),
        _EditorsPicksSection(),
      ],
    );
  }
}

class _FeaturedSection extends StatelessWidget {
  const _FeaturedSection();

  @override
  Widget build(BuildContext context) {
    final mixes = context.select<HomeController, List<Mix>>(
      (h) => [h.hero, ...h.mixes],
    );
    if (mixes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _FeaturedCarousel(mixes: mixes),
    );
  }
}

class _TrendingSection extends StatelessWidget {
  const _TrendingSection();

  @override
  Widget build(BuildContext context) {
    final trending = context.select<HomeController, List<Track>>(
      (h) => h.trending,
    );
    if (trending.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('🔥 Trending Now'),
        _SongRow(tracks: trending, sectionId: 'trending', showTags: true),
      ],
    );
  }
}

class _RecentlyPlayedSection extends StatelessWidget {
  const _RecentlyPlayedSection();

  @override
  Widget build(BuildContext context) {
    final recent = context.select<LibraryController, List<Track>>(
      (l) => l.recent,
    );
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Recently Played'),
        _CardRow(
          itemCount: recent.length,
          itemBuilder: (context, i) => _SquareCard(
            imageUrl: recent[i].imageUrl,
            title: recent[i].title,
            caption: recent[i].artist,
            onTap: () => context.read<PlayerController>().playTracks(
              recent,
              index: i,
            ),
          ),
        ),
      ],
    );
  }
}

class _PickedForYouSection extends StatelessWidget {
  const _PickedForYouSection();

  @override
  Widget build(BuildContext context) {
    final picked = context.select<HomeController, List<Track>>((h) => h.picked);
    final sel = context.select<HomeController, String>((h) => h.activeSelection);
    if (picked.isEmpty) return const SizedBox.shrink();

    final pickedTitle = (sel == 'All' || sel == 'Overview')
        ? 'Picked For You'
        : '$sel Picks';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(pickedTitle),
        _SongRow(tracks: picked, sectionId: 'picked_for_you', showTags: true),
      ],
    );
  }
}

class _DynamicMixesSection extends StatelessWidget {
  const _DynamicMixesSection();

  @override
  Widget build(BuildContext context) {
    final mixes = context.select<HomeController, List<HomeSongs>>((h) => h.dynamicMixes);
    if (mixes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final mix in mixes) ...[
          SectionHeader(mix.title),
          _SongRow(tracks: mix.tracks, sectionId: 'mix_${mix.title}'),
        ],
      ],
    );
  }
}

class _BecausePlayedSection extends StatelessWidget {
  const _BecausePlayedSection();

  @override
  Widget build(BuildContext context) {
    final played = context.select<HomeController, HomeSongs?>((h) => h.becausePlayed);
    if (played == null || played.tracks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(played.title),
        _SongRow(tracks: played.tracks, sectionId: 'because_played'),
      ],
    );
  }
}

class _BecauseSearchedSection extends StatelessWidget {
  const _BecauseSearchedSection();

  @override
  Widget build(BuildContext context) {
    final searched = context.select<HomeController, HomeSongs?>((h) => h.becauseSearched);
    if (searched == null || searched.tracks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(searched.title),
        _SongRow(tracks: searched.tracks, sectionId: 'because_searched'),
      ],
    );
  }
}

class _ChartsSection extends StatelessWidget {
  const _ChartsSection();

  @override
  Widget build(BuildContext context) {
    final charts = context.select<HomeController, List<PlaylistSummary>>((h) => h.charts);
    if (charts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Top Charts'),
        _PlaylistRow(playlists: charts),
      ],
    );
  }
}

class _AlbumsSection extends StatelessWidget {
  const _AlbumsSection();

  @override
  Widget build(BuildContext context) {
    final albums = context.select<HomeController, List<AlbumSummary>>((h) => h.albums);
    if (albums.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('New Releases'),
        _AlbumRow(albums: albums),
      ],
    );
  }
}

class _YourMixesSection extends StatelessWidget {
  const _YourMixesSection();

  @override
  Widget build(BuildContext context) {
    final mixes = context.select<HomeController, List<Mix>>((h) => h.mixes);
    final hasRecent = context.select<LibraryController, bool>((l) => l.recent.isNotEmpty);
    if (mixes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(hasRecent ? 'Your Mixes' : 'Made For You'),
        _CardRow(
          itemCount: mixes.length,
          itemBuilder: (context, i) {
            final mix = mixes[i];
            return _SquareCard(
              imageUrl: null,
              mix: mix,
              title: mix.title,
              caption: 'Playlist',
              onTap: () => context.openMix(mix),
            );
          },
        ),
      ],
    );
  }
}

class _ArtistsSection extends StatelessWidget {
  const _ArtistsSection();

  @override
  Widget build(BuildContext context) {
    final artists = context.select<HomeController, List<ArtistSummary>>((h) => h.artists);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Artists For You'),
        artists.isEmpty
            ? const _PopularArtists()
            : _ArtistRow(artists: artists),
      ],
    );
  }
}

class _EditorsPicksSection extends StatelessWidget {
  const _EditorsPicksSection();

  @override
  Widget build(BuildContext context) {
    final playlists = context.select<HomeController, List<PlaylistSummary>>((h) => h.playlists);
    if (playlists.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader("Editor's Picks"),
        _PlaylistRow(playlists: playlists),
      ],
    );
  }
}

/// Redesigned glassmorphic taste prompt card.
class _TasteBanner extends StatelessWidget {
  const _TasteBanner();

  @override
  Widget build(BuildContext context) {
    final reco = context.watch<RecommendationController>();
    if (!reco.showTasteBanner) return const SizedBox.shrink();
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              p.accent.withValues(alpha: 0.15),
              p.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: p.accentText.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.auto_awesome_rounded, color: p.accentText, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Personalize Your Taste',
                    style: AppText.ui(13.5, weight: FontWeight.w700, color: p.fg),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pick artists & languages for custom daily mixes.',
                    style: AppText.ui(11.5, color: p.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              children: [
                Pressable(
                  onTap: () => context.openTasteOnboarding(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.accentText,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Tune',
                      style: AppText.ui(12, weight: FontWeight.w700, color: Colors.black),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: reco.dismissTasteBanner,
                  child: Icon(Icons.close_rounded, size: 18, color: p.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Redesigned glassmorphic regional location prompt card.
class _RegionPrompt extends StatelessWidget {
  const _RegionPrompt();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<PersonalizationController>();
    if (!settings.shouldOfferRegion) return const SizedBox.shrink();
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              p.surface,
              p.accent.withValues(alpha: 0.12),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.near_me_rounded, color: p.accentText, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Music from your region',
                    style: AppText.ui(13.5, weight: FontWeight.w700, color: p.fg),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Discover state language hits nearby.',
                    style: AppText.ui(11.5, color: p.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              children: [
                Pressable(
                  onTap: () async {
                    final status = await settings.setUseRegion(true);
                    if (!context.mounted || status == LocationStatus.ok) return;
                    unawaited(settings.dismissRegionPrompt());
                    showSnack(context, 'You can turn this on in Music Languages');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.accentText,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Allow',
                      style: AppText.ui(12, weight: FontWeight.w700, color: Colors.black),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: settings.dismissRegionPrompt,
                  child: Icon(Icons.close_rounded, size: 18, color: p.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.tracks,
    this.sectionId = 'discover',
    this.showTags = false,
  });

  final List<Track> tracks;
  final String sectionId;
  final bool showTags;

  @override
  Widget build(BuildContext context) {
    final reco = context.watch<RecommendationController>();
    final shown = tracks.take(16).toList();
    return _CardRow(
      itemCount: shown.length,
      itemBuilder: (context, i) {
        final track = shown[i];
        final explanation = showTags ? reco.explanationFor(track.id) : null;
        final tag = explanation?.explainabilityTag;
        return _SquareCard(
          imageUrl: track.imageUrl,
          title: track.title,
          caption: track.artist,
          tag: tag,
          onTap: () {
            reco.recordImpression(
              track.id,
              sectionId,
              wasPlayed: true,
            );
            context.read<PlayerController>().playTracks(shown, index: i);
          },
        );
      },
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.playlists});

  final List<PlaylistSummary> playlists;

  @override
  Widget build(BuildContext context) {
    final shown = playlists.take(12).toList();
    return _CardRow(
      itemCount: shown.length,
      itemBuilder: (context, i) => _SquareCard(
        imageUrl: shown[i].imageUrl,
        title: shown[i].title,
        caption: shown[i].count == null
            ? 'Playlist'
            : '${shown[i].count} songs',
        onTap: () => context.openCatalogPlaylist(shown[i]),
      ),
    );
  }
}

class _AlbumRow extends StatelessWidget {
  const _AlbumRow({required this.albums});

  final List<AlbumSummary> albums;

  @override
  Widget build(BuildContext context) {
    final shown = albums.take(12).toList();
    return _CardRow(
      itemCount: shown.length,
      itemBuilder: (context, i) => _SquareCard(
        imageUrl: shown[i].imageUrl,
        title: shown[i].title,
        caption: shown[i].artist.isEmpty ? 'Album' : shown[i].artist,
        onTap: () => context.openAlbum(shown[i].id),
      ),
    );
  }
}

class _ArtistRow extends StatelessWidget {
  const _ArtistRow({required this.artists});

  final List<ArtistSummary> artists;

  @override
  Widget build(BuildContext context) {
    final shown = artists.take(14).toList();
    return SizedBox(
      height: ArtistCircle.rowHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: shown.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, i) => ArtistCircle(artist: shown[i]),
      ),
    );
  }
}

/// Horizontal row of [_SquareCard]s, tall enough for large fonts.
class _CardRow extends StatelessWidget {
  const _CardRow({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _SquareCard.size + 56,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          clipBehavior: Clip.none,
          itemCount: itemCount,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: itemBuilder,
        ),
      );
}

/// Featured mixes as a cover-flow: the centered card faces you, the cards on
/// either side turn away in 3D. Auto-advances until you touch it.
class _FeaturedCarousel extends StatefulWidget {
  const _FeaturedCarousel({required this.mixes});

  final List<Mix> mixes;

  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel> {
  final _controller = PageController(viewportFraction: 0.86);
  Timer? _auto;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _restartAuto();
  }

  void _restartAuto() {
    _auto?.cancel();
    _auto = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!_controller.hasClients ||
          !TickerMode.getValuesNotifier(context).value.enabled) {
        return;
      }
      _controller.animateToPage(
        (_page + 1) % widget.mixes.length,
        duration: const Duration(milliseconds: 640),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxWidth * 0.86 / 1.75;
        return Column(
          children: [
            SizedBox(
              height: height,
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  if (n.dragDetails != null) _restartAuto();
                  return false;
                },
                child: PageView.builder(
                  controller: _controller,
                  clipBehavior: Clip.none,
                  itemCount: widget.mixes.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => AnimatedBuilder(
                    animation: _controller,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _HeroMixCard(mix: widget.mixes[i], index: i),
                    ),
                    builder: (context, child) {
                      final page = _controller.hasClients &&
                              _controller.position.haveDimensions
                          ? _controller.page!
                          : _page.toDouble();
                      final delta = (i - page).clamp(-1.5, 1.5);
                      final s = 1 - delta.abs() * 0.05;
                      return Transform(
                        alignment: delta > 0
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        filterQuality: FilterQuality.low,
                        transform: Motion.perspective()
                          ..rotateY(-delta * 0.25)
                          ..scaleByDouble(s, s, 1, 1),
                        child: RepaintBoundary(child: child),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Page dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.mixes.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? p.accent
                          : p.fg.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Redesigned glassmorphic Hero Mix card.
class _HeroMixCard extends StatelessWidget {
  const _HeroMixCard({required this.mix, required this.index});

  final Mix mix;
  final int index;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final p = context.palette;
    return Pressable(
      onTap: () => context.openMix(mix),
      scale: 0.97,
      tilt: 0.06,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MixCover(mix: mix),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color.lerp(
                        Colors.black,
                        p.accentDeep,
                        0.55,
                      )!.withValues(alpha: 0.95),
                      Colors.black.withValues(alpha: 0.7),
                      Colors.black.withValues(alpha: 0.2),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 72, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.accentText.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: p.accentText.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        index == 0 ? 'FEATURED MIX' : 'DAILY MIX 0$index',
                        style: AppText.ui(9.5, weight: FontWeight.w800, color: p.accentText),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      flex: 3,
                      child: DisplayTitle(
                        mix.title,
                        size: 32,
                        color: AppColors.paper,
                        maxLines: 2,
                      ),
                    ),
                    const Spacer(),
                    if (mix.subtitle.isNotEmpty)
                      Text(
                        mix.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(
                          11.5,
                          color: AppColors.paper.withValues(alpha: 0.85),
                          height: 1.35,
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                right: 16,
                bottom: 16,
                child: RoundPlayButton(
                  style: PlayButtonStyle.lime,
                  size: 46,
                  onTap: () async {
                    final player = context.read<PlayerController>();
                    try {
                      player.playTracks(await repo.mixTracks(mix));
                    } catch (_) {
                      if (context.mounted) {
                        showSnack(context, "Couldn't load ${mix.title}");
                      }
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cover for a [Mix] with instant static memory caching.
class MixCover extends StatefulWidget {
  const MixCover({super.key, required this.mix, this.size});

  final Mix mix;
  final double? size;

  static final Map<String, String> _coverCache = {};

  @override
  State<MixCover> createState() => _MixCoverState();
}

class _MixCoverState extends State<MixCover> {
  Future<List<Track>>? _tracks;

  @override
  void initState() {
    super.initState();
    _checkCache();
  }

  void _checkCache() {
    if (!MixCover._coverCache.containsKey(widget.mix.id)) {
      _tracks = context.read<MusicRepository>().mixTracks(widget.mix);
    }
  }

  @override
  void didUpdateWidget(MixCover old) {
    super.didUpdateWidget(old);
    if (old.mix.id != widget.mix.id) {
      _checkCache();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cachedUrl = MixCover._coverCache[widget.mix.id];
    if (cachedUrl != null) {
      return Artwork(
        url: cachedUrl,
        size: widget.size,
        radius: 0,
        icon: Icons.queue_music_rounded,
      );
    }

    return FutureBuilder<List<Track>>(
      future: _tracks,
      builder: (context, snap) {
        final url = snap.data?.firstOrNull?.imageUrl;
        if (url != null && url.isNotEmpty) {
          MixCover._coverCache[widget.mix.id] = url;
        }
        return Artwork(
          url: url ?? '',
          size: widget.size,
          radius: 0,
          icon: Icons.queue_music_rounded,
        );
      },
    );
  }
}

class _SquareCard extends StatelessWidget {
  const _SquareCard({
    required this.imageUrl,
    required this.title,
    required this.caption,
    required this.onTap,
    this.mix,
    this.tag,
  });

  final String? imageUrl;
  final Mix? mix;
  final String title;
  final String caption;
  final VoidCallback onTap;
  final String? tag;

  static const size = 124.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: size,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    mix != null
                        ? MixCover(mix: mix!, size: size)
                        : Artwork(url: imageUrl!, size: size, radius: 0),
                    if (tag != null && tag!.isNotEmpty)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: p.accentText.withValues(alpha: 0.5),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            tag!,
                            style: AppText.ui(9, weight: FontWeight.w700, color: p.accentText),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.ui(12.5, weight: FontWeight.w600, color: p.fg),
            ),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.ui(11, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _PopularArtists extends StatelessWidget {
  const _PopularArtists();

  @override
  Widget build(BuildContext context) {
    final repo = context.read<MusicRepository>();
    final pers = context.watch<PersonalizationController?>();
    final reco = context.watch<RecommendationController?>();
    final langs = pers?.languages ?? const [];

    final userArtists = [
      for (final a in reco?.topArtists(limit: 6) ?? const [])
        if (a.artist.isNotEmpty) a.artist
    ];
    final langArtists = LocalCatalog.popularArtists(langs);

    final seen = <String>{};
    final artistNames = <String>[];
    for (final name in [...userArtists, ...langArtists]) {
      if (seen.add(name.toLowerCase())) artistNames.add(name);
      if (artistNames.length >= 8) break;
    }

    return AsyncView<List<ArtistSummary>>(
      load: () async {
        final found = await Future.wait(
          artistNames.map((name) async {
            try {
              return await repo.findArtist(name);
            } catch (_) {
              return null;
            }
          }),
        );
        return found.whereType<ArtistSummary>().toList();
      },
      loading: const LoadingView(height: ArtistCircle.rowHeight),
      builder: (context, artists) {
        if (artists.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: ArtistCircle.rowHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: artists.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, i) => ArtistCircle(artist: artists[i]),
          ),
        );
      },
    );
  }
}

/// Round artist photo inside a ring in the song's colors.
class ArtistCircle extends StatelessWidget {
  const ArtistCircle({super.key, required this.artist, this.size = 64});

  final ArtistSummary artist;
  final double size;

  static const rowHeight = 112.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () => context.openArtist(artist.id),
      scale: 0.9,
      child: SizedBox(
        width: size + 12,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 900),
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: p.isDark
                      ? [p.accent, p.glow, p.accent]
                      : [AppColors.ink, p.muted, AppColors.ink],
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: p.bg, shape: BoxShape.circle),
                child: Artwork(
                  url: artist.imageUrl,
                  size: size,
                  circle: true,
                  icon: Icons.person_rounded,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppText.ui(11, weight: FontWeight.w500, color: p.fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Track list for a Discover filter chip.
class _FilteredTracks extends StatefulWidget {
  const _FilteredTracks({super.key, required this.mix});

  final Mix mix;

  @override
  State<_FilteredTracks> createState() => _FilteredTracksState();
}

class _FilteredTracksState extends State<_FilteredTracks> {
  late Future<List<Track>> _tracksFuture;

  @override
  void initState() {
    super.initState();
    _tracksFuture = _loadTracks();
  }

  @override
  void didUpdateWidget(_FilteredTracks old) {
    super.didUpdateWidget(old);
    if (old.mix.id != widget.mix.id || old.mix.title != widget.mix.title) {
      _tracksFuture = _loadTracks();
    }
  }

  Future<List<Track>> _loadTracks() async {
    final repo = context.read<MusicRepository>();
    final reco = context.read<RecommendationController>();
    final mix = widget.mix;
    final isCharts = mix.id.contains('chart') || mix.title.toLowerCase().contains('chart');

    if (mix.id == 'for-you' || isCharts) {
      try {
        final tracks = await reco.forSelection(mix.title, limit: isCharts ? 50 : 24);
        if (tracks.isNotEmpty) return tracks;
      } catch (_) {
        // Fall back to the existing mix if recommendations fail.
      }
    }
    return repo.mixTracks(mix);
  }

  @override
  Widget build(BuildContext context) {
    final reco = context.watch<RecommendationController>();
    final isCharts = widget.mix.id.contains('chart') || widget.mix.title.toLowerCase().contains('chart');

    return AsyncView<List<Track>>(
      load: () => _tracksFuture,
      builder: (context, tracks) {
        final player = context.read<PlayerController>();
        final p = context.palette;
        return Column(
          children: [
            if (isCharts)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: p.isDark
                          ? [p.accent.withValues(alpha: 0.25), p.surface]
                          : [AppColors.ink.withValues(alpha: 0.08), p.surface],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.accent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.leaderboard_rounded, color: p.accentText, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Global & Regional Live Top 50',
                              style: AppText.ui(14, weight: FontWeight.w700, color: p.fg),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Real-time rank updates • Powered by user interest',
                              style: AppText.ui(11, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${tracks.length} songs • ${widget.mix.title}',
                      style: AppText.ui(12, color: context.palette.muted, weight: FontWeight.w600),
                    ),
                  ),
                  IconBtn(
                    Icons.shuffle_rounded,
                    tooltip: 'Shuffle',
                    onTap: () => player.shufflePlay(tracks),
                  ),
                  const SizedBox(width: 4),
                  RoundPlayButton(
                    style: PlayButtonStyle.lime,
                    size: 42,
                    onTap: () => player.playTracks(tracks),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < tracks.length; i++)
              TrackTile(
                number: isCharts ? (i + 1).toString().padLeft(2, '0') : null,
                track: tracks[i],
                tag: reco.explanationFor(tracks[i].id)?.explainabilityTag ?? (isCharts ? '#${i + 1} Chart' : null),
                onTap: () => player.playTracks(tracks, index: i),
              ),
          ],
        );
      },
    );
  }
}
