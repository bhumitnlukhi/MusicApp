import '../data/models.dart';
import '../state/library_controller.dart';
import 'models.dart';

/// Item-item collaborative signals from this device only.
///
/// There is no shared user graph, so ALS / LightFM across listeners cannot
/// run. Co-listening inside the user's sessions and playlists is the implicit
/// collaborative signal that actually exists.
class CollaborativeIndex {
  CollaborativeIndex();

  final Map<String, Map<String, double>> _neighbors = {};

  void rebuild({
    required List<RecEvent> events,
    required LibraryController library,
    Map<String, Map<String, double>>? persisted,
  }) {
    _neighbors.clear();
    if (persisted != null) {
      for (final entry in persisted.entries) {
        _neighbors[entry.key] = Map<String, double>.from(entry.value);
      }
    }
    final sessions = <String, List<String>>{};
    for (final event in events) {
      final id = event.trackId;
      if (id == null || id.isEmpty) continue;
      if (event.type != RecEventType.trackStarted &&
          event.type != RecEventType.trackCompleted &&
          event.type != RecEventType.searchPlayed) {
        continue;
      }
      sessions.putIfAbsent(event.sessionId, () => []).add(id);
    }
    for (final ids in sessions.values) {
      _link(ids);
    }
    for (final playlist in library.playlists) {
      _link([for (final t in playlist.tracks) t.id]);
    }
    _link([for (final t in library.liked) t.id], weight: 1.4);
  }

  /// Snapshot for SQLite persistence (undirected pairs).
  Map<String, Map<String, double>> exportGraph() {
    final out = <String, Map<String, double>>{};
    for (final entry in _neighbors.entries) {
      out[entry.key] = Map<String, double>.from(entry.value);
    }
    return out;
  }

  void loadGraph(Map<String, Map<String, double>> graph) {
    _neighbors
      ..clear()
      ..addAll({
        for (final e in graph.entries) e.key: Map<String, double>.from(e.value),
      });
  }

  void _link(List<String> ids, {double weight = 1}) {
    final unique = <String>[];
    for (final id in ids) {
      if (unique.isEmpty || unique.last != id) unique.add(id);
    }
    for (var i = 0; i < unique.length; i++) {
      for (var j = i + 1; j < unique.length && j <= i + 4; j++) {
        final a = unique[i];
        final b = unique[j];
        if (a == b) continue;
        final w = weight / (j - i);
        _neighbors.putIfAbsent(a, () => {})[b] = (_neighbors[a]![b] ?? 0) + w;
        _neighbors.putIfAbsent(b, () => {})[a] = (_neighbors[b]![a] ?? 0) + w;
      }
    }
  }

  /// 0..1 score from co-occurrence with [seedIds].
  double score(String trackId, Iterable<String> seedIds) {
    var best = 0.0;
    var mass = 0.0;
    for (final seed in seedIds) {
      final n = _neighbors[seed]?[trackId] ?? 0;
      if (n > best) best = n;
      mass += n;
    }
    if (best <= 0) return 0;
    return (mass / (mass + 3)).clamp(0.0, 1.0);
  }

  List<String> neighborsOf(String trackId, {int limit = 12}) {
    final row = _neighbors[trackId];
    if (row == null) return const [];
    final entries = row.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in entries.take(limit)) e.key];
  }
}

/// First-order Markov chain over the songs this user actually played next.
/// A GRU or SASRec needs far more transitions than a single device has, so
/// the sequential model stays a smoothed transition table until that data
/// exists.
class SequentialModel {
  final Map<String, Map<String, int>> _next = {};
  final Map<String, int> _fromCount = {};

  void rebuild(List<RecEvent> events) {
    _next.clear();
    _fromCount.clear();
    String? prev;
    String? session;
    for (final event in events) {
      if (event.type != RecEventType.trackStarted &&
          event.type != RecEventType.trackCompleted &&
          event.type != RecEventType.searchPlayed) {
        continue;
      }
      final id = event.trackId;
      if (id == null) continue;
      if (prev != null && session == event.sessionId && prev != id) {
        _next.putIfAbsent(prev, () => {})[id] = (_next[prev]![id] ?? 0) + 1;
        _fromCount[prev] = (_fromCount[prev] ?? 0) + 1;
      }
      prev = id;
      session = event.sessionId;
    }
  }

  double probability(String? previousId, String candidateId) {
    if (previousId == null) return 0;
    final count = _next[previousId]?[candidateId] ?? 0;
    final total = _fromCount[previousId] ?? 0;
    if (total == 0) return 0;
    // Add-one smoothing so one transition is evidence, not certainty.
    return (count + 0.15) / (total + 1);
  }
}

/// Songs that share a playlist with [seed], used as playlist co-occurrence
/// candidates when those tracks are already on device.
List<Track> playlistNeighbors(LibraryController library, Set<String> seedIds) {
  final out = <String, Track>{};
  for (final playlist in library.playlists) {
    final hit = playlist.tracks.any((t) => seedIds.contains(t.id));
    if (!hit) continue;
    for (final track in playlist.tracks) {
      out[track.id] = track;
    }
  }
  return out.values.toList();
}
