import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manages launch count persistence and triggers official native Play Store / App Store review dialogs.
class InAppReviewController extends ChangeNotifier {
  InAppReviewController({InAppReview? inAppReview})
      : _inAppReview = inAppReview ?? InAppReview.instance;

  final InAppReview _inAppReview;

  static const _kLaunchCount = 'app_launch_count_v1';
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

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    _launchCount = (_prefs!.getInt(_kLaunchCount) ?? 0) + 1;
    await _prefs!.setInt(_kLaunchCount, _launchCount);

    _prompted = _prefs!.getBool(_kPrompted) ?? false;
    _completed = _prefs!.getBool(_kCompleted) ?? false;
    _nextPromptCount = _prefs!.getInt(_kNextPromptCount) ?? 2;

    if (!_completed && _launchCount >= _nextPromptCount) {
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
