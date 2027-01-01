import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/voice/intent_parser.dart';

/// Expected intent (as its toString) and every phrase that must give it.
const _table = <String, List<String>>{
  'resume': [
    'play', 'resume', 'continue', 'play music', 'play the song',
    'play this song', 'resume the music', 'continue playing', 'start playing',
    'gaana chalao', 'gana bajao', 'gaana bajao', 'chalao', 'bajao',
    'gaana chalu karo', 'play karo', 'resume karo', 'gaana play kar do',
    'hey melofy play', 'please play', 'played', 'गाना चलाओ', 'गाना बजाओ',
  ],
  'pause': [
    'pause', 'pause the song', 'pause music', 'song pause karo',
    'pause kar do', 'gaana pause karo', 'paws', 'pause please',
    'zara pause karo', 'hey melofy pause', 'Pause.', 'PAUSE',
  ],
  'stop': [
    'stop', 'stop the music', 'stop playing', 'stop this song', 'band karo',
    'gaana band karo', 'gana band kar do', 'music band karo', 'roko', 'ruko',
    'rok do', 'gaana roko na', 'गाना बंद करो', 'रोको',
  ],
  'next': [
    'next', 'next song', 'next one', 'play next', 'play the next song', 'skip',
    'skip this song', 'skip it', 'nex song', 'nex', 'agla', 'agla gaana',
    'agla gana bajao', 'agla wala', 'next gaana chalao', 'next song please',
    'dusra gaana lagao', 'gaana badlo', 'song change karo', 'change the song',
    'hey melofy next song', 'अगला गाना', 'अगला गाना चलाओ',
  ],
  'previous': [
    'previous', 'previous song', 'previous one', 'play the previous song',
    'go back', 'back', 'last song', 'play the last song', 'pichla gaana',
    'pichla gana bajao', 'peechla wala', 'privious song', 'पिछला गाना',
  ],
  'volume up': [
    'volume up', 'volume badhao', 'awaaz badhao', 'awaz badha do',
    'awaaz tez karo', 'louder', 'turn it up', 'turn up the volume',
    'increase the volume', 'increase volume', 'raise the volume',
    'volume zyada karo', 'thoda volume badhao', 'volum up',
    'volume up please', 'आवाज़ बढ़ाओ',
  ],
  'volume down': [
    'volume down', 'volume kam karo', 'awaaz kam karo', 'awaz kam kar do',
    'awaaz dheere karo', 'quieter', 'softer', 'turn it down',
    'turn down the volume', 'decrease volume', 'lower the volume',
    'thoda awaaz kam karo na', 'आवाज़ कम करो',
  ],
  'volume 60': [
    'volume 60', 'set volume to 60', 'volume 60 percent',
    'set the volume to sixty percent', 'volume saath karo',
  ],
  'volume 50': ['volume fifty', 'volume half', 'volume aadha karo'],
  'volume 100': ['full volume', 'volume full karo', 'maximum volume'],
  'volume 25': ['volume twenty five', 'volume pachees karo'],
  'seek +30': [
    'forward 30 seconds', 'skip 30 seconds', 'go forward thirty seconds',
    '30 second aage', 'tees second aage karo', 'skip ahead 30 seconds',
    'fast forward 30 seconds',
  ],
  'seek -30': [
    'go back 30 seconds', 'back 30 seconds', 'rewind thirty seconds',
    '30 second peeche', 'tees second piche karo', 'rewind by 30 seconds',
  ],
  'seek +10': ['fast forward', 'thoda aage karo', 'forward ten seconds'],
  'seek -10': ['rewind', 'thoda peeche karo', 'das second peeche'],
  'seek +60': ['forward one minute', 'ek minute aage', 'skip 1 minute'],
  'restart': [
    'restart', 'restart the song', 'play again', 'play it again', 'start over',
    'from the beginning', 'shuru se chalao', 'dobara bajao',
    'phir se chalao', 'replay',
  ],
  'shuffle on': [
    'shuffle', 'shuffle on', 'turn on shuffle', 'shuffle karo',
    'shuffle chalu karo', 'shuffel on', 'start shuffle',
  ],
  'shuffle off': [
    'shuffle off', 'turn off shuffle', 'stop shuffle', 'shuffle band karo',
    'shuffle hatao',
  ],
  'repeat one': [
    'repeat', 'repeat this song', 'repeat this', 'repeat the song',
    'loop this song', 'repeat karo', 'yeh gaana repeat karo',
    'repeet this song', 'repeat one',
  ],
  'repeat all': [
    'repeat all', 'repeat the queue', 'repeat playlist', 'sab repeat karo',
  ],
  'repeat off': [
    'repeat off', 'turn off repeat', 'stop repeat', 'repeat band karo',
    'repeat hatao',
  ],
  'like': [
    'like', 'like this song', 'like it', 'i like this song',
    'i love this song', 'song like karo', 'yeh gaana like karo',
    'add this to liked songs', 'add this song to my favourites',
  ],
  'unlike': [
    'unlike', 'unlike this song', 'remove like',
    'remove this from liked songs', 'like hatao', 'remove from favorites',
    'dislike',
  ],
  'what song': [
    'what song is this', 'which song is this', "what's this song",
    'whats playing', 'what is playing', 'name of this song', 'who is singing',
    'who sang this', 'yeh kaunsa gaana hai', 'kaun sa gaana hai',
    'konsa song hai', 'gaane ka naam batao', 'kiska gaana hai',
  ],
  'song:kesariya': [
    'play kesariya', 'play the song kesariya', 'kesariya chalao',
    'kesariya bajao', 'kesariya play karo', 'kesariya gaana lagao',
    'please play kesariya', 'hey melofy play kesariya', 'kesariya sunao na',
    'bajao kesariya', 'played kesariya', 'kesariya wala gaana chalao',
  ],
  // A title that holds a command word is a title.
  'song:next to me': ['play next to me'],
  'song:stop': ['play stop', 'play the song stop'],
  'song:pause': ['play pause'],
  'song:pause by tom': ['play pause by tom'],
  "song:dont start now": ["play don't start now"],
  'song:never gonna give you up': ['play never gonna give you up'],
  'song:repeat after me': ['play repeat after me'],
  'song:volume up by rik': ['play volume up by rik'],
  'song:back to you': ['play back to you'],
  'song:like that': ['play like that'],
  'song:mat kar maya': ['play mat kar maya'],
  'song:tum hi ho by arijit singh': ['play tum hi ho by arijit singh'],
  'artist:arijit singh': [
    'play songs by arijit singh', 'play arijit singh songs',
    'arijit singh ke gaane chalao', 'arijit singh ka gaana bajao',
    'play artist arijit singh', 'play music by arijit singh',
    'arijit singh songs play karo', 'arijit singh ke songs sunao',
  ],
  'album:animal': [
    'play album animal', 'play the album animal', 'animal album chalao',
    'play songs from animal', 'play animal album',
  ],
  'playlist:gym': [
    'play my playlist gym', 'play gym playlist', 'gym playlist chalao',
    'play playlist gym', 'meri gym playlist bajao',
  ],
  'liked': [
    'play liked songs', 'play my liked songs', 'play my favourites',
    'mere liked gaane chalao', 'pasandida gaane bajao', 'liked songs',
    'play my favorite songs', 'Play my light songs', 'play my like songs',
    'play my lite songs', 'play my favorites', 'meri light songs chalao',
    'mere lite gaane bajao',
  ],
  'artist:light': ['play light songs'],
  'liked shuffle': [
    'shuffle my liked songs', 'liked songs shuffle karo',
    'shuffle liked songs',
  ],
  'mood:sad': ['play sad songs', 'sad gaane chalao', 'dard bhare gaane bajao'],
  'mood:romantic': [
    'play romantic songs', 'romantic gana bajao', 'kuch romantic sunao',
    'play some romantic music',
  ],
  'mood:party': ['play party songs', 'party wale gaane lagao'],
  'mood:workout': ['play workout music', 'gym wale gaane chalao'],
  'mood:chill': ['play some chill music', 'play lofi songs'],
  'mood:devotional': ['play devotional songs', 'bhajan chalao'],
  'open home': ['open home', 'go home', 'go to home', 'home kholo'],
  'open search': ['open search', 'search', 'search kholo'],
  'open library': [
    'open library', 'open my library', 'show my library', 'library dikhao',
    'meri library kholo', 'go to library',
  ],
  'open liked': [
    'open liked songs', 'show my liked songs', 'liked songs dikhao',
  ],
  'open player': ['open player', 'show now playing', 'player kholo'],
  'open lyrics': [
    'show lyrics', 'open the lyrics', 'lyrics dikhao', 'lyrics',
    'show me the lyrics',
  ],
  'open queue': ['open queue', 'show the queue', 'queue dikhao', 'show up next'],
  'open settings': ['open settings', 'settings kholo', 'go to settings'],
  'search:kesariya': [
    'search kesariya', 'search for kesariya', 'kesariya search karo',
    'find kesariya', 'kesariya dhundo', 'search karo kesariya',
  ],
  'cancel': [
    'cancel', 'never mind', 'nevermind', 'rehne do', 'chhodo', 'close',
    'nothing', 'kuch nahi',
  ],
  'choose 1': [
    'the first one', 'first', 'first one', 'number one', 'pehla wala', 'pehla',
  ],
  'choose 2': ['second', 'the second one', 'doosra wala', 'number two'],
  'choose 3': ['third', 'the third one', 'teesra wala', 'number three'],
  'negated': [
    "don't play the next song", 'do not skip', "don't stop", 'never play this',
    'please do not pause', 'gaana mat badlo', 'gana band mat karo',
    'mat roko', 'next mat karo', 'play mat karo', 'volume mat badhao',
    'i do not want the next song', 'no next song', 'गाना मत बदलो',
  ],
  // Nonsense, and things voice must never do.
  'unknown': [
    '', '   ', 'hmm', 'the weather is nice today',
    'what is the capital of india', 'kesariya', 'next to me',
    'stop the rain from falling down', 'i paused my studies',
    'delete my playlist', 'delete this song', 'clear the queue',
    'reset the app', 'remove all songs', 'saare gaane hatao',
    'history clear karo', 'uninstall melofy', 'call mom', 'haan',
    'tum kaise ho',
  ],
};

/// Text the on-device recognizer really returned for spoken commands.
const _recognized = <String, List<String>>{
  'next': [
    'Play the next one.', 'Flay the next one', 'Agla Ghana', 'Agla Gana',
    'Gagla Vala Bajao', 'Agla Vala Bajao', 'Skip the song.',
  ],
  'previous': [
    'Picchula Ghana', 'Picchla Gana', 'Go to the previous track.',
  ],
  'resume': ['Ghana Bajao', 'Ghana Bojao', 'Charlou Caro', 'Chalu Caro'],
  'pause': ['Cause the music'],
  'stop': ['Ganarako', 'Gana Roko', 'Bandkoro', 'Band Coro', 'Bandkaru', 'Ruka'],
  'volume down': ['Vazgamkoro'],
  'volume up': ['Volume testauro'],
  'shuffle on': ['Shuffle chalookaro', 'Suffal Chalu Karum.'],
  'shuffle off': ['Shuffle of'],
  'repeat one': ['Repeat the Psalm'],
  'restart': ['Yegana Dobara Bajao'],
  'like': ['Yegana like Kuru', 'Like the song'],
  'unlike': ['Remove from light songs', 'Remove from like songs'],
  'liked': ['Play like songs'],
  'what song': ['Yay Kon Sagana Haya', 'Jaekon Sagana Hay'],
  'open search': ['OpenSearch', 'OpenSec.'],
  'song:case ria': ['Lay case Ria'],
  'song:shape of you': ['Place shape of you'],
  'unknown': [
    'I will play cricket tomorrow with my friends.',
    'The next meeting is on Monday morning',
    'Please pause for a moment and think',
    'Can you pass me the sword?',
    'We should go back home before it rains',
    'turn left at the next signal',
    'Stop worrying about the exam',
    'Open the window it is very hot.',
    'the volume of the tank is two hundred liters',
    'Hey repeated the same story again',
    'She is a very good singer',
    'Let us order some food tonight',
    'I need to charge my phone',
    'The children are playing outside',
    'Send me the photos from the wedding',
  ],
};

void main() {
  for (final entry in _recognized.entries) {
    test('recognizer: "${entry.key}"', () {
      final wrong = {
        for (final phrase in entry.value)
          if ('${parseIntent(phrase)}' != entry.key)
            phrase: '${parseIntent(phrase)}',
      };
      expect(wrong, isEmpty);
    });
  }

  for (final entry in _table.entries) {
    test('"${entry.key}"', () {
      final wrong = {
        for (final phrase in entry.value)
          if ('${parseIntent(phrase)}' != entry.key)
            phrase: '${parseIntent(phrase)}',
      };
      expect(wrong, isEmpty);
    });
  }

  test('the table is large enough', () {
    expect(_table.values.expand((v) => v).length, greaterThanOrEqualTo(250));
  });

  test('never answers with a delete, clear or reset intent', () {
    for (final verb in ['delete', 'clear', 'reset', 'erase', 'mitao']) {
      for (final thing in ['queue', 'library', 'playlist', 'liked songs', '']) {
        expect(parseIntent('$verb $thing'), isA<UnknownIntent>());
      }
    }
  });
}
