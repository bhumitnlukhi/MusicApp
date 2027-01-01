import 'dart:math' as math;

import '../data/models.dart';
import 'canonical_ranker.dart';
import 'query_intent.dart';
import 'text_match.dart';

enum TopResultType { track, artist, album }

class TopResult {
  const TopResult.track(this.track)
      : type = TopResultType.track,
        artist = null,
        album = null;

  const TopResult.artist(this.artist)
      : type = TopResultType.artist,
        track = null,
        album = null;

  const TopResult.album(this.album)
      : type = TopResultType.album,
        track = null,
        artist = null;

  final TopResultType type;
  final Track? track;
  final ArtistSummary? artist;
  final AlbumSummary? album;

  String get title => switch (type) {
        TopResultType.track => track?.title ?? '',
        TopResultType.artist => artist?.name ?? '',
        TopResultType.album => album?.title ?? '',
      };

  String get subtitle => switch (type) {
        TopResultType.track => '${track?.artist ?? ''} · Song',
        TopResultType.artist => 'Artist',
        TopResultType.album => '${album?.artist ?? ''} · Album',
      };

  String get imageUrl => switch (type) {
        TopResultType.track => track?.imageUrl ?? '',
        TopResultType.artist => artist?.imageUrl ?? '',
        TopResultType.album => album?.imageUrl ?? '',
      };
}

class SearchAssemblerResult {
  const SearchAssemblerResult({
    this.topResult,
    this.tracks = const [],
    this.artists = const [],
    this.albums = const [],
  });

  final TopResult? topResult;
  final List<Track> tracks;
  final List<ArtistSummary> artists;
  final List<AlbumSummary> albums;
}

class SearchAssembler {
  SearchAssembler._();

  /// Lays out search results: the best single answer, then the rest.
  ///
  /// Shows only what the search returned. An artist or album made up from a
  /// song's credits has no id of its own and would open the wrong page.
  static SearchAssemblerResult assemble({
    required String query,
    required List<Track> tracks,
    required List<ArtistSummary> artists,
    required List<AlbumSummary> albums,
    List<String>? listenerLanguages,
    List<String>? knownArtists,
  }) {
    final intent = QueryIntent.classify(query, knownArtists: knownArtists);
    if (!_hasMatch(intent, tracks, artists, albums)) {
      return const SearchAssemblerResult();
    }

    final ranked = CanonicalRanker.rankForListener(
      tracks,
      query,
      listenerLanguages ?? const [],
    );
    final people = _people(intent, ranked, artists);
    final top = _pickTop(intent, ranked, people, albums);

    return SearchAssemblerResult(
      topResult: top,
      tracks: [
        for (final t in ranked)
          if (t.id != top?.track?.id) t,
      ],
      artists: [
        for (final a in people)
          if (!identical(a, top?.artist)) a,
      ],
      albums: [
        for (final a in albums)
          if (!identical(a, top?.album)) a,
      ],
    );
  }

  /// Whether [text] has at least [share] of the query's words, or the query
  /// itself with the spaces left out.
  static bool _matches(QueryIntent intent, String text, {double share = 0}) {
    final words = foldWords(text);
    final compact = intent.cleanedQuery.replaceAll(' ', '');
    if (compact.length >= 3 && words.join().contains(compact)) return true;
    final found = wordCoverage(intent.tokens, words);
    return found > 0 && found >= share;
  }

  /// The catalog answers any text, even random letters, with something. When
  /// nothing it sent has even one word of the query, that is "no results".
  static bool _hasMatch(
    QueryIntent intent,
    List<Track> tracks,
    List<ArtistSummary> artists,
    List<AlbumSummary> albums,
  ) {
    // Titles are stored in Latin letters, so other scripts cannot be compared.
    if (intent.isDescriptive || !intent.isLatin) {
      return true;
    }
    return tracks.any(
          (t) => _matches(intent, '${t.title} ${t.artist} ${t.album}'),
        ) ||
        artists.any((a) => _matches(intent, a.name)) ||
        albums.any((a) => _matches(intent, '${a.title} ${a.artist}'));
  }

  /// [artists] without joint credits ("Pritam & Arijit Singh" next to "Arijit
  /// Singh") and without names that match neither the query nor the songs.
  static List<ArtistSummary> _people(
    QueryIntent intent,
    List<Track> tracks,
    List<ArtistSummary> artists,
  ) {
    // Accounts called "Hindi Sad Songs" are not what "sad hindi songs" is for.
    if (intent.isDescriptive && tracks.isNotEmpty) return const [];
    final names = {for (final a in artists) foldText(a.name)};
    final comparable = intent.isLatin;
    return [
      for (final a in artists)
        if (!a.name.contains(_listMark) &&
            !a.name.split('&').skip(1).any((n) => names.contains(foldText(n))) &&
            (!comparable ||
                _matches(intent, a.name, share: 0.5) ||
                tracks.any((t) => isCredited(t, id: a.id, name: a.name))))
          a,
    ];
  }

  static final _listMark = RegExp(r'[,|]');

  static TopResult? _pickTop(
    QueryIntent intent,
    List<Track> tracks,
    List<ArtistSummary> artists,
    List<AlbumSummary> albums,
  ) {
    String titleOf(Track t) =>
        foldText(CanonicalRanker.cleanTrackTitle(t.title));

    final artist = _artistFor(intent, tracks, artists, titleOf);
    if (artist != null) return TopResult.artist(artist);

    final film = _albumFor(intent, tracks, albums, titleOf);
    if (film != null) return TopResult.album(film);

    if (tracks.isNotEmpty) return TopResult.track(tracks.first);
    if (artists.isNotEmpty) return TopResult.artist(artists.first);
    if (albums.isNotEmpty) return TopResult.album(albums.first);
    return null;
  }

  /// The film or album this query names, when it is meant more than any song.
  static AlbumSummary? _albumFor(
    QueryIntent intent,
    List<Track> tracks,
    List<AlbumSummary> albums,
    String Function(Track) titleOf,
  ) {
    // A compilation that happens to be called "Old Hindi Songs" is no better
    // than the songs of that era.
    if (intent.era != null && tracks.isNotEmpty) return null;
    final words = foldWords(intent.cleanedQuery);
    final name = intent.isDescriptive
        ? intent.cleanedQuery
        : CanonicalRanker.namingWords(words).join(' ');
    final named = [
      for (final a in albums)
        if (foldText(a.title) == name ||
            foldText(a.title) == intent.cleanedQuery)
          a,
    ];
    if (named.isEmpty) return null;
    final first = tracks.firstOrNull;
    if (first == null) return named.first;
    // "jawan songs" asks for a collection.
    if (!intent.isDescriptive &&
        (words.contains('songs') || words.contains('gaane'))) {
      return named.first;
    }

    int plays(Track t) => t.playCount ?? 0;
    final title = titleOf(first);
    final songLeads =
        title == name ||
        title.startsWith('$name ') ||
        title.startsWith(intent.cleanedQuery) ||
        // Spelled slightly differently, and clearly a hit.
        (closeMatch(title, name) && plays(first) >= 10000000);
    if (!songLeads) return named.first;

    // The film of that name can be far bigger than a song that shares it. A
    // film shows as songs with other titles on an album of that name.
    final fromFilm = [
      for (final t in tracks)
        if (titleOf(t) != name &&
            (CanonicalRanker.filmOf(t) ?? foldText(t.album)) == name)
          t,
    ];
    if (fromFilm.length < 2 ||
        fromFilm.contains(first) ||
        !fromFilm.any((t) => plays(t) > 0 && plays(t) >= 2 * plays(first))) {
      return null;
    }
    return named
            .where(
              (a) => fromFilm.any(
                (t) => creditedNames(
                  t,
                ).any((n) => foldText(a.artist).contains(foldText(n))),
              ),
            )
            .firstOrNull ??
        named.first;
  }

  /// The artist this query names: in full ("arijit singh"), misspelled
  /// ("arjit sing") or in part ("arijit").
  ///
  /// The catalog has empty artist pages for almost any word, so the songs
  /// decide: they must be mostly by that artist.
  static ArtistSummary? _artistFor(
    QueryIntent intent,
    List<Track> tracks,
    List<ArtistSummary> artists,
    String Function(Track) titleOf,
  ) {
    if (intent.isDescriptive) return null;
    final wanted = intent.cleanedQuery;
    bool named(ArtistSummary a) =>
        closeMatch(a.name, wanted) ||
        (wanted.length >= 4 && foldText(a.name).startsWith(wanted));

    final options = artists.where(named).toList();
    if (options.isEmpty) return null;
    if (tracks.isEmpty) return options.first;

    final lead = tracks.take(5).toList();
    int songsBy(ArtistSummary a) =>
        lead.where((t) => isCredited(t, id: a.id, name: a.name)).length;

    var best = options.first;
    for (final option in options.skip(1)) {
      if (songsBy(option) > songsBy(best)) best = option;
    }
    if (songsBy(best) * 2 <= lead.length) return null;

    // Cover accounts name themselves after hits ("Shape of You"). The song is
    // meant when the version by somebody else is the one people play.
    int plays(Iterable<Track> of) =>
        of.fold(0, (most, t) => math.max(most, t.playCount ?? 0));
    final (own, others) = (<Track>[], <Track>[]);
    for (final t in tracks) {
      (isCredited(t, id: best.id, name: best.name) ? own : others).add(t);
    }
    final song = others.where((t) => titleOf(t) == wanted);
    return song.isNotEmpty && plays(song) >= plays(own) ? null : best;
  }
}
