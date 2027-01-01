import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manages launch and finished song counts and triggers official native Play Store / App Store review dialogs.
class InAppReviewController extends ChangeNotifier {
  InAppReviewController({InAppReview? inAppReview, DateTime Function()? now})
      : _inAppReview = inAppReview ?? InAppReview.instance,
        _now = now ?? DateTime.now;

  final InAppReview _inAppReview;
  final DateTime Function() _now;

  /// Never ask before this much real use.
  static const minFinishedSongs = 10;
  static const minAge = Duration(days: 3);

  static const _kLaunchCount = 'app_launch_count_v1';
  static const _kFirstLaunch = 'app_first_launch_ms_v1';
  static const _kFinishedSongs = 'app_review_finished_songs_v1';
  static const _kPrompted = 'app_review_prompted_v1';
  static const _kCompleted = 'app_review_completed_v1';
  static const _kNextPromptCount = 'app_review_next_prompt_v1';

  SharedPreferences? _prefs;
  int _launchCount = 0;
  bool _prompted = false;
  bool _completed = false;
  int _nextPromptCount = 2;
  bool _shouldPrompt = false;

  int get launchCount => _launchCount;
  bool get prompted => _prompted;
  bool get completed => _completed;
  bool get shouldPrompt => _shouldPrompt;

  /// Counts one song played to the end.
  static Future<void> recordFinishedSong() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final count = prefs.getInt(_kFinishedSongs) ?? 0;
      await prefs.setInt(_kFinishedSongs, count + 1);
    } catch (e) {
      debugPrint('Could not count finished song: $e');
    }
  }

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    _launchCount = (_prefs!.getInt(_kLaunchCount) ?? 0) + 1;
    await _prefs!.setInt(_kLaunchCount, _launchCount);

    _prompted = _prefs!.getBool(_kPrompted) ?? false;
    _completed = _prefs!.getBool(_kCompleted) ?? false;
    _nextPromptCount = _prefs!.getInt(_kNextPromptCount) ?? 2;

    var firstLaunch = _prefs!.getInt(_kFirstLaunch);
    if (firstLaunch == null) {
      firstLaunch = _now().millisecondsSinceEpoch;
      await _prefs!.setInt(_kFirstLaunch, firstLaunch);
    }
    final age = _now().difference(
      DateTime.fromMillisecondsSinceEpoch(firstLaunch),
    );

    if (!_completed &&
        _launchCount >= _nextPromptCount &&
        age >= minAge &&
        (_prefs!.getInt(_kFinishedSongs) ?? 0) >= minFinishedSongs) {
      _shouldPrompt = true;
    }
    notifyListeners();
  }

  /// Triggers the official native Google Play Services / App Store In-App Review dialog.
  ///
  /// Where that dialog does not exist, only a tap by the user ([userAsked])
  /// may open the store page. On its own the app asks again later.
  Future<void> triggerNativeReview({bool userAsked = false}) async {
    _shouldPrompt = false;
    _prompted = true;
    await _prefs?.setBool(_kPrompted, true);
    notifyListeners();

    try {
      if (await _inAppReview.isAvailable()) {
        await _inAppReview.requestReview();
        _completed = true;
        await _prefs?.setBool(_kCompleted, true);
      } else if (userAsked) {
        await _inAppReview.openStoreListing();
        await completeReview();
      } else {
        await remindLater();
      }
    } catch (e) {
      debugPrint('Native InAppReview failed: $e');
      await remindLater();
    }
  }

  Future<void> remindLater() async {
    _shouldPrompt = false;
    _nextPromptCount = _launchCount + 3;
    await _prefs?.setInt(_kNextPromptCount, _nextPromptCount);
    notifyListeners();
  }

  Future<void> completeReview() async {
    _shouldPrompt = false;
    _completed = true;
    await _prefs?.setBool(_kCompleted, true);
    notifyListeners();
  }
}
