import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/ui/screens/lyrics_screen.dart';
import 'package:music_app/ui/screens/now_playing_screen.dart';
import 'package:music_app/ui/voice/voice_button.dart';
import 'package:music_app/ui/voice/voice_examples.dart';
import 'package:music_app/ui/voice/voice_help_screen.dart';
import 'package:music_app/ui/widgets/common.dart';
import 'package:music_app/ui/widgets/mini_player.dart';
import 'package:music_app/voice/intent_parser.dart';
import 'package:music_app/voice/speech_engine.dart';
import 'package:music_app/voice/voice_controller.dart';
import 'package:provider/provider.dart';

import 'support/voice_app.dart';

const _small = Size(320, 568);
const _phone = Size(412, 915);
const _wide = Size(800, 360);

final _mic = find.byTooltip(voiceButtonLabel);

/// Only the one a finger can reach: hidden tabs have their own.
Future<void> _tapMic(WidgetTester tester) async {
  await tester.tap(_mic.hitTestable().last);
  await settle(tester);
}

Future<FakeVoice> _open(
  WidgetTester tester, {
  Size size = _phone,
  double textScale = 1,
  bool dark = true,
  bool reducedMotion = false,
  FakeVoice? voice,
}) async {
  final fake = voice ?? FakeVoice();
  await pumpApp(
    tester,
    size: size,
    textScale: textScale,
    dark: dark,
    reducedMotion: reducedMotion,
    voice: fake,
  );
  await _tapMic(tester);
  return fake;
}

Future<void> _set(
  WidgetTester tester,
  FakeVoice voice,
  VoidCallback change,
) async {
  voice.update(change);
  await settle(tester);
}

/// Every state of the sheet, with a text that must be on screen.
Map<String, (void Function(FakeVoice), String)> _states() => {
  'listening': ((v) => v.phase = VoicePhase.listening, 'Listening'),
  'hearing': (
    (v) {
      v.phase = VoicePhase.hearing;
      v.heard = 'Play the longest song name anyone ever asked for';
    },
    'Hearing you',
  ),
  'finding': (
    (v) {
      v.phase = VoicePhase.finding;
      v.heard = 'Play Kesariya';
    },
    'Finding it',
  ),
  'done with a song': (
    (v) {
      v.phase = VoicePhase.done;
      v.track = playingSong;
      v.message = 'Playing ${playingSong.title}';
    },
    'Not this one',
  ),
  'done': (
    (v) {
      v.phase = VoicePhase.done;
      v.message = 'Added to Liked songs';
    },
    'Added to Liked songs',
  ),
  'choosing': (
    (v) {
      v.phase = VoicePhase.choosing;
      v.choices = voiceSongs;
      v.message = 'Which one?';
    },
    'I found 3 songs',
  ),
  'not understood': (
    (v) {
      v.phase = VoicePhase.notUnderstood;
      v.heard = 'play sanj kawa';
    },
    'Say it again',
  ),
  'nothing heard': (
    (v) => v.phase = VoicePhase.notUnderstood,
    'I did not hear anything',
  ),
  'offline': ((v) => v.phase = VoicePhase.offline, 'No internet'),
  'microphone blocked': (
    (v) => v.phase = VoicePhase.microphoneBlocked,
    'Open phone settings',
  ),
  'microphone busy': (
    (v) => v.phase = VoicePhase.microphoneBusy,
    'The microphone is busy',
  ),
  'failed': ((v) => v.phase = VoicePhase.failed, 'Voice stopped working'),
  'not installed': (
    (v) => v.engineStatus = SpeechEngineStatus.notInstalled,
    'Set up voice',
  ),
  'downloading': (
    (v) {
      v.engineStatus = SpeechEngineStatus.notInstalled;
      v.installProgress = 0.42;
    },
    '42%',
  ),
  'no internet for setup': (
    (v) {
      v.engineStatus = SpeechEngineStatus.notInstalled;
      v.installError = SpeechSetupFailure.noInternet;
    },
    'Try again',
  ),
  'no space': (
    (v) {
      v.engineStatus = SpeechEngineStatus.notInstalled;
      v.installError = SpeechSetupFailure.noSpace;
    },
    'Not enough space',
  ),
  'damaged': (
    (v) {
      v.engineStatus = SpeechEngineStatus.notInstalled;
      v.installError = SpeechSetupFailure.damagedDownload;
    },
    'The download was damaged',
  ),
  'self-test failed': (
    (v) => v.engineStatus = SpeechEngineStatus.failedSelfTest,
    'Voice won\'t run on this phone',
  ),
  'checking': ((v) => v.engineStatus = null, 'Checking voice'),
};

void main() {
  test('every example on the voice screens is understood', () {
    final phrases = [
      for (final (_, list) in voiceExamples) ...list,
      ...voiceTryExamples,
      'the first one',
    ];
    for (final phrase in phrases) {
      expect(parseIntent(phrase), isNot(isA<UnknownIntent>()), reason: phrase);
    }
  });

  testWidgets('no voice UI without a voice engine', (tester) async {
    await pumpApp(tester, size: _phone, voice: FakeVoice(supported: false));
    expect(_mic, findsNothing);
    await tapNav(tester, 'Search');
    expect(_mic, findsNothing);
    await tap(tester, find.byTooltip('Settings'));
    expect(find.text('What you can say'), findsNothing);
    await finish(tester);
  });

  testWidgets('the setup explains first and asks for nothing', (tester) async {
    final voice = await _open(
      tester,
      voice: FakeVoice(engineStatus: SpeechEngineStatus.notInstalled),
    );
    expect(find.text('One-time download, about 45 MB'), findsOneWidget);
    expect(voice.calls, isNot(contains('start')));

    await tap(tester, find.text('Set up voice'));
    expect(voice.count('install'), 1);
    await tap(tester, find.text('Cancel download'));
    expect(voice.count('cancelInstall'), 1);

    await tap(tester, find.text('Set up voice'));
    await _set(tester, voice, () {
      voice.installProgress = null;
      voice.engineStatus = SpeechEngineStatus.ready;
    });
    // The microphone does not open by itself after a download.
    expect(voice.calls, isNot(contains('start')));
    await tap(tester, find.text('Start talking'));
    expect(voice.count('start'), 1);
    await finish(tester);
  });

  for (final (how, close) in <(String, Future<void> Function(WidgetTester))>[
    ('the button', (t) => tap(t, find.byTooltip('Close').hitTestable())),
    (
      'back',
      (t) async {
        await t.binding.handlePopRoute();
        await settle(t);
      },
    ),
    (
      'a drag',
      (t) async {
        await t.fling(find.text('Listening'), const Offset(0, 500), 2000);
        await settle(t);
      },
    ),
  ]) {
    testWidgets('closing with $how frees the microphone', (tester) async {
      final voice = await _open(tester);
      expect(voice.count('start'), 1);
      await close(tester);
      expect(find.text('Listening'), findsNothing);
      expect(voice.count('close'), 1);
      await finish(tester);
    });
  }

  testWidgets('the sheet closes when a request ends', (tester) async {
    final voice = await _open(tester);
    await _set(tester, voice, () {
      voice.phase = VoicePhase.done;
      voice.message = 'Paused';
    });
    await _set(tester, voice, () => voice.phase = VoicePhase.idle);
    expect(find.text('Paused'), findsNothing);
    expect(voice.count('start'), 1);
    expect(voice.count('close'), 1);
    await finish(tester);
  });

  testWidgets('buttons call the controller', (tester) async {
    final voice = await _open(tester);
    await _set(tester, voice, () {
      voice.phase = VoicePhase.done;
      voice.track = playingSong;
    });
    await tap(tester, find.text('Not this one'));
    expect(voice.count('reject'), 1);
    await _set(tester, voice, () {
      voice.phase = VoicePhase.choosing;
      voice.choices = voiceSongs;
    });
    await tap(tester, find.text('Doori (Live)'));
    expect(voice.calls, contains('choose v1'));
    // Listening for "the first one" keeps the songs on screen.
    await _set(tester, voice, () => voice.phase = VoicePhase.listening);
    expect(find.text('Dooriyan'), findsOneWidget);
    await _set(tester, voice, () {
      voice.phase = VoicePhase.microphoneBlocked;
      voice.choices = const [];
    });
    await tap(tester, find.text('Open phone settings'));
    expect(voice.count('microphone'), 1);
    await tap(tester, find.text('Keep using touch'));
    expect(voice.count('close'), 1);
    await finish(tester);
  });

  testWidgets('type it and the help page', (tester) async {
    final voice = await _open(tester);
    await _set(tester, voice, () => voice.phase = VoicePhase.notUnderstood);
    await tap(tester, find.text('Type it'));
    expect(voice.count('close'), 1);
    expect(find.text('Songs, artists or lyrics'), findsOneWidget);

    await _tapMic(tester);
    await _set(tester, voice, () => voice.phase = VoicePhase.notUnderstood);
    await tap(tester, find.text('See what you can say'));
    expect(find.byType(VoiceHelpScreen), findsOneWidget);
    await finish(tester);
  });

  testWidgets('spoken destinations open their screens', (tester) async {
    final voice = await _open(tester);
    Future<void> go(VoiceDestination to) async {
      if (find.text('Listening').evaluate().isEmpty) {
        await _tapMic(tester);
      }
      voice.destination.value = to;
      voice.update(() => voice.phase = VoicePhase.idle);
      await settle(tester);
      expect(voice.destination.value, isNull);
      expect(find.text('Listening'), findsNothing);
    }

    await go(const OpenSearch('Kesariya'));
    expect(find.widgetWithText(TextField, 'Kesariya'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    // A spoken search is shown but not saved, also after opening a result.
    await tap(tester, find.text('Song 1'));
    final history = tester
        .element(find.byType(MaterialApp))
        .read<SearchHistoryStore>();
    expect(history.history, isEmpty);

    await go(const OpenSettings());
    expect(find.text('Settings'), findsWidgets);
    await back(tester);

    await go(const OpenLyrics());
    expect(find.byType(LyricsScreen), findsOneWidget);
    await back(tester);

    await go(const OpenPlayer());
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    // Between Lyrics and Queue.
    final mic = tester.getCenter(_mic).dx;
    expect(mic, greaterThan(tester.getCenter(find.text('Lyrics')).dx));
    expect(mic, lessThan(tester.getCenter(find.text('Queue')).dx));
    await finish(tester);
  });

  testWidgets('a spoken lyric search is not recorded with its words', (
    tester,
  ) async {
    final voice = await _open(tester);
    voice.destination.value = const OpenSearch('Song 1');
    voice.update(() => voice.phase = VoicePhase.idle);
    await settle(tester);

    final tab = find.descendant(
      of: find.byType(PillTabs),
      matching: find.text('Lyrics'),
    );
    await tester.ensureVisible(tab);
    await tap(tester, tab);
    await tap(tester, find.textContaining('Song 1 · Artist'));

    final events = tester
        .element(find.byType(MaterialApp))
        .read<RecommendationController>()
        .events
        .where((e) => e.type == RecEventType.searchPlayed);
    expect(events.map((e) => e.query ?? ''), ['']);
    await finish(tester);
  });

  testWidgets('getting ready until the microphone is open', (tester) async {
    final voice = await _open(tester);
    await _set(tester, voice, () => voice.phase = VoicePhase.preparing);
    expect(find.text('Getting ready'), findsOneWidget);
    expect(find.text('Listening'), findsNothing);
    await finish(tester);
  });

  testWidgets('tells the controller about a screen reader', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final voice = await _open(tester);
    expect(voice.screenReader, isTrue);
    await finish(tester);
  });

  testWidgets('settings: state, set up, remove, help', (tester) async {
    final voice = FakeVoice();
    await pumpApp(tester, size: _phone, voice: voice);
    await tap(tester, find.byTooltip('Settings'));
    await tester.scrollUntilVisible(
      find.text('On. Installed, about 45 MB'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await settle(tester);
    await tap(tester, find.text('On. Installed, about 45 MB'));
    // The model's licence asks for this credit.
    expect(find.text(voiceModelCredit), findsOneWidget);
    await tap(tester, find.text('Remove voice data'));
    await tap(tester, find.text('Remove'));
    expect(voice.count('uninstall'), 1);
    await tap(tester, find.text('Set up voice'));
    expect(find.text('Hands full? Just say it.'), findsOneWidget);
    expect(voice.calls, isNot(contains('start')));
    await finish(tester);
  });

  testWidgets('the state is announced to screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    final voice = await _open(tester);
    await _set(tester, voice, () {
      voice.phase = VoicePhase.done;
      voice.message = 'Paused';
    });
    expect(
      tester.getSemantics(find.bySemanticsLabel('Done. Paused')),
      isSemantics(label: 'Done. Paused', isLiveRegion: true),
    );
    semantics.dispose();
    await finish(tester);
  });

  for (final (name, size, scale) in const [
    ('small', _small, 1.0),
    ('small, large text', _small, 2.0),
    ('phone, large text', _phone, 2.0),
    ('landscape', _wide, 1.0),
    ('landscape, large text', _wide, 2.0),
  ]) {
    for (final dark in [true, false]) {
      testWidgets('no overflow: $name, ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        final voice = await _open(
          tester,
          size: size,
          textScale: scale,
          dark: dark,
        );
        for (final entry in _states().entries) {
          final (apply, text) = entry.value;
          await _set(tester, voice, () {
            voice
              ..engineStatus = SpeechEngineStatus.ready
              ..installProgress = null
              ..installError = null
              ..heard = ''
              ..message = ''
              ..track = null
              ..choices = const [];
            // Setup states show while nothing is being heard.
            voice.phase = VoicePhase.idle;
            apply(voice);
          });
          if (find.text(text).evaluate().isEmpty) {
            fail('"$text" is not shown in ${entry.key}');
          }
          expect(tester.takeException(), isNull, reason: entry.key);
        }
        await finish(tester);
      });
    }

    testWidgets('buttons fit: $name', (tester) async {
      await pumpApp(tester, size: size, textScale: scale, voice: FakeVoice());
      expect(_mic, findsWidgets);
      expect(tester.getSize(_mic.last).height, greaterThanOrEqualTo(48));
      await tap(tester, find.byType(MiniPlayer));
      expect(_mic, findsOneWidget);
      await back(tester);
      await tapNav(tester, 'Search');
      expect(_mic, findsWidgets);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  }

  testWidgets('reduced motion: the ribbon stands still', (tester) async {
    final voice = await _open(tester, reducedMotion: true);
    for (final phase in [
      VoicePhase.listening,
      VoicePhase.hearing,
      VoicePhase.finding,
      VoicePhase.done,
    ]) {
      await _set(tester, voice, () => voice.phase = phase);
      voice.level.value = 1;
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await finish(tester);
  });
}
