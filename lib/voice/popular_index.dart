import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/models.dart';
import '../data/music_repository.dart';
import '../search/canonical_ranker.dart';
import '../search/text_match.dart';
import 'song_matcher.dart';

/// A popular song that sounds like what was heard.
typedef SongHit = ({Track track, double sound, double rank});

/// A popular singer that sounds like what was heard.
typedef ArtistHit = ({String name, double sound, double rank});

typedef _Song = ({Track track, Sound title, double fame});
typedef _Artist = ({String name, Sound sound, double fame});
typedef _Names = ({List<_Song> songs, List<_Artist> artists});
typedef _Saved = ({_Names names, Set<String> languages, DateTime? builtAt});

/// Names of popular songs and singers in the listener's languages, for
/// matching by sound. An English speech model spells Indian names badly, and
/// a text search cannot repair that.
///
/// Everything comes from the catalog's own charts and playlists. It is built
/// in the background, kept on the phone for a week, and holds nothing about
/// the listener.
class PopularIndex {
  PopularIndex(
    this.repository, {
    Future<File> Function()? file,
    this.maxAge = const Duration(days: 7),
    this.pause = const Duration(milliseconds: 300),
    this.songsPerLanguage = 2500,
    this.listsPerLanguage = 45,
  }) : _file = file ?? _cacheFile;

  final MusicRepository repository;
  final Duration maxAge;

  /// Between two catalog requests while building.
  final Duration pause;
  final int songsPerLanguage;
  final int listsPerLanguage;

  final Future<File> Function() _file;

  static const _version = 1;
  static const _retryAfter = Duration(minutes: 10);

  /// More of the requests failing than this, and the build is not complete.
  static const _failuresAllowed = 0.05;

  /// This many failures in a row: the connection is gone, stop asking.
  static const _giveUpAfter = 5;

  /// Words for the kinds of playlists worth reading, added to a language.
  static const _kinds = [
    'hits', '90s', '2000s', '2010s', 'old', 'romantic', 'party', 'sad', //
    'devotional',
  ];

  /// Playlists of other takes on songs would teach the wrong version.
  static final _skipped = RegExp(
    r'\b(remix|reimagined|lo ?fi|karaoke|instrumental|8d|slowed)\b',
  );

  static final _brackets = RegExp(r'\(.*?\)|\[.*?\]');

  List<_Song> _songs = const [];
  List<_Artist> _artists = const [];
  Set<String> _languages = const {};
  DateTime? _builtAt;
  DateTime? _triedAt;
  Future<void>? _loading;
  Future<void>? _building;
  bool _disposed = false;
  int _asked = 0;
  int _failed = 0;
  int _failedInARow = 0;

  /// Goes up when the names are removed, so that a running build stops.
  int _cleared = 0;

  bool get isEmpty => _songs.isEmpty;
  int get songCount => _songs.length;
  int get artistCount => _artists.length;

  static Future<File> _cacheFile() async =>
      File('${(await getApplicationCacheDirectory()).path}/voice_names.json');

  /// Reads the saved names, and rebuilds them in the background when they are
  /// old or for other languages. Returns as soon as the saved ones are read.
  Future<void> ensure(List<String> languages) async {
    await (_loading ??= _load());
    final wanted = {for (final l in languages) l.toLowerCase()};
    final built = _builtAt;
    final fresh =
        built != null &&
        DateTime.now().difference(built) < maxAge &&
        _languages.containsAll(wanted);
    final tried = _triedAt;
    if (fresh ||
        _disposed ||
        _building != null ||
        tried != null && DateTime.now().difference(tried) < _retryAfter) {
      return;
    }
    unawaited(build(languages));
  }

  /// Collects the names now. Several calls share one build.
  Future<void> build(List<String> languages) => _building ??= _build([
    for (final l in languages) l.toLowerCase(),
  ]).whenComplete(() => _building = null);

  void dispose() => _disposed = true;

  /// Forgets the names and removes the file.
  Future<void> clear() async {
    _cleared++;
    _songs = const [];
    _artists = const [];
    _languages = const {};
    _builtAt = null;
    _triedAt = null;
    _loading = null;
    _building = null;
    try {
      final file = await _file();
      for (final saved in [file, File('${file.path}.part')]) {
        if (await saved.exists()) await saved.delete();
      }
    } catch (e) {
      debugPrint('Voice names not removed: $e');
    }
  }

  bool get _stopped => _disposed || _failedInARow >= _giveUpAfter;

  // ---- building ------------------------------------------------------------

  /// A catalog request that may fail without ending the build.
  Future<T?> _ask<T>(Future<T> Function() request) async {
    if (_stopped) return null;
    final cleared = _cleared;
    await Future<void>.delayed(pause);
    if (cleared != _cleared) return null;
    _asked++;
    try {
      final answer = await request();
      _failedInARow = 0;
      return answer;
    } catch (_) {
      _failed++;
      _failedInARow++;
      return null;
    }
  }

  Future<void> _build(List<String> languages) async {
    _triedAt = DateTime.now();
    _asked = _failed = _failedInARow = 0;
    final cleared = _cleared;
    final found = <String, Track>{};
    var complete = true;
    for (final language in languages) {
      if (_stopped || cleared != _cleared) break;
      if (!await _collect(language, languages.toSet(), found)) {
        complete = false;
      }
    }
    if (_failed > _asked * _failuresAllowed) complete = false;
    if (_disposed || cleared != _cleared || found.isEmpty) return;
    // A build cut short never replaces the saved names. With none saved, what
    // was found is used, and built again later.
    if (!complete && _songs.isNotEmpty) return;
    final names = await compute(_namesOf, found.values.toList());
    if (_disposed || cleared != _cleared) return;
    _use(names, languages.toSet(), complete ? DateTime.now() : null);
    await _save(found.values);
  }

  /// Adds songs of [language] to [found], from its home feed and playlists.
  /// False when the catalog gave no songs at all.
  Future<bool> _collect(
    String language,
    Set<String> chosen,
    Map<String, Track> found,
  ) async {
    var added = 0;
    var answered = false;
    void take(Iterable<Track> tracks) {
      answered = answered || tracks.isNotEmpty;
      for (final track in tracks) {
        final spoken = (track.language ?? language).toLowerCase();
        if (!chosen.contains(spoken)) continue;
        final key =
            '${foldText(_title(track))}|'
            '${foldText(track.artist.split(',').first)}';
        final known = found[key];
        if (known == null && spoken == language) added++;
        if (known == null || (track.playCount ?? 0) > (known.playCount ?? 0)) {
          found[key] = track;
        }
      }
    }

    final feed = await _ask(() => repository.homeFeed([language]));
    take(feed?.tracks ?? const []);

    final pages = <List<PlaylistSummary>>[
      [...?feed?.charts, ...?feed?.playlists],
    ];
    for (final kind in _kinds) {
      final lists = await _ask(
        () => repository.searchPlaylists(
          '$language $kind',
          languages: [language],
        ),
      );
      if (lists != null) pages.add(lists);
    }

    // One from each source in turn, so that no kind crowds out the others.
    final seen = <String>{};
    final lists = <PlaylistSummary>[];
    final longest = pages.fold(0, (n, p) => math.max(n, p.length));
    for (var row = 0; row < longest; row++) {
      for (final page in pages) {
        if (row >= page.length) continue;
        final list = page[row];
        if (_skipped.hasMatch(foldText(list.title))) continue;
        if (seen.add(list.id)) lists.add(list);
      }
    }

    for (final list in lists.take(listsPerLanguage)) {
      if (added >= songsPerLanguage) break;
      final details = await _ask(
        () => repository.catalogPlaylist(list.id, languages: [language]),
      );
      take(details?.tracks ?? const []);
    }
    return answered;
  }

  // ---- keeping -------------------------------------------------------------

  static String _title(Track track) {
    final clean = CanonicalRanker.cleanTrackTitle(
      track.title,
    ).replaceAll(_brackets, ' ').split(' - ').first.trim();
    return clean.isEmpty ? track.title : clean;
  }

  /// 0..1 from play counts: a hundred thousand plays is 0, a billion is 1.
  static double _fame(int plays) =>
      ((math.log(plays + 1) / math.ln10 - 5) / 4).clamp(0.0, 1.0);

  /// Spelling thousands of names by sound takes a while, so it is done off
  /// the screen's thread, as is reading the file.
  static _Names _namesOf(Iterable<Track> tracks) {
    final songs = <_Song>[];
    final plays = <String, int>{};
    for (final track in tracks) {
      songs.add((
        track: track,
        title: Sound(_title(track)),
        fame: _fame(track.playCount ?? 0),
      ));
      for (final name in creditedNames(track)) {
        plays[name] = (plays[name] ?? 0) + (track.playCount ?? 0);
      }
    }
    return (
      songs: songs,
      artists: [
        for (final e in plays.entries)
          (name: e.key, sound: Sound(e.key), fame: _fame(e.value)),
      ],
    );
  }

  void _use(_Names names, Set<String> languages, DateTime? builtAt) {
    _songs = names.songs;
    _artists = names.artists;
    _languages = languages;
    _builtAt = builtAt;
  }

  static _Saved? _read(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    if (json['version'] != _version) return null;
    final builtAt = json['builtAt'] as int?;
    return (
      names: _namesOf([
        for (final t in json['songs'] as List)
          Track.fromJson(t as Map<String, dynamic>),
      ]),
      languages: {for (final l in json['languages'] as List) l as String},
      builtAt: builtAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(builtAt),
    );
  }

  Future<void> _load() async {
    final cleared = _cleared;
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final saved = await compute(_read, await file.readAsString());
      if (saved == null || cleared != _cleared) return;
      _use(saved.names, saved.languages, saved.builtAt);
    } catch (e) {
      debugPrint('Saved voice names not read: $e');
    }
  }

  Future<void> _save(Iterable<Track> tracks) async {
    try {
      final file = await _file();
      // Written aside first: a half written file must not replace a good one.
      final part = File('${file.path}.part');
      await part.writeAsString(
        jsonEncode({
          'version': _version,
          'builtAt': _builtAt?.millisecondsSinceEpoch,
          'languages': _languages.toList(),
          'songs': [
            for (final t in tracks)
              t.toJson()..removeWhere((_, value) => value == null),
          ],
        }),
      );
      await part.rename(file.path);
    } catch (e) {
      debugPrint('Voice names not saved: $e');
    }
  }

  // ---- matching ------------------------------------------------------------

  /// How much being well known adds to how alike a name sounds.
  static const fameWeight = 0.08;

  /// Songs whose name sounds at least [atLeast] like [heard], best first, one
  /// for each title.
  List<SongHit> songs(String heard, {required double atLeast}) {
    final whole = Sound(heard);
    final by = heard.lastIndexOf(' by ');
    final title = by > 0 ? Sound(heard.substring(0, by)) : null;
    final singer = by > 0 ? Sound(heard.substring(by + 4)) : null;

    final best = <String, SongHit>{};
    for (final song in _songs) {
      var sound = soundScore(whole, song.title, atLeast: atLeast);
      if (title != null) {
        final named = soundScore(title, song.title, atLeast: atLeast);
        if (named >= atLeast) {
          final sung = creditedNames(
            song.track,
          ).any((n) => soundScore(singer!, Sound(n)) >= 0.75);
          sound = math.max(sound, sung ? named : named * 0.7);
        }
      }
      if (sound < atLeast) continue;
      final rank = sound + fameWeight * song.fame;
      final known = best[song.title.compact];
      if (known == null || rank > known.rank) {
        best[song.title.compact] = (
          track: song.track,
          sound: sound,
          rank: rank,
        );
      }
    }
    return best.values.toList()..sort((a, b) => b.rank.compareTo(a.rank));
  }

  /// Singers whose name sounds at least [atLeast] like [heard], best first.
  List<ArtistHit> artists(String heard, {required double atLeast}) {
    final said = Sound(heard);
    final hits = <ArtistHit>[];
    for (final artist in _artists) {
      final sound = soundScore(said, artist.sound, atLeast: atLeast);
      if (sound < atLeast) continue;
      hits.add((
        name: artist.name,
        sound: sound,
        rank: sound + fameWeight * artist.fame,
      ));
    }
    return hits..sort((a, b) => b.rank.compareTo(a.rank));
  }
}
