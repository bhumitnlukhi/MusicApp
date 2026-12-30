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

    test('Second launch triggers review prompt', () async {
      final fakeReview = _FakeInAppReview();
      final controller1 = InAppReviewController(inAppReview: fakeReview);
      await controller1.start();

      final controller2 = InAppReviewController(inAppReview: fakeReview);
      await controller2.start();

      expect(controller2.launchCount, equals(2));
      expect(controller2.shouldPrompt, isTrue);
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
      for (var launch = 1; launch <= 8; launch++) {
        final controller = InAppReviewController(inAppReview: fakeReview);
        await controller.start();
        if (controller.shouldPrompt) await controller.triggerNativeReview();
      }
      expect(fakeReview.requested, isFalse);

      final controller = InAppReviewController(inAppReview: fakeReview);
      await controller.start();
      await controller.triggerNativeReview(userAsked: true);
      expect(fakeReview.requested, isTrue);
    });
  });
}
