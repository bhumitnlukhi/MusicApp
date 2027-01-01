import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/voice/song_matcher.dart';

Track _song(String title, String artist, {int? plays, String? id}) => Track(
  id: id ?? '$title|$artist',
  title: title,
  artist: artist,
  album: '',
  albumId: '',
  imageUrl: '',
  streamUrl: '',
  duration: const Duration(minutes: 3),
  playCount: plays,
);

final _library = [
  _song('Kesariya (From "Brahmastra")', 'Pritam, Arijit Singh'),
  _song('Tum Hi Ho', 'Arijit Singh'),
  _song('Channa Mereya', 'Arijit Singh'),
  _song('Chaleya', 'Arijit Singh, Shilpa Rao'),
  _song('Apna Bana Le', 'Arijit Singh, Sachin-Jigar'),
  _song('Raataan Lambiyan', 'Jubin Nautiyal, Asees Kaur'),
  _song('Shayad', 'Arijit Singh'),
  _song('Heeriye', 'Jasleen Royal, Arijit Singh'),
  _song('Phir Bhi Tumko Chaahunga', 'Arijit Singh'),
  _song('Agar Tum Saath Ho', 'Alka Yagnik, Arijit Singh'),
  _song('Ghungroo', 'Arijit Singh, Shilpa Rao'),
  _song('Zaalima', 'Arijit Singh, Harshdeep Kaur'),
  _song('Wakhra Swag', 'Navv Inder, Badshah'),
  _song('Lamberghini', 'The Doorbeen, Ragini'),
  _song('Brown Munde', 'AP Dhillon, Gurinder Gill'),
  _song('Excuses', 'AP Dhillon, Intense'),
  _song('Lover', 'Diljit Dosanjh'),
  _song('Softly', 'Karan Aujla'),
  _song('Tauba Tauba', 'Karan Aujla'),
  _song('Jatt Da Muqabala', 'Sidhu Moose Wala'),
  _song('Chogada', 'Darshan Raval, Asees Kaur'),
  _song('Kamariya', 'Darshan Raval'),
  _song('Vhalam Aavo Ne', 'Jigardan Gadhavi'),
  _song('Nagada Sang Dhol', 'Shreya Ghoshal, Osman Mir'),
  _song('Mor Bani Thanghat Kare', 'Aditi Barot, Osman Mir'),
  _song('Sanedo', 'Mitali Mahant'),
  _song('Shape of You', 'Ed Sheeran'),
  _song('Perfect', 'Ed Sheeran'),
  _song('Believer', 'Imagine Dragons'),
  _song('Blinding Lights', 'The Weeknd'),
  _song('Levitating', 'Dua Lipa'),
  _song('Despacito', 'Luis Fonsi'),
  _song('Kesari Ke Rang', 'B Praak'),
];

/// What was heard, and the title that must win at once.
const _heard = <String, String>{
  'kesariya': 'Kesariya (From "Brahmastra")',
  'kesaria': 'Kesariya (From "Brahmastra")',
  'kesariyaa': 'Kesariya (From "Brahmastra")',
  'kesariya by arijit singh': 'Kesariya (From "Brahmastra")',
  'tum hi ho': 'Tum Hi Ho',
  'tum he ho': 'Tum Hi Ho',
  'tumhiho': 'Tum Hi Ho',
  'tum hee ho': 'Tum Hi Ho',
  'channa mereya': 'Channa Mereya',
  'chana mereya': 'Channa Mereya',
  'channa meraya': 'Channa Mereya',
  'chaleya': 'Chaleya',
  'chaleyaa': 'Chaleya',
  'apna bana le': 'Apna Bana Le',
  'apana bana le': 'Apna Bana Le',
  'apnaa banaa le': 'Apna Bana Le',
  'raatan lambiya': 'Raataan Lambiyan',
  'ratan lambiyan': 'Raataan Lambiyan',
  'raataan lambiyaan': 'Raataan Lambiyan',
  'shayad': 'Shayad',
  'shaayad': 'Shayad',
  'sayad': 'Shayad',
  'heeriye': 'Heeriye',
  'hiriye': 'Heeriye',
  'heeriyay': 'Heeriye',
  'phir bhi tumko chahunga': 'Phir Bhi Tumko Chaahunga',
  'fir bhi tumko chaunga': 'Phir Bhi Tumko Chaahunga',
  'agar tum sath ho': 'Agar Tum Saath Ho',
  'agar tum saat ho': 'Agar Tum Saath Ho',
  'gungroo': 'Ghungroo',
  'ghungru': 'Ghungroo',
  'zalima': 'Zaalima',
  'jalima': 'Zaalima',
  'vakhra swag': 'Wakhra Swag',
  'wakra swag': 'Wakhra Swag',
  'lamborghini': 'Lamberghini',
  'brown munde': 'Brown Munde',
  'brown mundey': 'Brown Munde',
  'excuses': 'Excuses',
  'tauba tauba': 'Tauba Tauba',
  'toba toba': 'Tauba Tauba',
  'jat da mukabala': 'Jatt Da Muqabala',
  'chogada': 'Chogada',
  'chogara': 'Chogada',
  'chogaada': 'Chogada',
  'kamariya': 'Kamariya',
  'valam aavo ne': 'Vhalam Aavo Ne',
  'vhalam avo ne': 'Vhalam Aavo Ne',
  'nagada sang dhol': 'Nagada Sang Dhol',
  'nagara sang dhol': 'Nagada Sang Dhol',
  'mor bani thangat kare': 'Mor Bani Thanghat Kare',
  'sanedo': 'Sanedo',
  'shape of you': 'Shape of You',
  'shep of you': 'Shape of You',
  'perfect': 'Perfect',
  'beliver': 'Believer',
  'blinding light': 'Blinding Lights',
  'levitating': 'Levitating',
  'despasito': 'Despacito',
  'केसरिया': 'Kesariya (From "Brahmastra")',
  'तुम ही हो': 'Tum Hi Ho',
};

void main() {
  group('plays the right song at once', () {
    for (final entry in _heard.entries) {
      test('"${entry.key}"', () {
        final result = matchSongs(entry.key, _library);
        expect(result.best?.title, entry.value, reason: '$result');
      });
    }

    test('the list is large enough', () {
      expect(_heard.length, greaterThanOrEqualTo(60));
    });
  });

  group('does not confuse close names', () {
    test('Kesari and Kesariya are different songs', () {
      expect(
        matchSongs('kesari ke rang', _library).best?.title,
        'Kesari Ke Rang',
      );
      expect(
        matchSongs('kesariya', _library).best?.title,
        startsWith('Kesariya'),
      );
    });

    test('the same title by two singers is asked, not guessed', () {
      final songs = [
        _song('Sanam Re', 'Arijit Singh'),
        _song('Sanam Re', 'Mithoon'),
      ];
      final result = matchSongs('sanam re', songs);
      expect(result.best, isNull);
      expect(result.choices, hasLength(2));
    });

    test('naming the singer settles it', () {
      final songs = [
        _song('Hello', 'Adele'),
        _song('Hello', 'Lionel Richie'),
      ];
      expect(
        matchSongs('hello by lionel richie', songs).best?.artist,
        'Lionel Richie',
      );
    });

    test('one song far more played than its namesake wins', () {
      final songs = [
        _song('Hello', 'Adele', plays: 900000000),
        _song('Hello', 'Someone', plays: 1000),
      ];
      expect(matchSongs('hello', songs).best?.artist, 'Adele');
    });

    test('half a title with two candidates gives choices', () {
      final songs = [
        _song('Tum Se Hi', 'Mohit Chauhan'),
        _song('Tum Hi Aana', 'Jubin Nautiyal'),
        _song('Tum Hi Ho', 'Arijit Singh'),
      ];
      final result = matchSongs('tum hi', songs);
      expect(result.best, isNull);
      expect(result.choices.length, greaterThanOrEqualTo(2));
    });

    test('never more than three choices', () {
      final songs = [for (var i = 0; i < 6; i++) _song('Dil', 'Singer $i')];
      expect(matchSongs('dil', songs).choices, hasLength(3));
    });

    test('remixes of one song are one song', () {
      final songs = [
        _song('Kesariya (Lofi)', 'Arijit Singh'),
        _song('Kesariya', 'Arijit Singh'),
        _song('Kesariya', 'Arijit Singh', id: 'again'),
      ];
      expect(matchSongs('kesariya', songs).best?.title, 'Kesariya');
    });

    for (final nonsense in [
      'xyzzy',
      'the weather today',
      'quantum physics lecture',
      'a',
      '',
      'mummy ko phone lagao',
    ]) {
      test('"$nonsense" matches nothing', () {
        final result = matchSongs(nonsense, _library);
        expect(result.best, isNull, reason: '$result');
        expect(result.choices, isEmpty, reason: '$result');
      });
    }

    test('a short word is not another short word', () {
      final songs = [_song('Dil', 'A'), _song('Din', 'B')];
      expect(matchSongs('din', songs).best?.title, 'Din');
    });
  });

  group('sound key', () {
    for (final (a, b) in [
      ('raat', 'rat'),
      ('zindagee', 'jindagi'),
      ('phool', 'ful'),
      ('wafa', 'vafa'),
      ('shaam', 'sam'),
      ('dhadkan', 'dadkan'),
      ('pyaara', 'pyar'),
      ('mohabbat', 'mohabat'),
    ]) {
      test('$a sounds like $b', () => expect(soundKey(a), soundKey(b)));
    }

    test('different names keep different keys', () {
      expect(soundKey('kesariya'), isNot(soundKey('kesari')));
      expect(soundKey('chaleya'), isNot(soundKey('channa')));
    });
  });

  test('nameScore rates an artist name by sound', () {
    expect(nameScore('arjit sing', 'Arijit Singh'), greaterThan(0.85));
    expect(nameScore('shreya goshal', 'Shreya Ghoshal'), greaterThan(0.85));
    expect(nameScore('atif aslam', 'Arijit Singh'), lessThan(0.6));
  });
}
