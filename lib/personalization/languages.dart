/// Languages the catalog can localize for. Names match the catalog's own
/// tags (`Track.language`) and its `L` cookie, always lowercase.
class MusicLanguages {
  MusicLanguages._();

  static const supported = <String>[
    'hindi',
    'english',
    'punjabi',
    'gujarati',
    'marathi',
    'bengali',
    'tamil',
    'telugu',
    'kannada',
    'malayalam',
    'bhojpuri',
    'haryanvi',
    'rajasthani',
    'odia',
    'assamese',
    'urdu',
  ];

  /// ISO 639 code from the device locale → catalog language.
  static const _byCode = <String, String>{
    'hi': 'hindi',
    'en': 'english',
    'pa': 'punjabi',
    'gu': 'gujarati',
    'mr': 'marathi',
    'bn': 'bengali',
    'ta': 'tamil',
    'te': 'telugu',
    'kn': 'kannada',
    'ml': 'malayalam',
    'bho': 'bhojpuri',
    'bh': 'bhojpuri',
    'hne': 'haryanvi',
    'raj': 'rajasthani',
    'or': 'odia',
    'od': 'odia',
    'as': 'assamese',
    'ur': 'urdu',
  };

  static String? fromCode(String? code) =>
      code == null ? null : _byCode[code.toLowerCase()];

  static bool isSupported(String language) =>
      supported.contains(language.toLowerCase());

  static String label(String language) => language.isEmpty
      ? language
      : language[0].toUpperCase() + language.substring(1);
}
