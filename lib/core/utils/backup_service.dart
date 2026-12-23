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
  static const String version = '1.4.0';

  /// Serializes all local library state into a portable JSON string.
  static String exportBackupJson(BuildContext context) {
    final library = context.read<LibraryController>();
    final eq = context.read<EqualizerController>();
    final quality = context.read<StreamQualityController>();
    final searchHistory = context.read<SearchHistoryStore>();

    final data = <String, dynamic>{
      'version': version,
      'exportedAt': DateTime.now().toIso8601String(),
      'likedTracks': library.liked.map((t) => t.toJson()).toList(),
      'playlists': library.playlists.map((p) => p.toJson()).toList(),
      'recentTracks': library.recent.map((t) => t.toJson()).toList(),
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

      // Restore Liked Tracks
      final likedList = parsed['likedTracks'] as List<dynamic>?;
      if (likedList != null) {
        for (final item in likedList) {
          if (item is Map<String, dynamic>) {
            final track = Track.fromJson(item);
            if (!library.isLiked(track.id)) {
              library.toggleLike(track);
            }
          }
        }
      }

      // Restore Playlists
      final playlistsList = parsed['playlists'] as List<dynamic>?;
      if (playlistsList != null) {
        for (final item in playlistsList) {
          if (item is Map<String, dynamic>) {
            final playlist = UserPlaylist.fromJson(item);
            final created = library.createPlaylist(playlist.name);
            for (final track in playlist.tracks) {
              library.addToPlaylist(created.id, track);
            }
          }
        }
      }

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
        for (final q in historyList) {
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
}
