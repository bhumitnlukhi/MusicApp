import 'package:flutter/material.dart';

import '../data/models.dart';
import 'screens/artist_screen.dart';
import 'screens/collection_screen.dart';
import 'screens/language_screen.dart';
import 'screens/lyrics_screen.dart';
import 'screens/now_playing_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/taste_onboarding_screen.dart';
import 'widgets/motion.dart';

/// The tabs of the home shell.
enum ShellTab { home, search, library }

/// A screen asking the shell to show a tab. The shell clears it once handled.
final shellTabRequest = ValueNotifier<ShellTab?>(null);

/// A search the Search tab should show. It clears it once handled.
final searchQueryRequest = ValueNotifier<String?>(null);

/// One place for all screen-to-screen navigation.
extension AppNavigation on BuildContext {
  Future<void> _push(Widget screen) =>
      Navigator.of(this).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Full-screen player sheets rise from the bottom in 3D.
  Future<void> _pushUp(Widget screen) =>
      Navigator.of(this).push(SheetPageRoute<void>(builder: (_) => screen));

  /// Closes pushed screens and shows the Search tab: results for [query], or
  /// the keyboard when it is empty.
  void openSearch([String query = '']) {
    Navigator.of(this).popUntil((route) => route.isFirst);
    searchQueryRequest.value = query.trim().isEmpty ? null : query.trim();
    shellTabRequest.value = ShellTab.search;
  }

  Future<void> openArtist(String artistId) =>
      _push(ArtistScreen(artistId: artistId));

  Future<void> openAlbum(String albumId) =>
      _push(CollectionScreen(source: AlbumSource(albumId)));

  Future<void> openMix(Mix mix) =>
      _push(CollectionScreen(source: MixSource(mix)));

  Future<void> openPlaylist(String playlistId) =>
      _push(CollectionScreen(source: PlaylistSource(playlistId)));

  Future<void> openLiked() =>
      _push(const CollectionScreen(source: LikedSource()));

  Future<void> openNowPlaying() => _pushUp(const NowPlayingScreen());

  Future<void> openLyrics() => _pushUp(const LyricsScreen());

  Future<void> openQueue() => _pushUp(const QueueScreen());

  Future<void> openPrivacyPolicy() => _push(const PrivacyPolicyScreen());

  Future<void> openSettings() => _push(const SettingsScreen());

  Future<void> openLanguages() => _push(const LanguageScreen());

  Future<void> openTasteOnboarding({bool replaceWithHome = false}) =>
      _push(TasteOnboardingScreen(replaceWithHome: replaceWithHome));

  Future<void> openCatalogPlaylist(PlaylistSummary playlist) =>
      _push(CollectionScreen(source: CatalogPlaylistSource(playlist)));
}
