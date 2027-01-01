/// Credit the speech model's licence asks for.
const voiceModelCredit =
    'Speech model: Kroko ASR community model by Banafo, CC BY-SA, '
    'huggingface.co/Banafo/Kroko-ASR';

/// Phrases shown on the voice screens. Every one must be understood by the
/// intent parser: test/voice_ui_test.dart keeps that true.
const voiceExamples = <(String, List<String>)>[
  (
    'Play music',
    [
      'Play Kesariya',
      'Play songs by Arijit Singh',
      'Play my liked songs',
      'Arijit ke gaane chalao',
    ],
  ),
  (
    'Control the song',
    [
      'Pause',
      'Play',
      'Next song',
      'Previous song',
      'Go back 30 seconds',
      'Volume down',
      'Shuffle on',
      'Repeat this song',
      'Agla gaana',
    ],
  ),
  ('About this song', ['What song is this?', 'Like this song']),
  ('Move around', ['Open my library', 'Show lyrics']),
];

/// The two examples on the setup and listening sheets.
const voiceTryExamples = ['Play Kesariya', 'Next song'];
