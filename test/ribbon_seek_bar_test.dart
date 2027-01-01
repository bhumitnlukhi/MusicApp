import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/ui/widgets/ribbon.dart';

void main() {
  testWidgets('a press that turns into a drag seeks once, on release', (
    tester,
  ) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: RibbonSeekBar(
            position: const Duration(seconds: 30),
            duration: const Duration(minutes: 3),
            onSeek: seeks.add,
          ),
        ),
      ),
    );
    final box = tester.getRect(find.byType(RibbonSeekBar));
    final finger = await tester.startGesture(Offset(box.left + 160, 20));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(60, 0));
    await finger.moveBy(const Offset(180, 0));
    await tester.pump();
    expect(seeks, isEmpty);
    await finger.up();
    await tester.pumpAndSettle();
    expect(seeks, hasLength(1));
    expect(seeks.single, const Duration(seconds: 90));
  });
}
