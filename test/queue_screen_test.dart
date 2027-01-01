import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/state/accent_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/ui/screens/queue_screen.dart';
import 'package:provider/provider.dart';

import 'support/fake_just_audio.dart';

/// The same song can be in the queue more than once, so every row action has
/// to work on a position, not on a song id.
void main() {
  setUp(FakeJustAudio.install);

  Future<PlayerController> open(
    WidgetTester tester,
    Future<void> Function(PlayerController player) prepare,
  ) async {
    late PlayerController player;
    await tester.runAsync(() async {
      player = PlayerController();
      await player.playTracks(fakeTracks(3));
      await FakePlayer.settle();
      await prepare(player);
      await FakePlayer.settle();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerController>.value(value: player),
          ChangeNotifierProvider(create: (_) => AccentController(player)),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const QueueScreen()),
      ),
    );
    await _settle(tester);
    return player;
  }

  Future<void> close(WidgetTester tester, PlayerController player) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    player.dispose();
  }

  List<String> ids(PlayerController p) => [for (final t in p.queue) t.id];

  testWidgets('swiping away a second copy of the current song', (tester) async {
    final player = await open(tester, (p) => p.addToQueue(p.current!));
    expect(ids(player), ['t0', 't0', 't1', 't2']);

    await tester.drag(
      find.text(player.current!.title).last,
      const Offset(-600, 0),
    );
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(ids(player), ['t0', 't1', 't2']);
    expect(player.currentIndex, 0);

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(ids(player), ['t0', 't0', 't1', 't2']);
    await close(tester, player);
  });

  testWidgets('the remove button takes out the row that was tapped', (
    tester,
  ) async {
    // The queue is t0, t1, t2 with a second t2 right after the current song.
    final player = await open(tester, (p) => p.playNext(p.queue[2]));
    expect(ids(player), ['t0', 't2', 't1', 't2']);

    await tester.tap(find.byTooltip('Remove from queue').last);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(ids(player), ['t0', 't2', 't1']);

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(ids(player), ['t0', 't2', 't1', 't2']);
    await close(tester, player);
  });

  testWidgets('dragging a handle moves that song', (tester) async {
    final player = await open(tester, (_) async {});
    final handle = find.byIcon(Icons.drag_handle_rounded).last;

    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await _settle(tester);

    expect(tester.takeException(), isNull);
    expect(ids(player), ['t0', 't2', 't1']);
    await close(tester, player);
  });

  testWidgets('a section title is hidden when its section is empty', (
    tester,
  ) async {
    final player = await open(tester, (_) async {});
    expect(find.text('Next in queue'), findsNothing);
    expect(find.text('Coming up'), findsOneWidget);
    await close(tester, player);
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
