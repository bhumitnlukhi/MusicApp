import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../data/models.dart';
import '../data/music_repository.dart';
import '../recommendation/controller.dart';
import '../search/canonical_ranker.dart';
import '../search/text_match.dart';
import '../state/library_controller.dart';
import '../state/local_audio_controller.dart';
import '../state/player_controller.dart';
import 'intent_parser.dart';
import 'popular_index.dart';
import 'song_matcher.dart';
import 'voice_controller.dart';
import 'voice_volume.dart';

/// What came of a request.
sealed class VoiceOutcome {
  const VoiceOutcome();
}

class VoiceDone extends VoiceOutcome {
  const VoiceDone(
    this.message, {
    this.track,
    this.others = const [],
    this.started = false,
  });
  final String message;

  /// Music was asked to start, which can still fail.
  final bool started;

  /// Set only when a song was started from its name.
  final Track? track;

  /// Close matches, for "Not this one".
  final List<Track> others;
}

class VoiceChoose extends VoiceOutcome {
  const VoiceChoose(this.choices);
  final List<Track> choices;
}

class VoiceNotUnderstood extends VoiceOutcome {
  const VoiceNotUnderstood(this.message);
  final String message;
}

class VoiceOffline extends VoiceOutcome {
  const VoiceOffline();
}

class VoiceOpen extends VoiceOutcome {
  const VoiceOpen(this.destination);
  final VoiceDestination destination;
}

class VoiceClose extends VoiceOutcome {
  const VoiceClose();
}

/// The request was cancelled while it was being worked on.
const _dropped = VoiceClose();

/// Runs a request on the app's controllers. It has no player of its own.
///
/// `stale` turns true when the request was cancelled or took too long; nothing
/// may start after that.
class CommandExecutor {
  CommandExecutor({
    required this.player,
    required this.library,
    required this.repository,
    required this.recommendation,
    this.localAudio,
    this.index,
  }) : volume = VoiceVolume(player);

  final PlayerController player;
  final LibraryController library;
  final MusicRepository repository;
  final RecommendationController recommendation;
  final LocalAudioController? localAudio;
  final VoiceVolume volume;

  /// Names of popular songs, to repair what the recognizer misspelled.
  PopularIndex? index;

  // How alike a popular name must sound. Tuned on recorded recognizer output:
  // a wrong song starting is far worse than a question.

  /// A song starts at once.
  static const _playSound = 0.85;

  /// How far it must be ahead of the next title, fame included.
  static const _playLead = 0.06;

  /// Several songs are offered.
  static const _offerSound = 0.72;

  /// A lone song is offered. A weak single guess is no question worth asking.
  static const _singleSound = 0.74;

  /// A singer's songs start at once.
  static const _artistSound = 0.84;

  /// The name as it is written, or as good as.
  static const _exact = 0.97;

  /// A guessed "play" has to be this close even to ask.
  static const _guessedSound = 0.8;

  /// The text search is the last try, and its guesses are the weakest.
  static const _searchSound = 0.84;

  /// Played less than this, a search result never starts by itself.
  static const _wellPlayed = 1000000;

  /// Written as heard: what a song in a language the listener did not choose
  /// needs.
  static const _written = 0.98;

  static const _unknownSong = VoiceNotUnderstood("I couldn't find that song");

  List<String> get languages =>
      recommendation.languageSettings?.languages ?? const ['hindi', 'english'];

  static const _nothingPlaying = VoiceDone('Nothing is playing');

  List<Track> get _local => (localAudio?.hasPermission ?? false)
      ? localAudio!.rawTracks
      : const [];

  /// The listener's own songs, most telling first.
  List<Track> get _own {
    final seen = <String>{};
    return [
      for (final t in [
        ...library.liked,
        for (final p in library.playlists) ...p.tracks,
        ...library.recent,
        ..._local,
      ])
        if (seen.add(t.id)) t,
    ];
  }

  Future<VoiceOutcome> run(VoiceIntent intent, bool Function() stale) async {
    final current = player.current;
    switch (intent) {
      case ResumeIntent():
        return _resume();
      case PauseIntent() || StopIntent():
        if (current == null) return _nothingPlaying;
        player.pause();
        return const VoiceDone('Paused');
      case NextIntent():
        if (current == null) return _nothingPlaying;
        if (player.upNext.isEmpty && player.loopMode != LoopMode.all) {
          return const VoiceDone('This is the last song');
        }
        player.next();
        return const VoiceDone('Next song');
      case PreviousIntent():
        if (current == null) return _nothingPlaying;
        player.previous();
        return const VoiceDone('Going back');
      case VolumeStepIntent(:final up):
        final before = await volume.current();
        if (stale()) return _dropped;
        if (up && before >= 0.999) {
          return const VoiceDone('Volume is already full');
        }
        final step = up ? VoiceVolume.step : -VoiceVolume.step;
        return _volumeNow(await volume.set(before + step));
      case SetVolumeIntent(:final percent):
        return _volumeNow(await volume.set(percent / 100));
      case SeekIntent(:final offset):
        if (current == null) return _nothingPlaying;
        player.seekBy(offset);
        final way = offset.isNegative ? 'Back' : 'Forward';
        return VoiceDone('$way ${offset.inSeconds.abs()} seconds');
      case RestartIntent():
        if (current == null) return _nothingPlaying;
        player.seek(Duration.zero);
        if (!player.isPlaying) player.togglePlay();
        return const VoiceDone('Playing from the start');
      case ShuffleIntent(:final on):
        if (current == null) return _nothingPlaying;
        unawaited(player.setShuffle(on));
        return VoiceDone(on ? 'Shuffle on' : 'Shuffle off');
      case RepeatIntent(:final setting):
        final (mode, message) = switch (setting) {
          RepeatSetting.off => (LoopMode.off, 'Repeat off'),
          RepeatSetting.one => (LoopMode.one, 'Repeating this song'),
          RepeatSetting.all => (LoopMode.all, 'Repeating the queue'),
        };
        await player.setRepeat(mode);
        return VoiceDone(message);
      case LikeIntent(:final like):
        return _like(like);
      case WhatSongIntent():
        if (current == null) return _nothingPlaying;
        return VoiceDone('This is ${_title(current)} by ${current.artist}');
      case PlayLikedIntent(:final shuffle):
        if (library.liked.isEmpty) {
          return const VoiceDone('You have no liked songs yet');
        }
        _playList(library.liked, shuffle: shuffle);
        return const VoiceDone('Playing your liked songs', started: true);
      case PlaySongIntent(:final name, :final sure):
        return _playName(name, sure, stale);
      case PlayArtistIntent(:final name):
        return _playArtist(name, stale);
      case PlayAlbumIntent(:final name):
        return _playAlbum(name, stale);
      case PlayPlaylistIntent(:final name):
        final playlist = _playlistNamed(name, atLeast: 0.8);
        if (playlist == null) {
          return const VoiceNotUnderstood("I couldn't find that playlist");
        }
        return _playPlaylist(playlist);
      case PlayMoodIntent(:final mood):
        return _playMood(mood, stale);
      case OpenPageIntent(:final page):
        return VoiceOpen(switch (page) {
          VoicePage.home => const OpenHome(),
          VoicePage.search => const OpenSearch(''),
          VoicePage.library => const OpenLibrary(),
          VoicePage.liked => const OpenLiked(),
          VoicePage.player => const OpenPlayer(),
          VoicePage.lyrics => const OpenLyrics(),
          VoicePage.queue => const OpenQueue(),
          VoicePage.settings => const OpenSettings(),
        });
      case SearchIntent(:final query):
        return VoiceOpen(OpenSearch(query));
      case NegatedIntent():
        return const VoiceDone("Okay, I won't do that");
      case CancelIntent():
        return const VoiceClose();
      case ChooseIntent() || UnknownIntent():
        return const VoiceNotUnderstood("Sorry, I didn't get that");
    }
  }

  /// Starts one song the way a tap in Search does, so that autoplay and
  /// history work. The spoken words are not passed on.
  VoiceDone playSong(Track track, {List<Track> others = const []}) {
    recommendation.recordSearchPlay(track, '');
    unawaited(recommendation.playFromSearch(track));
    return VoiceDone(
      'Playing ${_title(track)}',
      track: track,
      others: others,
      started: true,
    );
  }

  static String _title(Track t) {
    final clean = CanonicalRanker.cleanTrackTitle(t.title);
    return clean.isEmpty ? t.title : clean;
  }

  VoiceDone _volumeNow(double now) =>
      VoiceDone('Volume ${(now * 100).round()} percent');

  VoiceOutcome _resume() {
    if (player.current != null) {
      if (!player.isPlaying) player.togglePlay();
      return const VoiceDone('Playing');
    }
    if (library.recent.isEmpty) {
      return const VoiceDone('Nothing to play yet. Say a song name.');
    }
    _playList(library.recent);
    return const VoiceDone('Playing your recent songs', started: true);
  }

  VoiceOutcome _like(bool like) {
    final current = player.current;
    if (current == null) return _nothingPlaying;
    if (library.isLiked(current.id) == like) {
      return VoiceDone(
        like ? 'Already in your liked songs' : 'Not in your liked songs',
      );
    }
    library.toggleLike(current);
    final title = _title(current);
    return VoiceDone(
      like
          ? 'Added $title to liked songs'
          : 'Removed $title from liked songs',
    );
  }

  /// Never awaited: these futures can last as long as the playback.
  void _playList(List<Track> tracks, {bool shuffle = false}) => unawaited(
    shuffle ? player.shufflePlay(tracks) : player.playTracks(tracks),
  );

  UserPlaylist? _playlistNamed(String name, {required double atLeast}) {
    UserPlaylist? best;
    var bestScore = atLeast;
    for (final p in library.playlists) {
      final score = nameScore(name, p.name);
      if (score >= bestScore) {
        best = p;
        bestScore = score;
      }
    }
    return best;
  }

  VoiceOutcome _playPlaylist(UserPlaylist playlist) {
    if (playlist.tracks.isEmpty) {
      return VoiceDone('${playlist.name} has no songs yet');
    }
    _playList(playlist.tracks);
    return VoiceDone('Playing ${playlist.name}', started: true);
  }

  /// A song, unless the name is clearly a playlist or an artist. The
  /// listener's own songs come first, then popular names, and the catalog's
  /// text search last. With [sure] false the request may not be one at all,
  /// so only a close match is acted on.
  Future<VoiceOutcome> _playName(
    String name,
    bool sure,
    bool Function() stale,
  ) async {
    final playlist = _playlistNamed(name, atLeast: _exact);
    if (playlist != null) return _playPlaylist(playlist);

    final own = _own;
    final mine = matchSongs(name, own);
    if (mine.best != null) return playSong(mine.best!, others: mine.others);

    final singer = _ownSingerNamed(name, own);
    if (singer != null) return _playArtist(singer, stale);

    await index?.ensure(languages);
    if (stale()) return _dropped;
    final hits = index?.songs(name, atLeast: _offerSound) ?? const [];
    final people = index?.artists(name, atLeast: _artistSound) ?? const [];
    final top = hits.isEmpty ? null : hits.first;

    final person = people.isEmpty ? null : people.first;
    if (person != null &&
        (top == null || person.sound > top.sound) &&
        (sure || person.sound >= _exact)) {
      return _playArtist(person.name, stale);
    }

    if (top != null) {
      final next = hits.length > 1 ? hits[1] : null;
      final clear =
          top.sound >= _playSound &&
          (next == null || top.rank - next.rank >= _playLead);
      final written = top.sound >= _exact && (next?.sound ?? 0) < _exact;
      if (written || (clear && sure)) {
        return playSong(
          top.track,
          others: [for (final h in hits.skip(1).take(maxChoices)) h.track],
        );
      }
    }

    // The catalog's text search, for songs that are in no popular list.
    var found = const <Track>[];
    var offline = false;
    try {
      // Only the song words go out, like a typed search.
      found = await repository.searchTracks(
        name.replaceFirst(' by ', ' '),
        limit: 10,
      );
    } catch (_) {
      offline = true;
    }
    if (stale()) return _dropped;

    final chosen = {for (final l in languages) l.toLowerCase()};
    bool spoken(Track t) =>
        t.language == null ||
        chosen.contains(t.language!.toLowerCase()) ||
        nameScore(name, _title(t)) >= _written;
    final all = matchSongs(name, [...own, ...found.where(spoken)]);

    // It starts by itself only when it is written as heard, well known, and
    // no popular song that sounds alike is better known.
    final best = all.best;
    final plays = best?.playCount ?? 0;
    if (best != null &&
        all.confidence >= _exact &&
        plays >= _wellPlayed &&
        plays >= (top?.track.playCount ?? 0)) {
      return playSong(best, others: all.others);
    }

    // A singer's name also turns up as the title of songs few have heard.
    if (sure && !offline && (best == null || plays < _wellPlayed)) {
      final artist = await _catalogArtist(name, atLeast: _exact);
      if (stale()) return _dropped;
      if (artist != null) return _playArtist(artist.name, stale);
    }

    // The listener's own near matches, popular ones, then the search.
    final lone = sure ? _singleSound : _guessedSound;
    final popular = top != null &&
        (top.sound >= lone || (sure && hits.length > 1));
    final choices = <Track>[];
    for (final track in [
      ...mine.choices,
      if (popular)
        for (final h in hits)
          if (sure || h.sound >= _guessedSound) h.track,
      if (all.confidence >= (sure ? _searchSound : _exact)) ...[
        ?best,
        ...all.choices,
      ],
    ]) {
      if (choices.length < maxChoices &&
          !choices.any((c) => CanonicalRanker.isVersionOf(c, track))) {
        choices.add(track);
      }
    }
    if (choices.isNotEmpty) return VoiceChoose(choices);
    return offline ? const VoiceOffline() : _unknownSong;
  }

  String? _ownSingerNamed(String name, List<Track> own) {
    final names = {
      for (final a in library.followedArtists) a.name,
      for (final t in own) ...creditedNames(t),
    };
    for (final singer in names) {
      if (nameScore(name, singer) >= 0.97) return singer;
    }
    return null;
  }

  /// Null when there is none, or the catalog cannot be reached.
  Future<ArtistSummary?> _catalogArtist(
    String name, {
    required double atLeast,
  }) async {
    try {
      final artist = await repository.findArtist(name);
      if (artist == null || nameScore(name, artist.name) < atLeast) return null;
      return artist;
    } catch (_) {
      return null;
    }
  }

  Future<VoiceOutcome> _playArtist(String heard, bool Function() stale) async {
    await index?.ensure(languages);
    if (stale()) return _dropped;
    final known = index?.artists(heard, atLeast: _artistSound) ?? const [];
    final name = known.isEmpty ? heard : known.first.name;
    var failed = false;
    try {
      final artist = await repository.findArtist(name);
      if (stale()) return _dropped;
      if (artist != null && nameScore(name, artist.name) >= 0.8) {
        final songs = (await repository.artist(artist.id)).topTracks;
        if (stale()) return _dropped;
        if (songs.isNotEmpty) {
          _playList(songs);
          return VoiceDone('Playing songs by ${artist.name}', started: true);
        }
      }
    } catch (_) {
      failed = true;
    }
    if (stale()) return _dropped;

    // The listener's own songs by this singer still play without internet.
    final own = [
      for (final t in _own)
        if (creditedNames(t).any((n) => nameScore(name, n) >= 0.8)) t,
    ];
    if (own.isNotEmpty) {
      _playList(own);
      return const VoiceDone('Playing songs by this artist from your library', started: true);
    }
    if (failed) return const VoiceOffline();
    return const VoiceNotUnderstood("I couldn't find that artist");
  }

  Future<VoiceOutcome> _playAlbum(String name, bool Function() stale) async {
    var failed = false;
    try {
      final albums = await repository.searchAlbums(name, limit: 5);
      if (stale()) return _dropped;
      for (final album in albums) {
        final title = CanonicalRanker.cleanTrackTitle(album.title);
        if (nameScore(name, title) < 0.8) continue;
        final songs = (await repository.album(album.id)).tracks;
        if (stale()) return _dropped;
        if (songs.isEmpty) continue;
        _playList(songs);
        return VoiceDone('Playing $title', started: true);
      }
    } catch (_) {
      failed = true;
    }
    if (stale()) return _dropped;

    final own = [
      for (final t in _own)
        if (nameScore(name, t.album) >= 0.8) t,
    ];
    if (own.isNotEmpty) {
      _playList(own);
      return VoiceDone('Playing ${own.first.album}', started: true);
    }
    if (failed) return const VoiceOffline();
    return const VoiceNotUnderstood("I couldn't find that album");
  }

  Future<VoiceOutcome> _playMood(String mood, bool Function() stale) async {
    try {
      final songs = await recommendation.moodMix(
        mood,
        languages:
            recommendation.languageSettings?.languages ??
            const ['hindi', 'english'],
      );
      if (stale()) return _dropped;
      if (songs.isEmpty) {
        return VoiceNotUnderstood("I couldn't find $mood songs");
      }
      _playList(songs);
      return VoiceDone('Playing $mood songs', started: true);
    } catch (_) {
      return stale() ? _dropped : const VoiceOffline();
    }
  }
}
