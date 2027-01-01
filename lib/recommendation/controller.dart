import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/db/app_database.dart';
import '../data/models.dart';
import '../data/music_repository.dart';
import '../personalization/personalization_controller.dart';
import '../state/library_controller.dart';
import '../state/player_controller.dart';
import 'engine.dart';
import 'models.dart';
import 'ranker.dart';
import 'similarity.dart';
import 'up_next.dart';

/// On-device recommendation state. Events and taste live in SQLite.
/// Nothing here is uploaded.
class RecommendationController extends ChangeNotifier {
  RecommendationController({
    required this.repository,
    required this.library,
    required this.player,
    this.languageSettings,
    TasteStore? store,
  }) : store = store ?? TasteStore(),
       engine = RecommendationEngine(repository: repository, library: library) {
    engine.genres = () => _tasteProfile.genres;
    engine.chosenLanguages = () => _tasteProfile.languages;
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
  final TasteStore store;

  static const _kPersonalization = 'rec_personalization';
  static const _kAutoplay = 'rec_autoplay';
  static const _kTasteOnboarded = 'taste_onboarded';
  static const _kTasteBannerDismissed = 'taste_banner_dismissed';

  final List<RecEvent> _events = [];
  final List<RecEvent> _pendingWrites = [];
  final Set<String> _blockedTracks = {};
  final Set<String> _blockedArtists = {};
  final Set<String> _likedSnapshot = {};
  final Set<String> _shown = {};
  final Map<String, RankedTrack> _explanations = {};

  SharedPreferences? _prefs;
  TasteProfile _tasteProfile = TasteProfile.empty;
  bool personalization = true;
  bool autoplay = true;
  bool tasteOnboarded = false;
  bool tasteBannerDismissed = false;
  String sessionId = '';
  DateTime _sessionTouched = DateTime.now();

  String? _playingId;
  Track? _playing;
  Duration _heard = Duration.zero;
  StreamSubscription<Duration>? _positionSub;
  bool _completedCurrent = false;
  bool _filling = false;
  Timer? _flush;
  Timer? _coFlush;
  int _playsInSession = 0;

  List<RecEvent> get events => List.unmodifiable(_events);
  TasteProfile get tasteProfile => _tasteProfile;
  Set<String> get blockedTracks => Set.unmodifiable(_blockedTracks);
  Set<String> get blockedArtists => Set.unmodifiable(_blockedArtists);

  final _earlySkipEvents = StreamController<Track>.broadcast();
  Stream<Track> get earlySkipEvents => _earlySkipEvents.stream;

  Future<void>? _starting;

  /// Safe to call from several places; they all wait for the same load.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    _prefs = await SharedPreferences.getInstance();
    personalization = _prefs!.getBool(_kPersonalization) ?? true;
    autoplay = _prefs!.getBool(_kAutoplay) ?? true;
    tasteOnboarded = _prefs!.getBool(_kTasteOnboarded) ?? false;
    tasteBannerDismissed = _prefs!.getBool(_kTasteBannerDismissed) ?? false;

    await store.importLegacyPrefs(_prefs);
    final loaded = await store.loadRecentEvents(limit: TasteStore.softEventCap);
    _events
      ..clear()
      ..addAll(loaded);
    final blocks = await store.loadBlocks();
    _blockedTracks
      ..clear()
      ..addAll(blocks.tracks);
    _blockedArtists
      ..clear()
      ..addAll(blocks.artists);
    _tasteProfile = await store.loadTasteProfile();
    if (_tasteProfile.isComplete) {
      tasteOnboarded = true;
      await _prefs?.setBool(_kTasteOnboarded, true);
    }
    engine.persistedCoOccurrence = await store.loadCoOccurrences();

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
    notifyListeners();
  }

  Future<List<Track>> forYou({int limit = 24, String? language}) async {
    await start();
    final ranked = await engine.recommend(limit: limit, language: language);
    _cacheExplanations(ranked);
    _recordShown(ranked);
    return [for (final r in ranked) r.track];
  }

  Future<List<Track>> forSelection(
    String selection, {
    String? language,
    int limit = 24,
  }) async {
    await start();
    final ranked = await engine.recommendForSelection(
      selection,
      language: language,
      limit: limit,
    );
    _cacheExplanations(ranked);
    _recordShown(ranked);
    return [for (final r in ranked) r.track];
  }

  /// Songs that follow on from [seed]. Pass [onScreen] false when they go
  /// straight into the queue: autoplay reaching a song the listener never saw
  /// offered is not them choosing it.
  Future<List<Track>> radio(
    Track seed, {
    int limit = 16,
    bool onScreen = true,
  }) async {
    await start();
    final ranked = await engine.recommend(
      seed: seed,
      limit: limit,
      radio: true,
    );
    _cacheExplanations(ranked);
    if (onScreen) _recordShown(ranked);
    return [for (final r in ranked) r.track];
  }

  Future<List<({String id, String title, List<Track> tracks})>>
  dynamicMixes({
    String? language,
    Iterable<Track> exclude = const [],
  }) async {
    await start();
    if (!personalization) return const [];
    final mixes = await engine.dynamicMixes(
      language: language,
      exclude: exclude,
    );
    for (final mix in mixes) {
      engine.rememberTracks(mix.tracks);
    }
    return mixes;
  }

  Future<List<({String id, String title, List<Track> tracks})>>
  dynamicMixesForSelection(
    String selection, {
    String? language,
    int limit = 12,
    Iterable<Track> exclude = const [],
  }) async {
    await start();
    if (!personalization) return const [];
    final mixes = await engine.dynamicMixesForSelection(
      selection,
      language: language,
      limit: limit,
      exclude: exclude,
    );
    for (final mix in mixes) {
      engine.rememberTracks(mix.tracks);
    }
    return mixes;
  }

  /// Songs for a mood, without anything the listener blocked or hid.
  Future<List<Track>> moodMix(
    String mood, {
    required List<String> languages,
    int limit = 25,
  }) async {
    await start();
    final tracks = await repository.moodTracks(
      mood,
      languages: languages,
      limit: limit + 10,
    );
    return engine.allowed(tracks).take(limit).toList();
  }

  RankedTrack? explanationFor(String trackId) => _explanations[trackId];

  List<({String artist, double score})> topArtists({int limit = 8}) {
    final snapshot = engine.snapshot();
    final entries = snapshot.longArtists.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in entries.take(limit))
        if (e.value > 0) (artist: _titleCase(e.key), score: e.value),
    ];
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
      if (e.source == RecEvent.onboardingSource) continue;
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

  /// Plays [seed] now and fills Up Next like YouTube / Spotify radio.
  ///
  /// Only the tapped song starts. The search result page is never the queue —
  /// Next comes from station / similar / artist radio seeded by [seed], then
  /// ordered so the same singer and related songs lead without flooding one
  /// artist. Same-work covers and listening history stay out.
  Future<void> playFromSearch(Track seed) async {
    await playSeedRadio(seed);
  }

  /// Starts [seed] alone, then appends recommended tracks for continuous play.
  Future<void> playSeedRadio(Track seed) async {
    _filling = true;
    try {
      await player.playTracks([seed]);
      player.markRadioSession();
      if (player.current?.id != seed.id) return;
      await _fillRadioTail(seed, limit: 12);
    } catch (e) {
      debugPrint('Radio queue failed: $e');
    } finally {
      _filling = false;
    }
  }

  /// Refills only the radio tail lane of the queue.
  Future<void> _fillRadioTail(Track seed, {int limit = 12}) async {
    if (!autoplay) return;
    _filling = true;
    try {
      final sess = player.session;
      // A radio session also keeps the song it started from in view, however
      // far the queue has moved on.
      final anchor =
          sess != null && sess.radioMode && sess.anchor.id != seed.id
          ? sess.anchor
          : null;
      // A radio session is filled from the song it started with. Filling from
      // the current song let every refill wander a step further.
      final home = anchor ?? seed;
      final size = math.max(limit * 3, 36);
      var pool = await radio(home, limit: size, onScreen: false);
      if (player.current?.id != seed.id) return;

      final history = library.recent;
      final dismissed = sess?.dismissed ?? const <String>{};
      List<Track> pick(Track lead) => UpNext.pick(
        seed: lead,
        pool: [
          for (final t in pool)
            if (!dismissed.contains(t.id)) t,
        ],
        limit: limit,
        avoid: [seed, ...history],
        anchor: anchor,
      );
      var next = pick(home);
      // The starting song has run out of new songs. The current one helps.
      if (anchor != null && next.length < limit * 2 ~/ 3) {
        final more = await radio(seed, limit: size, onScreen: false);
        if (player.current?.id != seed.id) return;
        final have = {for (final t in pool) t.id};
        final devotional = songKind(anchor) == SongKind.devotional;
        pool = [
          ...pool,
          for (final t in more)
            if (!have.contains(t.id) && (!devotional || looksDevotional(t))) t,
        ];
        next = pick(home);
      }

      final radioSession = player.session?.radioMode ?? player.queue.length <= 1;
      if (radioSession) {
        await player.replaceRadioTail(next);
      } else {
        await player.appendRadioTail(next);
      }
    } catch (e) {
      debugPrint('Radio tail fill failed: $e');
    } finally {
      _filling = false;
    }
  }

  void markNotInterested(Track track) {
    _blockedTracks.add(track.id);
    _add(RecEventType.notInterested, track: track, source: 'actions');
    unawaited(_persistBlocks());
    engine.clearCache();
    notifyListeners();
  }

  void lessLikeThis(Track track) {
    _add(RecEventType.lessLikeThis, track: track, source: 'actions');
    engine.clearCache();
    notifyListeners();
  }

  void hideArtist(Track track) {
    final artist = ContentSimilarity.primaryArtist(track);
    if (artist.isEmpty) return;
    _blockedArtists.add(artist);
    _add(RecEventType.hideArtist, track: track, source: 'actions');
    unawaited(_persistBlocks());
    engine.clearCache();
    notifyListeners();
  }

  Future<void> unblockArtist(String artist) async {
    final key = artist.trim().toLowerCase();
    _blockedArtists.remove(key);
    await _forgetRecent(
      (e) =>
          e.type == RecEventType.hideArtist &&
          (e.artist ?? '').split(',').first.trim().toLowerCase() == key,
    );
    await _persistBlocks();
    engine
      ..blockedArtists = _blockedArtists
      ..clearCache();
    notifyListeners();
  }

  Future<void> unblockTrack(String trackId) async {
    _blockedTracks.remove(trackId);
    await _forgetRecent(
      (e) => e.type == RecEventType.notInterested && e.trackId == trackId,
    );
    await _persistBlocks();
    engine
      ..blockedTracks = _blockedTracks
      ..clearCache();
    notifyListeners();
  }

  /// How long after hiding something an unblock still counts as Undo.
  static const _undoWindow = Duration(seconds: 15);

  /// Undo takes back the dislike as well as the block. Unblocking later keeps
  /// the history.
  Future<void> _forgetRecent(bool Function(RecEvent event) matches) async {
    final cutoff = DateTime.now().subtract(_undoWindow);
    final ids = {
      for (final e in _events)
        if (e.at.isAfter(cutoff) && matches(e)) e.id,
    };
    if (ids.isEmpty) return;
    _events.removeWhere((e) => ids.contains(e.id));
    _pendingWrites.removeWhere((e) => ids.contains(e.id));
    engine.ingest(_events);
    try {
      await store.deleteEvents(ids.toList());
    } catch (e) {
      debugPrint('Undo could not forget the event: $e');
    }
  }

  Future<void> completeTasteOnboarding(TasteProfile profile) async {
    final completed = TasteProfile(
      languages: profile.languages,
      artistIds: profile.artistIds,
      artistNames: profile.artistNames,
      genres: profile.genres,
      completedAt: DateTime.now(),
    );
    _tasteProfile = completed;
    await store.saveTasteProfile(completed);
    tasteOnboarded = true;
    await _prefs?.setBool(_kTasteOnboarded, true);

    final settings = languageSettings;
    if (settings != null && completed.languages.isNotEmpty) {
      await settings.setManualLanguages(completed.languages);
    }

    // Genres stay on the profile, where the engine reads them. Logged as
    // searches they became a "Because you searched" row nobody searched for.
    for (final name in completed.artistNames) {
      _add(
        RecEventType.tasteSeed,
        artist: name,
        source: RecEvent.onboardingSource,
      );
      _add(
        RecEventType.artistFollowed,
        artist: name,
        source: RecEvent.onboardingSource,
      );
    }
    engine.clearCache();
    notifyListeners();
  }

  Future<void> retakeTasteOnboarding() async {
    await store.clearTasteProfile();
    _tasteProfile = TasteProfile.empty;
    tasteOnboarded = false;
    tasteBannerDismissed = false;
    await _prefs?.setBool(_kTasteOnboarded, false);
    await _prefs?.setBool(_kTasteBannerDismissed, false);
    notifyListeners();
  }

  Future<void> dismissTasteBanner() async {
    tasteBannerDismissed = true;
    await _prefs?.setBool(_kTasteBannerDismissed, true);
    notifyListeners();
  }

  void recordImpression(String itemId, String sectionId, {bool wasPlayed = false}) {
    if (itemId.isEmpty) return;
    unawaited(store.recordImpression(itemId, sectionId, wasPlayed: wasPlayed));
  }

  void recordImpressions(List<Track> tracks, String sectionId) {
    if (tracks.isEmpty) return;
    for (final t in tracks) {
      if (t.id.isNotEmpty) {
        unawaited(store.recordImpression(t.id, sectionId));
      }
    }
  }

  bool get showTasteBanner =>
      !tasteOnboarded && !tasteBannerDismissed && personalization;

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
    _pendingWrites.clear();
    _blockedTracks.clear();
    _blockedArtists.clear();
    _shown.clear();
    _explanations.clear();
    _tasteProfile = TasteProfile.empty;
    tasteOnboarded = false;
    await store.clearAll();
    await _prefs?.setBool(_kTasteOnboarded, false);
    engine
      ..persistedCoOccurrence = const {}
      ..blockedTracks = _blockedTracks
      ..blockedArtists = _blockedArtists
      ..ingest(_events)
      ..clearCache();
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
      _playsInSession++;
      engine.continuousPlay = _playsInSession >= 2;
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
    final radioMode = player.session?.radioMode == true;
    final remaining = radioMode
        ? player.session!.radioTail.length
        : player.upNext.length;
    final threshold = radioMode ? 4 : 2;
    if (remaining <= threshold) unawaited(_maybeFill());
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
      if (pos.inSeconds < 30) {
        _earlySkipEvents.add(track);
      }
      _maybeEaseOffArtist(track);
    }
  }

  /// Four early skips in two weeks, with nothing finished or liked, asks for
  /// less of an artist for a while. It is not a block: only the listener hides
  /// an artist, and a run of skips can just be the wrong mood.
  void _maybeEaseOffArtist(Track track) {
    final artist = ContentSimilarity.primaryArtist(track);
    if (artist.isEmpty) return;
    final cutoff = DateTime.now().subtract(const Duration(days: 14));
    var skips = 0;
    for (final e in _events.reversed) {
      if (e.at.isBefore(cutoff)) break;
      if ((e.artist ?? '').split(',').first.trim().toLowerCase() != artist) {
        continue;
      }
      switch (e.type) {
        case RecEventType.trackCompleted ||
            RecEventType.trackLiked ||
            RecEventType.trackSaved ||
            RecEventType.lessLikeThis:
          return;
        case RecEventType.trackSkipped when (e.positionMs ?? 0) < 30000:
          skips++;
        default:
          break;
      }
    }
    if (skips < 4) return;
    _add(RecEventType.lessLikeThis, track: track, source: 'skips');
    engine.clearCache();
  }

  Future<void> _maybeFill() async {
    if (!autoplay || _filling) return;
    if (player.loopMode != LoopMode.off) return;
    final curr = player.current;
    if (curr == null) return;
    final sess = player.session;
    if (sess != null && sess.radioMode) {
      if (sess.radioTail.length <= 4) {
        await _fillRadioTail(curr, limit: 12);
      }
      return;
    }
    // Album / playlist / liked lists keep their own upcoming songs. Radio
    // only extends the session after that list is nearly finished.
    if (player.upNext.length <= 2) {
      await _fillRadioTail(curr, limit: 12);
    }
  }

  Future<void> _continueIfQueueEnded() async {
    if (!autoplay || player.loopMode != LoopMode.off) return;
    if (player.upNext.isNotEmpty) return;
    final seed = player.current;
    if (seed == null) return;
    await _fillRadioTail(seed, limit: 12);
  }

  void _cacheExplanations(List<RankedTrack> ranked) {
    for (final item in ranked) {
      _explanations[item.track.id] = item;
    }
    if (_explanations.length > 200) {
      final keys = _explanations.keys.take(_explanations.length - 200).toList();
      for (final key in keys) {
        _explanations.remove(key);
      }
    }
  }

  void _recordShown(List<RankedTrack> ranked) {
    for (final item in ranked) {
      // Once per session is enough to learn from, and keeps the log small.
      if (!_shown.add(item.track.id)) continue;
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
    final now = DateTime.now();
    final duplicate = _events.reversed
        .take(12)
        .any(
          (e) =>
              e.type == type &&
              e.trackId == id &&
              e.artist == (track?.artist ?? artist) &&
              e.query == query &&
              e.sessionId == sessionId &&
              now.difference(e.at) < const Duration(seconds: 8),
        );
    if (duplicate) return;

    final event = RecEvent(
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
    );
    _events.add(event);
    _pendingWrites.add(event);
    if (track != null) engine.rememberTracks([track]);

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
      _shown.clear();
      _playsInSession = 0;
      engine.continuousPlay = false;
    }
    _sessionTouched = now;
  }

  void _scheduleFlush() {
    _flush?.cancel();
    _flush = Timer(const Duration(milliseconds: 400), _flushNow);
  }

  Future<void> _flushNow() async {
    if (_pendingWrites.isEmpty) return;
    final batch = List<RecEvent>.from(_pendingWrites);
    _pendingWrites.clear();
    try {
      await store.insertEvents(batch);
      await store.pruneEvents();
      _scheduleCoOccurrencePersist();
    } catch (e) {
      debugPrint('TasteStore flush failed: $e');
      _pendingWrites.insertAll(0, batch);
    }
  }

  void _scheduleCoOccurrencePersist() {
    _coFlush?.cancel();
    _coFlush = Timer(const Duration(seconds: 2), () async {
      try {
        final graph = engine.collaborative.exportGraph();
        await store.replaceCoOccurrences(graph);
        engine.persistedCoOccurrence = graph;
      } catch (e) {
        debugPrint('Co-occurrence persist failed: $e');
      }
    });
  }

  Future<void> _persistBlocks() async {
    engine
      ..blockedTracks = _blockedTracks
      ..blockedArtists = _blockedArtists;
    await store.replaceBlocks(tracks: _blockedTracks, artists: _blockedArtists);
  }

  static String _titleCase(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');

  @override
  void dispose() {
    _flush?.cancel();
    _coFlush?.cancel();
    _pendingWrites.clear();
    _earlySkipEvents.close();
    library.removeListener(_onLibrary);
    player.removeListener(_onPlayer);
    unawaited(_positionSub?.cancel());
    // Leave TasteStore open — pending/batched writes and hot reload must not
    // race a closed sqflite handle. Process exit closes the DB file.
    super.dispose();
  }
}
