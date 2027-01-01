import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:music_app/state/in_app_review_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeInAppReview implements InAppReview {
  _FakeInAppReview({this.available = true});

  final bool available;
  bool requested = false;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> requestReview() async {
    requested = true;
  }

  @override
  Future<void> openStoreListing({String? appStoreId, String? microsoftStoreId}) async {
    requested = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InAppReviewController tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Initial launch does not prompt review', () async {
      final fakeReview = _FakeInAppReview();
      final controller = InAppReviewController(inAppReview: fakeReview);
      await controller.start();

      expect(controller.launchCount, equals(1));
      expect(controller.shouldPrompt, isFalse);
    });

    Future<InAppReviewController> launch(DateTime now) async {
      final controller = InAppReviewController(
        inAppReview: _FakeInAppReview(),
        now: () => now,
      );
      await controller.start();
      return controller;
    }

    Future<void> finishSongs(int count) async {
      for (var i = 0; i < count; i++) {
        await InAppReviewController.recordFinishedSong();
      }
    }

    final day1 = DateTime(2027);
    final day5 = DateTime(2027, 1, 5);

    test('Second launch alone does not prompt', () async {
      await launch(day1);
      expect((await launch(day1)).shouldPrompt, isFalse);
    });

    test('Prompts after ten finished songs and a few days', () async {
      await launch(day1);
      await finishSongs(9);
      expect((await launch(day5)).shouldPrompt, isFalse);
      await finishSongs(1);
      expect((await launch(day5)).shouldPrompt, isTrue);
    });

    test('Never prompts on the first days', () async {
      await launch(day1);
      await finishSongs(50);
      expect((await launch(DateTime(2027, 1, 3))).shouldPrompt, isFalse);
    });

    test('Triggering native review requests Play Store review', () async {
      final fakeReview = _FakeInAppReview();
      final controller = InAppReviewController(inAppReview: fakeReview);
      await controller.start();

      await controller.triggerNativeReview();
      expect(fakeReview.requested, isTrue);
      expect(controller.completed, isTrue);
      expect(controller.shouldPrompt, isFalse);
    });

    test('without the review dialog the store never opens on its own', () async {
      final fakeReview = _FakeInAppReview(available: false);
      await finishSongs(InAppReviewController.minFinishedSongs);
      var prompts = 0;
      for (var day = 1; day <= 12; day++) {
        final controller = InAppReviewController(
          inAppReview: fakeReview,
          now: () => DateTime(2027, 1, day),
        );
        await controller.start();
        if (controller.shouldPrompt) {
          prompts++;
          await controller.triggerNativeReview();
        }
      }
      expect(prompts, greaterThan(0));
      expect(fakeReview.requested, isFalse);

      final controller = InAppReviewController(inAppReview: fakeReview);
      await controller.start();
      await controller.triggerNativeReview(userAsked: true);
      expect(fakeReview.requested, isTrue);
    });
  });
}
