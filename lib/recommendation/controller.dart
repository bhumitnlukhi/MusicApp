import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/music_repository.dart';
import '../personalization/personalization_controller.dart';
import '../state/library_controller.dart';
import '../state/player_controller.dart';
import 'engine.dart';
import 'models.dart';
import 'ranker.dart';
import 'similarity.dart';

/// On-device recommendation state. Events and the taste profile stay in
/// local preferences. Nothing here is uploaded.
class RecommendationController extends ChangeNotifier {
  RecommendationController({
    required this.repository,
    required this.library,
    required this.player,
    this.languageSettings,
  }) : engine = RecommendationEngine(repository: repository, library: library) {
    // Languages feed the engine; what is played feeds the languages back.
    final settings = languageSettings;
    if (settings != null) {
      engine.languages = () => settings.languages;
      settings.history = engine.languageHistory;
      settings.addListener(engine.clearCache);
    }
  }

  final MusicRepository repository;
  final LibraryController library;
  final PlayerController player;
  final PersonalizationController? languageSettings;
  final RecommendationEngine engine;

  static const _kEvents = 'rec_events';
  static const _kBlockedTracks = 'rec_blocked_tracks';
  static const _kBlockedArtists = 'rec_blocked_artists';
  static const _kPersonalization = 'rec_personalization';
  static const _kAutoplay = 'rec_autoplay';
  static const _maxEvents = 1500;

  final List<RecEvent> _events = [];
  final Set<String> _blockedTracks = {};
  final Set<String> _blockedArtists = {};
  final Set<String> _likedSnapshot = {};
  final Set<String> _shown = {};

  SharedPreferences? _prefs;
  bool personalization = true;
  bool autoplay = true;
  String sessionId = '';
  DateTime _sessionTouched = DateTime.now();

  String? _playingId;
  Track? _playing;
  Duration _heard = Duration.zero;
  StreamSubscription<Duration>? _positionSub;
  bool _completedCurrent = false;
  bool _filling = false;
  Timer? _flush;

  List<RecEvent> get events => List.unmodifiable(_events);

  Future<void>? _starting;

  /// Safe to call from several places; they all wait for the same load.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    _prefs = await SharedPreferences.getInstance();
    personalization = _prefs!.getBool(_kPersonalization) ?? true;
    autoplay = _prefs!.getBool(_kAutoplay) ?? true;
    _blockedTracks.addAll(_prefs!.getStringList(_kBlockedTracks) ?? const []);
    _blockedArtists.addAll(_prefs!.getStringList(_kBlockedArtists) ?? const []);
    final raw = _prefs!.getString(_kEvents);
    if (raw != null) {
      try {
        for (final item in jsonDecode(raw) as List) {
          _events.add(RecEvent.fromJson(item as Map<String, dynamic>));
        }
      } catch (e) {
        debugPrint('Discarding corrupt recommendation events: $e');
      }
    }
    _likedSnapshot.addAll(library.liked.map((t) => t.id));
    _touchSession();
    engine
      ..personalization = personalization
      ..sessionId = sessionId
      ..blockedTracks = _blockedTracks
      ..blockedArtists = _blockedArtists
      ..ingest(_events);
    library.addListener(_onLibrary);
    player.addListener(_onPlayer);
    unawaited(_positionSub?.cancel());
    _positionSub = player.positionStream.listen((pos) {
      if (player.current?.id == _playingId) _heard = pos;
    });
    _onPlayer();
  }

  Future<List<Track>> forYou({int limit = 24}) async {
    await start();
    final ranked = await engine.recommend(limit: limit);
    _recordShown(ranked);
    return [for (final r in ranked) r.track];
  }

  Future<List<Track>> radio(Track seed, {int limit = 16}) async {
    await start();
    final ranked = await engine.recommend(
      seed: seed,
      limit: limit,
      radio: true,
    );
    _recordShown(ranked);
    return [for (final r in ranked) r.track];
  }

  void recordSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    _add(RecEventType.searchPerformed, query: q, source: 'search');
  }

  /// The listener's latest distinct searches, newest first.
  List<String> recentSearches({
    int limit = 3,
    Duration within = const Duration(days: 14),
  }) {
    final cutoff = DateTime.now().subtract(within);
    final seen = <String>{};
    final out = <String>[];
    for (final e in _events.reversed) {
      if (e.type != RecEventType.searchPerformed || e.at.isBefore(cutoff)) {
        continue;
      }
      final q = (e.query ?? '').trim();
      if (q.length < 3 || !seen.add(q.toLowerCase())) continue;
      out.add(q);
      if (out.length >= limit) break;
    }
    return out;
  }

  void recordSearchPlay(Track track, String query) {
    _add(
      RecEventType.searchPlayed,
      track: track,
      query: query,
      source: 'search',
    );
  }

  void markNotInterested(Track track) {
    _blockedTracks.add(track.id);
    _add(RecEventType.notInterested, track: track, source: 'actions');
    _persistBlocks();
    engine.clearCache();
    notifyListeners();
  }

  Future<void> setPersonalization(bool enabled) async {
    personalization = enabled;
    engine.personalization = enabled;
    engine.clearCache();
    await _prefs?.setBool(_kPersonalization, enabled);
    notifyListeners();
  }

  Future<void> setAutoplay(bool enabled) async {
    autoplay = enabled;
    _add(RecEventType.autoplayChanged, source: enabled ? 'on' : 'off');
    await _prefs?.setBool(_kAutoplay, enabled);
    notifyListeners();
  }

  /// Clears recommendation history and blocks. Likes, playlists, and the
  /// playback queue stay as they are.
  Future<void> reset() async {
    _events.clear();
    _blockedTracks.clear();
    _blockedArtists.clear();
    _shown.clear();
    engine
      ..blockedTracks = _blockedTracks
      ..blockedArtists = _blockedArtists
      ..ingest(_events)
      ..clearCache();
    await _prefs?.remove(_kEvents);
    await _prefs?.remove(_kBlockedTracks);
    await _prefs?.remove(_kBlockedArtists);
    notifyListeners();
  }

  EvalReport evaluateNow({int k = 10}) {
    final relevant = {
      for (final e in _events)
        if (e.trackId != null &&
            (e.type == RecEventType.trackCompleted ||
                e.type == RecEventType.trackLiked ||
                e.type == RecEventType.trackSaved))
          e.trackId!,
    };
    final shown = [
      for (final e in _events)
        if (e.type == RecEventType.recommendationShown && e.trackId != null)
          e.trackId!,
    ];
    return evaluate(
      events: _events,
      recommendedIds: shown,
      relevantIds: relevant,
      recommendedTracks: const [],
      k: k,
    );
  }

  void _onLibrary() {
    final now = {for (final t in library.liked) t.id};
    for (final track in library.liked) {
      if (_likedSnapshot.add(track.id)) {
        _add(RecEventType.trackLiked, track: track, source: 'library');
      }
    }
    for (final id in _likedSnapshot.difference(now).toList()) {
      _likedSnapshot.remove(id);
      _add(RecEventType.trackUnliked, trackId: id, source: 'library');
    }
    for (final playlist in library.playlists) {
      // Saves are recorded from the playlist callback path via trackSaved
      // when the count grows. Diffing every notify would double-count likes.
      if (playlist.tracks.isEmpty) continue;
    }
    engine.ingest(_events);
  }

  void noteSaved(Track track) {
    _add(RecEventType.trackSaved, track: track, source: 'playlist');
  }

  void noteFollowed(ArtistSummary artist) {
    _add(
      RecEventType.artistFollowed,
      artistId: artist.id,
      artist: artist.name,
      source: 'artist',
    );
  }

  void _onPlayer() {
    final track = player.current;
    if (track == null) return;
    if (track.id != _playingId) {
      final previous = _playing;
      if (previous != null && !_completedCurrent) {
        _recordLeave(previous);
      }
      final replay = previous?.id == track.id;
      _playing = track;
      _playingId = track.id;
      _heard = Duration.zero;
      _completedCurrent = false;
      _add(
        replay ? RecEventType.trackReplayed : RecEventType.trackStarted,
        track: track,
        source: 'player',
      );
      if (_shown.remove(track.id)) {
        _add(
          RecEventType.recommendationSelected,
          track: track,
          source: 'player',
        );
      }
      unawaited(_maybeFill());
      return;
    }

    if (!_completedCurrent &&
        player.duration > Duration.zero &&
        _heard >= player.duration - const Duration(seconds: 2) &&
        !player.isPlaying) {
      _completedCurrent = true;
      _add(
        RecEventType.trackCompleted,
        track: track,
        positionMs: _heard.inMilliseconds,
        durationMs: player.duration.inMilliseconds,
        source: 'player',
      );
      unawaited(_continueIfQueueEnded());
    }
    if (player.upNext.length <= 2) unawaited(_maybeFill());
  }

  void _recordLeave(Track track) {
    final pos = _heard;
    final dur = player.duration == Duration.zero
        ? track.duration
        : player.duration;
    final finished = dur > Duration.zero && pos >= dur * 0.9;
    if (finished) {
      _add(
        RecEventType.trackCompleted,
        track: track,
        positionMs: pos.inMilliseconds,
        durationMs: dur.inMilliseconds,
        source: 'player',
      );
    } else {
      _add(
        RecEventType.trackSkipped,
        track: track,
        positionMs: pos.inMilliseconds,
        durationMs: dur.inMilliseconds,
        source: 'player',
      );
      _maybeBlockArtist(track);
    }
  }

  void _maybeBlockArtist(Track track) {
    final artist = ContentSimilarity.primaryArtist(track);
    if (artist.isEmpty) return;
    final skips = _events.where(
      (e) =>
          e.type == RecEventType.trackSkipped &&
          (e.artist ?? '').split(',').first.trim().toLowerCase() == artist &&
          (e.positionMs ?? 0) < 30000,
    );
    if (skips.length >= 4) _blockedArtists.add(artist);
  }

  Future<void> _maybeFill() async {
    if (!autoplay || _filling) return;
    if (player.loopMode != LoopMode.off) return;
    if (player.current == null || player.upNext.length > 2) return;
    _filling = true;
    try {
      final seed = player.current!;
      final next = await radio(seed, limit: 10);
      // The player may have moved on while the request was running.
      if (player.current?.id != seed.id) return;
      final queue = player.queue;
      final queued = {for (final t in queue) t.id};
      var added = 0;
      for (final track in next) {
        if (added >= 8) break;
        if (queued.contains(track.id)) continue;
        if (engine.blockedTracks.contains(track.id)) continue;
        // Same song under another title ("(From …)" versions) is a repeat.
        if (queue.any((q) => sameRecording(q, track))) continue;
        await player.addToQueue(track);
        queued.add(track.id);
        added++;
      }
    } catch (e) {
      debugPrint('Autoplay fill failed: $e');
    } finally {
      _filling = false;
    }
  }

  Future<void> _continueIfQueueEnded() async {
    if (!autoplay || player.loopMode != LoopMode.off) return;
    if (player.upNext.isNotEmpty) return;
    final seed = player.current;
    if (seed == null) return;
    try {
      final next = await radio(seed, limit: 12);
      final fresh = [
        for (final t in next)
          if (t.id != seed.id) t,
      ];
      if (fresh.isEmpty) return;
      await player.playTracks(fresh);
    } catch (e) {
      debugPrint('Autoplay continue failed: $e');
    }
  }

  void _recordShown(List<RankedTrack> ranked) {
    for (final item in ranked) {
      _shown.add(item.track.id);
      _add(
        RecEventType.recommendationShown,
        track: item.track,
        source: item.sources.join(','),
      );
    }
  }

  void _add(
    RecEventType type, {
    Track? track,
    String? trackId,
    String? artistId,
    String? artist,
    String? query,
    int? positionMs,
    int? durationMs,
    String? source,
  }) {
    _touchSession();
    final id = track?.id ?? trackId;
    // Same signal for the same song in the same session within a few seconds
    // is one event.
    final now = DateTime.now();
    final duplicate = _events.reversed
        .take(12)
        .any(
          (e) =>
              e.type == type &&
              e.trackId == id &&
              e.query == query &&
              e.sessionId == sessionId &&
              now.difference(e.at) < const Duration(seconds: 8),
        );
    if (duplicate) return;

    _events.add(
      RecEvent(
        id: '${now.microsecondsSinceEpoch}-${_events.length}',
        type: type,
        at: now,
        sessionId: sessionId,
        trackId: id,
        artistId: track?.artistId ?? artistId,
        artist: track?.artist ?? artist,
        query: query,
        positionMs: positionMs,
        durationMs: durationMs ?? track?.duration.inMilliseconds,
        source: source,
        language: track?.language?.toLowerCase(),
      ),
    );
    if (_events.length > _maxEvents) {
      _events.removeRange(0, _events.length - _maxEvents);
    }
    engine
      ..sessionId = sessionId
      ..ingest(_events);
    _scheduleFlush();
  }

  void _touchSession() {
    final now = DateTime.now();
    if (sessionId.isEmpty ||
        now.difference(_sessionTouched) > const Duration(minutes: 30)) {
      sessionId = now.microsecondsSinceEpoch.toString();
    }
    _sessionTouched = now;
  }

  void _scheduleFlush() {
    _flush?.cancel();
    _flush = Timer(const Duration(milliseconds: 400), _flushNow);
  }

  Future<void> _flushNow() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(
      _kEvents,
      jsonEncode([for (final e in _events) e.toJson()]),
    );
  }

  Future<void> _persistBlocks() async {
    await _prefs?.setStringList(_kBlockedTracks, _blockedTracks.toList());
    await _prefs?.setStringList(_kBlockedArtists, _blockedArtists.toList());
  }

  @override
  void dispose() {
    _flush?.cancel();
    library.removeListener(_onLibrary);
    player.removeListener(_onPlayer);
    unawaited(_positionSub?.cancel());
    super.dispose();
  }
}
