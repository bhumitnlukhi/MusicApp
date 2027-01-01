/// Turns what was heard into one typed request. Pure Dart: it never touches
/// the player and never stores or logs the words.
library;

import 'devanagari.dart';
import 'song_matcher.dart';

sealed class VoiceIntent {
  const VoiceIntent();
}

/// The words `toString` gives are only for tests and never hold more than the
/// request itself.
class ResumeIntent extends VoiceIntent {
  const ResumeIntent();
  @override
  String toString() => 'resume';
}

class PauseIntent extends VoiceIntent {
  const PauseIntent();
  @override
  String toString() => 'pause';
}

class StopIntent extends VoiceIntent {
  const StopIntent();
  @override
  String toString() => 'stop';
}

class NextIntent extends VoiceIntent {
  const NextIntent();
  @override
  String toString() => 'next';
}

class PreviousIntent extends VoiceIntent {
  const PreviousIntent();
  @override
  String toString() => 'previous';
}

class VolumeStepIntent extends VoiceIntent {
  const VolumeStepIntent({required this.up});
  final bool up;
  @override
  String toString() => up ? 'volume up' : 'volume down';
}

class SetVolumeIntent extends VoiceIntent {
  const SetVolumeIntent(this.percent);
  final int percent;
  @override
  String toString() => 'volume $percent';
}

class SeekIntent extends VoiceIntent {
  const SeekIntent(this.offset);

  /// Negative goes back.
  final Duration offset;
  @override
  String toString() =>
      'seek ${offset.isNegative ? '' : '+'}${offset.inSeconds}';
}

class RestartIntent extends VoiceIntent {
  const RestartIntent();
  @override
  String toString() => 'restart';
}

class ShuffleIntent extends VoiceIntent {
  const ShuffleIntent({required this.on});
  final bool on;
  @override
  String toString() => on ? 'shuffle on' : 'shuffle off';
}

enum RepeatSetting { off, one, all }

class RepeatIntent extends VoiceIntent {
  const RepeatIntent(this.setting);
  final RepeatSetting setting;
  @override
  String toString() => 'repeat ${setting.name}';
}

class LikeIntent extends VoiceIntent {
  const LikeIntent({required this.like});
  final bool like;
  @override
  String toString() => like ? 'like' : 'unlike';
}

class WhatSongIntent extends VoiceIntent {
  const WhatSongIntent();
  @override
  String toString() => 'what song';
}

/// A name that may be a song, and may also turn out to be a playlist or artist.
class PlaySongIntent extends VoiceIntent {
  const PlaySongIntent(this.name, {this.sure = true});
  final String name;

  /// False when "play" itself was only guessed, so the name has to be a
  /// close match before anything is done with it.
  final bool sure;
  @override
  String toString() => 'song:$name';
}

class PlayArtistIntent extends VoiceIntent {
  const PlayArtistIntent(this.name);
  final String name;
  @override
  String toString() => 'artist:$name';
}

class PlayAlbumIntent extends VoiceIntent {
  const PlayAlbumIntent(this.name);
  final String name;
  @override
  String toString() => 'album:$name';
}

class PlayPlaylistIntent extends VoiceIntent {
  const PlayPlaylistIntent(this.name);
  final String name;
  @override
  String toString() => 'playlist:$name';
}

class PlayLikedIntent extends VoiceIntent {
  const PlayLikedIntent({this.shuffle = false});
  final bool shuffle;
  @override
  String toString() => shuffle ? 'liked shuffle' : 'liked';
}

class PlayMoodIntent extends VoiceIntent {
  const PlayMoodIntent(this.mood);

  /// A mood the catalog knows: sad, romantic, party and so on.
  final String mood;
  @override
  String toString() => 'mood:$mood';
}

enum VoicePage { home, search, library, liked, player, lyrics, queue, settings }

class OpenPageIntent extends VoiceIntent {
  const OpenPageIntent(this.page);
  final VoicePage page;
  @override
  String toString() => 'open ${page.name}';
}

class SearchIntent extends VoiceIntent {
  const SearchIntent(this.query);
  final String query;
  @override
  String toString() => 'search:$query';
}

class CancelIntent extends VoiceIntent {
  const CancelIntent();
  @override
  String toString() => 'cancel';
}

/// "The first one". [index] starts at 0.
class ChooseIntent extends VoiceIntent {
  const ChooseIntent(this.index);
  final int index;
  @override
  String toString() => 'choose ${index + 1}';
}

/// "Don't skip": nothing must happen.
class NegatedIntent extends VoiceIntent {
  const NegatedIntent();
  @override
  String toString() => 'negated';
}

class UnknownIntent extends VoiceIntent {
  const UnknownIntent();
  @override
  String toString() => 'unknown';
}

// ---- words -----------------------------------------------------------------

/// One heard word: as said, and as the command patterns know it.
typedef _Word = ({String raw, String canon});

/// Spellings that mean the same, by the one the patterns use.
const _spellings = {
  'song': 'gana gaana gaane gane gaan song songs track tracks geet ghana psalm',
  'karo': 'karo kar kardo karde kijiye karein karen karna caro coro koro karu kuru',
  'play':
      'play played plays playing bajao baja chalao chala lagao laga sunao '
      'suna sunado bajado chalado lagado bajana chalana sunana bojao bajau '
      'bajal bajaw lay flay pleigh place',
  'next': 'next nex nxt neext agla agala agle gagla',
  'previous':
      'previous prev previus privious pichla pichhla pichle pichli peechla '
      'peechhla picchula picchla picular',
  'pause': 'pause paws pauz pose',
  'stop': 'stop roko rok ruko ruk ruka bandkoro bandkaru',
  'volume': 'volume volum awaaz awaz aawaz aavaj aavaz sound',
  'up': 'up badhao badha badhado tez zyada jyada',
  'down': 'down kam dheere dheemi dheema dhire',
  'band': 'band bandh',
  'start': 'start chalu shuru',
  'shuffle': 'shuffle shuffel shufle',
  'repeat': 'repeat repeet repet loop',
  'liked': 'liked favourite favorite favourites favorites pasandida',
  'back': 'back peeche piche pichhe',
  'second': 'second seconds sec secs',
  'minute': 'minute minutes min mins',
  'open': 'open kholo khol dikhao dikha dikhado show',
  'search': 'search find dhundo dhoondo dhundho khojo',
  'lyrics': 'lyrics lyric',
  'wala': 'wala wale wali',
  'my': 'my meri mera mere',
};

final Map<String, String> _canon = {
  for (final entry in _spellings.entries)
    for (final spelling in entry.value.split(' ')) spelling: entry.key,
};

const _leading = {
  'hey', 'hi', 'ok', 'okay', 'melofy', 'melody', 'please', 'plz', 'pls', //
  'zara', 'jara', 'acha', 'achha', 'arre', 'bhai',
};
const _trailing = {'please', 'plz', 'pls', 'yaar', 'ji', 'bhai'};

/// Words that change nothing in a command. Names keep them.
const _fillers = {
  'the', 'a', 'an', 'this', 'that', 'ye', 'yeh', 'isko', 'ise', 'ko', //
  'current', 'abhi', 'thoda', 'thodi', 'please', 'plz', 'some', 'kuch', //
  'my', 'zara', 'jara', 'yaar',
};

final _notText = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);
final _apostrophes = RegExp("['\u2019`]");

List<_Word> _words(String text) {
  final raw = [
    for (final w in text
        .toLowerCase()
        .replaceAll(_apostrophes, '')
        .replaceAll('%', ' percent ')
        .split(_notText))
      if (w.isNotEmpty) latinWord(w),
  ];
  final words = <_Word>[];
  for (var i = 0; i < raw.length; i++) {
    final w = raw[i];
    final after = i + 1 < raw.length ? raw[i + 1] : '';
    // "kar do" is one word, and its "do" is not the number two.
    if (const {'kar', 'rok', 'badha', 'laga', 'chala', 'baja', 'suna'}
            .contains(w) &&
        const {'do', 'de', 'dena', 'dijiye'}.contains(after)) {
      words.add((raw: '$w $after', canon: w == 'kar' ? 'karo' : _canon[w]!));
      i++;
    } else if (w == 'kaun' && after == 'sa') {
      words.add((raw: 'kaun sa', canon: 'kaunsa'));
      i++;
    } else if (w == 'never' && after == 'mind') {
      words.add((raw: 'never mind', canon: 'nevermind'));
      i++;
    } else {
      words.add((raw: w, canon: _canon[w] ?? w));
    }
  }
  return _trim(words);
}

/// Drops greetings and politeness from both ends.
List<_Word> _trim(List<_Word> words) {
  var start = 0;
  var end = words.length;
  while (start < end) {
    if (_leading.contains(words[start].raw)) {
      start++;
    } else if (start + 1 < end &&
        const {'can', 'could'}.contains(words[start].raw) &&
        words[start + 1].raw == 'you') {
      start += 2;
    } else {
      break;
    }
  }
  while (end - start > 1) {
    final last = words[end - 1].raw;
    // "bajao na" is politeness, "jaane na" is part of a name.
    final soft =
        (last == 'na' || last == 'naa') &&
        const {'play', 'karo', 'stop', 'pause', 'next', 'up', 'down', 'open'}
            .contains(words[end - 2].canon);
    if (!soft && !_trailing.contains(last)) break;
    end--;
  }
  return words.sublist(start, end);
}

// ---- numbers ---------------------------------------------------------------

const _units = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, //
  'seven': 7, 'eight': 8, 'nine': 9,
};

const _tens = {
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, //
  'seventy': 70, 'eighty': 80, 'ninety': 90,
};

const _numbers = {
  ..._units,
  ..._tens,
  'ten': 10, 'eleven': 11, 'twelve': 12, 'fifteen': 15, 'hundred': 100, //
  'ek': 1, 'do': 2, 'teen': 3, 'char': 4, 'chaar': 4, 'paanch': 5, //
  'panch': 5, 'chhe': 6, 'saat': 7, 'aath': 8, 'nau': 9, 'das': 10, //
  'gyarah': 11, 'barah': 12, 'pandrah': 15, 'bees': 20, 'pachees': 25, //
  'pachis': 25, 'tees': 30, 'paintees': 35, 'chalees': 40, 'chalis': 40, //
  'paintalis': 45, 'pachaas': 50, 'pachas': 50, 'saath': 60, 'sattar': 70, //
  'assi': 80, 'nabbe': 90, 'sau': 100,
};

/// [words] with number words written as digits where a number is meant: before
/// a unit, or after "volume". Elsewhere "one" stays a word.
List<String> _digits(List<String> words) {
  final joined = <String>[];
  for (var i = 0; i < words.length; i++) {
    final tens = _tens[words[i]];
    final unit = i + 1 < words.length ? _units[words[i + 1]] : null;
    if (tens != null && unit != null) {
      joined.add('${tens + unit}');
      i++;
    } else {
      joined.add(words[i]);
    }
  }
  return [
    for (var i = 0; i < joined.length; i++)
      if (_numbers[joined[i]] case final int value
          when (i + 1 < joined.length &&
                  const {'second', 'minute', 'percent'}
                      .contains(joined[i + 1])) ||
              (i > 0 && const {'volume', 'to', 'at'}.contains(joined[i - 1])))
        '$value'
      else
        joined[i],
  ];
}

// ---- commands --------------------------------------------------------------

typedef _Rule = (RegExp, VoiceIntent Function(RegExpMatch));

_Rule _rule(String pattern, VoiceIntent Function(RegExpMatch) build) =>
    (RegExp('^(?:$pattern)\$'), build);

_Rule _fixed(String pattern, VoiceIntent intent) =>
    _rule(pattern, (_) => intent);

/// The groups that matched. Each alternative of a pattern has its own.
List<String> _found(RegExpMatch m) => [
  for (var i = 1; i <= m.groupCount; i++)
    if (m[i] != null) m[i]!,
];

Duration _amount(RegExpMatch m) {
  final [number, unit] = _found(m);
  final n = int.parse(number);
  return Duration(seconds: unit == 'minute' ? n * 60 : n);
}

const _pages = {
  'home(?: screen| page)?': VoicePage.home,
  'search(?: screen| page)?': VoicePage.search,
  'library': VoicePage.library,
  'liked(?: song)?': VoicePage.liked,
  'player|now play(?: screen)?': VoicePage.player,
  'lyrics': VoicePage.lyrics,
  'queue|up next': VoicePage.queue,
  'settings?': VoicePage.settings,
};

const _moods = {
  'sad|dard': 'sad',
  'romantic|love|pyar|pyaar': 'romantic',
  'party': 'party',
  'workout|gym': 'workout',
  'chill|lofi|relaxing': 'chill',
  'focus|study': 'focus',
  'sleep': 'sleep',
  'happy': 'happy',
  'devotional|bhakti|bhajan': 'devotional',
};

const _amountPattern = r'(\d+) (second|minute)';

/// Each pattern must match the whole request, so a title that only contains a
/// command word is never taken for the command.
final List<_Rule> _rules = [
  // Transport.
  _fixed(
    r'play(?: song| music| karo)*|(?:resume|continue)(?: song| music| play| karo)*'
    r'|(?:song|music) (?:play|resume|start)(?: karo)?'
    r'|start (?:song|music|play)(?: karo)?|wapas play',
    const ResumeIntent(),
  ),
  _fixed(
    r'(?:restart|replay)(?: song)?|play(?: song| it)? again|start over'
    r'|(?:song )?(?:play )?from (?:beginning|start)'
    r'|(?:song )?start se(?: play)?(?: karo)?'
    r'|(?:song )?(?:dobara|phir se|fir se|firse)(?: song)? play(?: karo)?',
    const RestartIntent(),
  ),
  _fixed(
    r'(?:song |music )?pause(?: song| music| karo)*|mute',
    const PauseIntent(),
  ),
  _fixed(
    r'(?:song |music )?(?:stop|band)(?: song| music| play| karo)*',
    const StopIntent(),
  ),
  _fixed(
    r'(?:play )?next(?: song| one| wala| music)*(?: play| karo)*'
    r'|skip(?: it| song| karo)*|song skip(?: karo)?'
    r'|(?:play )?(?:doosra|dusra) song(?: play| karo)*'
    r'|(?:song )?badlo|song change(?: karo)?|change(?: song)?',
    const NextIntent(),
  ),
  // Seek comes before "previous", which also uses "back".
  _rule(
    '(?:(?:fast|go|skip|jump) )?(?:forward|ahead)(?: by)? $_amountPattern'
    '|skip(?: by)? $_amountPattern'
    '|$_amountPattern (?:aage|forward|ahead)(?: karo| jao)?',
    (m) => SeekIntent(_amount(m)),
  ),
  _rule(
    '(?:(?:go|skip|jump) )?(?:back|rewind)(?: by)? $_amountPattern'
    '|$_amountPattern (?:back|backward)(?: karo| jao)?',
    (m) => SeekIntent(-_amount(m)),
  ),
  _fixed(
    r'fast forward|forward|aage(?: karo| up| jao)',
    const SeekIntent(Duration(seconds: 10)),
  ),
  _fixed(r'rewind|back karo', const SeekIntent(Duration(seconds: -10))),
  _fixed(
    r'(?:play )?(?:previous|last)(?: song| one| wala| music)*(?: play| karo)*'
    r'|(?:go )?back',
    const PreviousIntent(),
  ),
  // Volume.
  _fixed(
    r'(?:turn )?volume up(?: karo)?|up volume|turn up volume|turn (?:it )?up'
    r'|louder|(?:increase|raise) volume|volume increase(?: karo)?',
    const VolumeStepIntent(up: true),
  ),
  _fixed(
    r'(?:turn )?volume down(?: karo)?|down volume|turn down volume'
    r'|turn (?:it )?down|quieter|softer|(?:decrease|lower|reduce) volume'
    r'|volume decrease(?: karo)?',
    const VolumeStepIntent(up: false),
  ),
  _rule(
    r'(?:set )?volume(?: to| at)? (\d+)(?: percent)?(?: karo)?'
    r'|(\d+) percent volume',
    (m) => SetVolumeIntent(int.parse(_found(m).first).clamp(0, 100)),
  ),
  _fixed(
    r'(?:volume (?:half|aadha|aadhi)|half volume)(?: karo)?',
    const SetVolumeIntent(50),
  ),
  _fixed(
    r'(?:(?:full|max|maximum) volume|volume (?:full|max|maximum))(?: karo)?',
    const SetVolumeIntent(100),
  ),
  // Liked songs, shuffle and repeat.
  _fixed(
    r'shuffle(?: play)? liked(?: song)?|liked(?: song)? shuffle(?: karo| play)*',
    const PlayLikedIntent(shuffle: true),
  ),
  _fixed(
    r'(?:play )?liked(?: song| music)?(?: play)?(?: karo)?|play like song',
    const PlayLikedIntent(),
  ),
  _fixed(
    r'shuffle (?:off|of|band|stop|hatao)(?: karo)?|(?:turn off|stop|band) shuffle',
    const ShuffleIntent(on: false),
  ),
  _fixed(
    r'(?:play )?shuffle(?: on| karo| start| play| song)*'
    r'|(?:turn on|start) shuffle',
    const ShuffleIntent(on: true),
  ),
  _fixed(
    r'repeat (?:off|band|stop|hatao)(?: karo)?|(?:turn off|stop|band) repeat',
    const RepeatIntent(RepeatSetting.off),
  ),
  _fixed(
    r'(?:repeat (?:all|queue|playlist|list)|sab repeat)(?: song| karo)*',
    const RepeatIntent(RepeatSetting.all),
  ),
  _fixed(
    r'(?:song )?repeat(?: on| one| song| it| karo)*',
    const RepeatIntent(RepeatSetting.one),
  ),
  // The song that is playing.
  _fixed(
    r'(?:i )?(?:like|love)(?: it| song)?(?: karo)?|song like(?: karo)?'
    r'|add(?: it| song)? to liked(?: song)?',
    const LikeIntent(like: true),
  ),
  _fixed(
    r'(?:unlike|dislike)(?: it| song)?|remove like'
    r'|remove(?: it| song)? from (?:liked|like|light)(?: song)?'
    r'|like (?:hatao|remove)(?: karo)?',
    const LikeIntent(like: false),
  ),
  _fixed(
    r'(?:what|which) song is(?: play)?|whats song|whats play|what is play'
    r'|name of song|who is singing|who sang(?: it| song)?'
    r'|(?:kaunsa|konsa) song(?: hai)?'
    r'|song ka naam(?: kya hai| batao| hai)?|kiska song(?: hai)?',
    const WhatSongIntent(),
  ),
  // Pages.
  for (final page in _pages.entries) ...[
    _fixed(
      '(?:open|go to|take me to|go)(?: me)? (?:${page.key})'
      '|(?:${page.key}) (?:open|par jao|pe jao)(?: karo)?',
      OpenPageIntent(page.value),
    ),
  ],
  _fixed(r'lyrics', const OpenPageIntent(VoicePage.lyrics)),
  _fixed(r'queue', const OpenPageIntent(VoicePage.queue)),
  _fixed(r'settings', const OpenPageIntent(VoicePage.settings)),
  _fixed(
    r'search(?: karo)?|opensearch|opensec',
    const OpenPageIntent(VoicePage.search),
  ),
  // Moods.
  for (final mood in _moods.entries)
    _fixed(
      '(?:play )?(?:${mood.key})(?: bhare| wala)? (?:song|music)'
      '(?: play)?(?: karo)?'
      '|(?:${mood.key}) play(?: karo)?',
      PlayMoodIntent(mood.value),
    ),
];

const _cancel = {
  'cancel', 'never mind', 'nevermind', 'rehne do', 'rehne dijiye', 'chhodo', 'chodo', //
  'chhod do', 'close', 'nothing', 'kuch nahi', 'kuch nahin', 'no thanks',
};

final _choice = RegExp(
  r'^(?:(first|pehla|pahla|number (?:one|1|ek))'
  r'|(second|doosra|dusra|number (?:two|2|do))'
  r'|(third|teesra|tisra|number (?:three|3|teen))'
  r')(?: one| wala)?$',
);

final _likedHeard = RegExp(
  r'^(?:play )?(?:light|lite|like)(?: song| music)?(?: play)?(?: karo)?$',
);

/// Verbs that "mat" or "nahi" can forbid.
const _forbidden = {
  'karo', 'badlo', 'badal', 'play', 'stop', 'next', 'change', 'skip', 'up', //
  'down', 'band', 'pause', 'hatao', 'do',
};

bool _negated(List<String> words) {
  if (words.isEmpty) return false;
  final startsWithPlay = words.first == 'play';
  // After "play", "don't" and "never" belong to a title.
  if (!startsWithPlay) {
    if (const {'dont', 'never', 'no', 'not'}.contains(words.first)) return true;
    for (var i = 0; i < words.length; i++) {
      if (words[i] == 'dont') return true;
      if (words[i] == 'do' && i + 1 < words.length && words[i + 1] == 'not') {
        return true;
      }
    }
  }
  for (var i = 0; i + 1 < words.length; i++) {
    if (!const {'mat', 'nahi', 'nahin'}.contains(words[i])) continue;
    if (!_forbidden.contains(words[i + 1])) continue;
    // "play mat karo" forbids; "play mat kar maya" is a title.
    if (!startsWithPlay || i + 2 == words.length) return true;
  }
  return false;
}

// ---- misheard commands -----------------------------------------------------

/// Commands as they are meant to sound. The recognizer knows only English, so
/// Hinglish comes out in many spellings ("Ganarako" for "gaana roko").
const _sounds = <VoiceIntent, List<String>>{
  ResumeIntent(): ['gaana bajao', 'chalu karo', 'gaana chalao'],
  PauseIntent(): ['pause the music', 'pause the song'],
  StopIntent(): ['gaana roko', 'gaana band karo'],
  NextIntent(): ['play the next one', 'agla gaana', 'agla wala bajao'],
  PreviousIntent(): ['go to the previous track', 'pichla gaana'],
  VolumeStepIntent(up: true): ['awaaz badhao', 'volume tez karo'],
  VolumeStepIntent(up: false): ['awaaz kam karo', 'volume kam karo'],
  ShuffleIntent(on: true): ['shuffle chalu karo'],
  ShuffleIntent(on: false): ['shuffle band karo'],
  RepeatIntent(RepeatSetting.one): ['repeat this song'],
  RestartIntent(): ['yeh gaana dobara bajao'],
  LikeIntent(like: true): ['yeh gaana like karo'],
  LikeIntent(like: false): ['remove from liked songs'],
  WhatSongIntent(): ['yeh kaunsa gaana hai', 'what song is this'],
};

/// Shorter than this, one wrong letter makes another word.
const _minSound = 7;

/// The command [words] sound like, or null. Only a close and clear match
/// counts, and never for "play ..." which names something.
VoiceIntent? _misheard(List<_Word> words) {
  if (words.first.canon == 'play') return null;
  if (words.any((w) => _destructive.contains(w.raw))) return null;
  final said = _say(words);
  if (said.replaceAll(' ', '').length < _minSound) return null;
  // "Kabira bajao" names a song, so a request ending so must be very close.
  var best = words.last.canon == 'play' ? 0.85 : 0.8;
  VoiceIntent? found;
  for (final entry in _sounds.entries) {
    for (final phrase in entry.value) {
      final score = soundSimilarity(said, phrase);
      if (score >= best) {
        best = score;
        found = entry.key;
      }
    }
  }
  return found;
}

const _destructive = {'delete', 'clear', 'reset', 'erase', 'mitao'};

// ---- names -----------------------------------------------------------------

String _say(List<_Word> words) => words.map((w) => w.raw).join(' ');

VoiceIntent? _search(List<_Word> words) {
  var body = words;
  if (body.first.canon == 'search') {
    body = body.sublist(1);
    while (body.isNotEmpty && const {'for', 'karo'}.contains(body.first.raw)) {
      body = body.sublist(1);
    }
  } else {
    if (body.last.canon == 'karo') body = body.sublist(0, body.length - 1);
    if (body.isEmpty || body.last.canon != 'search') return null;
    body = body.sublist(0, body.length - 1);
  }
  return body.isEmpty ? null : SearchIntent(_say(body));
}

/// What the recognizer makes of "play" at the start of a request.
const _garbledPlay = {
  'lay', 'flay', 'pleigh', 'place', 'le', 'lea', 'flea', 'fleo', 'pleo', //
  'plat', 'plea', 'plead', 'praise', 'pres', 'flake', 'clay', 'leigh',
};

/// A name after a word that may have been "play".
VoiceIntent? _guessedPlay(List<_Word> words) {
  final first = words.first.raw;
  final rest = _say(words.sublist(1));
  if (_garbledPlay.contains(first)) {
    return rest.isEmpty ? null : PlaySongIntent(rest, sure: false);
  }
  // "Playteraban jonga": "play" run into the name.
  if (first.length >= 7 &&
      first.startsWith('play') &&
      !const {'playlist', 'playing', 'players'}.contains(first)) {
    return PlaySongIntent('${first.substring(4)} $rest'.trim(), sure: false);
  }
  return null;
}

/// "play X", "X chalao", "X play karo".
VoiceIntent? _play(List<_Word> words) {
  var body = words;
  if (body.first.canon == 'play') {
    body = body.sublist(1);
  } else {
    if (body.last.canon == 'karo') body = body.sublist(0, body.length - 1);
    if (body.isEmpty || body.last.canon != 'play') return null;
    body = body.sublist(0, body.length - 1);
  }
  if (body.isEmpty) return null;

  bool at(int i, String canon) =>
      i >= 0 && i < body.length && body[i].canon == canon;
  String from(int start, [int? end]) => _say(body.sublist(start, end));
  final n = body.length;

  // "the song X", "song X".
  if (n > 2 && body[0].raw == 'the' && at(1, 'song')) {
    body = body.sublist(2);
    return PlaySongIntent(_say(body));
  }
  if (n > 2 && at(0, 'song') && const {'by', 'of'}.contains(body[1].raw)) {
    return PlayArtistIntent(from(2));
  }
  if (n > 2 && body[0].raw == 'music' && body[1].raw == 'by') {
    return PlayArtistIntent(from(2));
  }
  if (n > 2 && at(0, 'song') && body[1].raw == 'from') {
    return PlayAlbumIntent(from(2));
  }
  if (n > 1 && body[0].raw == 'artist') return PlayArtistIntent(from(1));
  if (n > 2 && body[0].raw == 'the' && body[1].raw == 'album') {
    return PlayAlbumIntent(from(2));
  }
  if (n > 1 && body[0].raw == 'album') return PlayAlbumIntent(from(1));
  if (n > 1 && body[n - 1].raw == 'album') return PlayAlbumIntent(from(0, n - 1));

  final mine = at(0, 'my') ? 1 : 0;
  if (n > mine + 1 && body[mine].raw == 'playlist') {
    return PlayPlaylistIntent(from(mine + 1));
  }
  if (n > mine + 1 && body[n - 1].raw == 'playlist') {
    return PlayPlaylistIntent(from(mine, n - 1));
  }

  if (n > 2 && at(n - 1, 'song') &&
      const {'ke', 'ka', 'ki'}.contains(body[n - 2].raw)) {
    return PlayArtistIntent(from(0, n - 2));
  }
  if (n > 2 && at(n - 1, 'song') && at(n - 2, 'wala')) {
    return PlaySongIntent(from(0, n - 2));
  }
  if (n > 1 && const {'songs', 'gaane', 'gane'}.contains(body[n - 1].raw)) {
    return PlayArtistIntent(from(0, n - 1));
  }
  if (n > 1 && at(n - 1, 'song')) return PlaySongIntent(from(0, n - 1));
  if (n > 1 && at(0, 'song')) return PlaySongIntent(from(1));
  return PlaySongIntent(_say(body));
}

/// The one request in [text]. Anything unclear is [UnknownIntent]. There is no
/// request that deletes, clears or resets anything.
VoiceIntent parseIntent(String text) {
  final words = _words(text);
  if (words.isEmpty) return const UnknownIntent();

  if (_cancel.contains(_say(words))) return const CancelIntent();
  final canon = [for (final w in words) w.canon];
  if (_negated(canon)) return const NegatedIntent();

  final command = _digits([
    for (final w in words)
      if (!_fillers.contains(w.raw) && w.canon != 'my') w.canon,
  ]).join(' ');

  // The recognizer hears "liked" as "light" or "like". "My" tells it apart
  // from a name.
  if (words.any((w) => w.canon == 'my') && _likedHeard.hasMatch(command)) {
    return const PlayLikedIntent();
  }
  final choice = _choice.firstMatch(command);
  if (choice != null) {
    return ChooseIntent(choice[1] != null ? 0 : (choice[2] != null ? 1 : 2));
  }
  for (final (pattern, build) in _rules) {
    final match = pattern.firstMatch(command);
    if (match != null) return build(match);
  }
  return _misheard(words) ??
      _search(words) ??
      _guessedPlay(words) ??
      _play(words) ??
      const UnknownIntent();
}
