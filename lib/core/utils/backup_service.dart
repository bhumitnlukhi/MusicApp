import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/search_history_store.dart';
import '../../state/equalizer_controller.dart';
import '../../state/library_controller.dart';
import '../../state/stream_quality_controller.dart';

/// JSON export & import service for local user data (likes, playlists, history, EQ, preferences).
class BackupService {
  /// App version written into the file. Keep in step with pubspec.yaml.
  static const String version = '1.5.0';

  /// Layout of the file. Files without it are format 1.
  static const int formatVersion = 2;

  /// Serializes all local library state into a portable JSON string.
  static String exportBackupJson(BuildContext context) {
    final library = context.read<LibraryController>();
    final eq = context.read<EqualizerController>();
    final quality = context.read<StreamQualityController>();
    final searchHistory = context.read<SearchHistoryStore>();

    final data = <String, dynamic>{
      'version': version,
      'formatVersion': formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'likedTracks': library.liked.map((t) => t.toJson()).toList(),
      'playlists': library.playlists.map((p) => p.toJson()).toList(),
      'recentTracks': library.recent.map((t) => t.toJson()).toList(),
      'savedAlbums': library.savedAlbums.map((a) => a.toJson()).toList(),
      'followedArtists': library.followedArtists.map((a) => a.toJson()).toList(),
      'equalizer': {
        'enabled': eq.enabled,
        'preset': eq.preset.name,
        'gains': eq.gains,
      },
      'streamQuality': quality.quality.name,
      'searchHistory': searchHistory.history,
    };

    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Restores library state from a JSON string payload.
  static Future<bool> restoreBackupJson(
    BuildContext context,
    String jsonString,
  ) async {
    try {
      final dynamic parsed = jsonDecode(jsonString);
      if (parsed is! Map<String, dynamic>) return false;

      final library = context.read<LibraryController>();
      final eq = context.read<EqualizerController>();
      final quality = context.read<StreamQualityController>();
      final searchHistory = context.read<SearchHistoryStore>();

      // Library. Everything is parsed first, so a broken file changes nothing.
      library.merge(
        liked: _readList(parsed['likedTracks'], Track.fromJson),
        playlists: _readList(parsed['playlists'], UserPlaylist.fromJson),
        recent: _readList(parsed['recentTracks'], Track.fromJson),
        albums: _readList(parsed['savedAlbums'], AlbumSummary.fromJson),
        artists: _readList(parsed['followedArtists'], ArtistSummary.fromJson),
      );

      // Restore Equalizer
      final eqMap = parsed['equalizer'] as Map<String, dynamic>?;
      if (eqMap != null) {
        final enabled = eqMap['enabled'] as bool? ?? false;
        final presetName = eqMap['preset'] as String?;
        await eq.setEnabled(enabled);
        if (presetName != null) {
          final preset = EqualizerPreset.values.firstWhere(
            (p) => p.name == presetName,
            orElse: () => EqualizerPreset.flat,
          );
          await eq.setPreset(preset);
          final gains = eqMap['gains'] as List<dynamic>?;
          if (preset == EqualizerPreset.custom && gains != null) {
            for (var i = 0; i < gains.length; i++) {
              await eq.setBandGain(i, (gains[i] as num).toDouble());
            }
          }
        }
      }

      // Restore Quality
      final qualityName = parsed['streamQuality'] as String?;
      if (qualityName != null) {
        final q = StreamQuality.values.firstWhere(
          (sq) => sq.name == qualityName,
          orElse: () => StreamQuality.high,
        );
        await quality.setQuality(q);
      }

      // Restore Search History
      final historyList = parsed['searchHistory'] as List<dynamic>?;
      if (historyList != null) {
        // addSearch puts each one on top, so add the oldest first.
        for (final q in historyList.reversed) {
          if (q is String) {
            await searchHistory.addSearch(q);
          }
        }
      }

      return true;
    } catch (e) {
      debugPrint('BackupService restore error: $e');
      return false;
    }
  }

  static List<T> _readList<T>(
    Object? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) => [
    for (final item in (raw as List<dynamic>?) ?? const [])
      if (item is Map<String, dynamic>) fromJson(item),
  ];
}
