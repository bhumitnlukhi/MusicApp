import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/ui/widgets/track_tile.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Regression: disposing the TextEditingController as soon as the route
  // returned crashed while it was still animating closed.
  testWidgets('create playlist sheet closes without errors', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final library = await LibraryController.load();
    UserPlaylist? created;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: library,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  created = await showCreatePlaylistDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // An empty name keeps the sheet open and says why.
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a playlist name'), findsOneWidget);
    expect(library.playlists, isEmpty);

    await tester.enterText(find.byType(TextField), 'Road Trip');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsNothing);
    expect(created?.name, 'Road Trip');
    expect(library.playlists.single.name, 'Road Trip');
  });
}
