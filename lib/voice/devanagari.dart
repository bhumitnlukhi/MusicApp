/// Latin spelling of Devanagari words, for recognizers that return Hindi script.
library;

final devanagari = RegExp(r'[\u0900-\u097F]');

/// Command words, spelled the way the parser knows them.
const _words = {
  'गाना': 'gaana',
  'गाने': 'gaane',
  'चलाओ': 'chalao',
  'बजाओ': 'bajao',
  'सुनाओ': 'sunao',
  'लगाओ': 'lagao',
  'बंद': 'band',
  'करो': 'karo',
  'रोको': 'roko',
  'रुको': 'ruko',
  'अगला': 'agla',
  'पिछला': 'pichla',
  'आवाज': 'awaaz',
  'बढाओ': 'badhao',
  'कम': 'kam',
  'मत': 'mat',
  'नहीं': 'nahi',
  'बदलो': 'badlo',
};

const _consonants = {
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', //
  'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'n', //
  'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n', //
  'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n', //
  'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm', //
  'य': 'y', 'र': 'r', 'ल': 'l', 'व': 'v', 'ळ': 'l', //
  'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
};

const _vowels = {
  'अ': 'a', 'आ': 'aa', 'इ': 'i', 'ई': 'ee', 'उ': 'u', 'ऊ': 'oo', //
  'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऋ': 'ri', 'ऑ': 'o', //
};

const _signs = {
  'ा': 'aa', 'ि': 'i', 'ी': 'ee', 'ु': 'u', 'ू': 'oo', 'ृ': 'ri', //
  'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o', //
};

const _virama = '्';
const _nasals = {'ं': 'n', 'ँ': 'n', 'ः': 'h'};
const _nukta = '\u093C';

/// [word] in Latin letters. Text in other scripts is returned unchanged.
String latinWord(String word) {
  if (!devanagari.hasMatch(word)) return word;
  final plain = word.replaceAll(_nukta, '');
  final known = _words[plain];
  if (known != null) return known;

  final out = StringBuffer();
  final letters = plain.split('');
  for (var i = 0; i < letters.length; i++) {
    final letter = letters[i];
    final consonant = _consonants[letter];
    if (consonant == null) {
      out.write(
        _vowels[letter] ?? _signs[letter] ?? _nasals[letter] ??
            (letter == _virama ? '' : letter),
      );
      continue;
    }
    out.write(consonant);
    // A consonant carries an "a" unless a sign follows or the word ends.
    final next = i + 1 < letters.length ? letters[i + 1] : null;
    if (next != null && next != _virama && !_signs.containsKey(next)) {
      out.write('a');
    }
  }
  return out.toString();
}
