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

  /// Curated top/iconic artists for each supported language, listed strictly by popularity.
  static const topArtistsByLanguage = <String, List<String>>{
    'english': [
      'Taylor Swift',
      'The Weeknd',
      'Drake',
      'Billie Eilish',
      'Ed Sheeran',
      'Ariana Grande',
      'Justin Bieber',
      'Dua Lipa',
      'Bruno Mars',
      'Coldplay',
      'Post Malone',
      'Imagine Dragons',
      'Rihanna',
      'Beyoncé',
      'Eminem',
      'Travis Scott',
      'Harry Styles',
      'Maroon 5',
    ],
    'hindi': [
      'Arijit Singh',
      'Shreya Ghoshal',
      'Pritam',
      'Badshah',
      'Neha Kakkar',
      'Jubin Nautiyal',
      'Atif Aslam',
      'A.R. Rahman',
      'Diljit Dosanjh',
      'Anuv Jain',
      'Sachin-Jigar',
      'Vishal-Shekhar',
      'Mohit Chauhan',
      'Sonu Nigam',
      'Sunidhi Chauhan',
      'KK',
      'Amit Trivedi',
      'Darshan Raval',
    ],
    'punjabi': [
      'Diljit Dosanjh',
      'AP Dhillon',
      'Sidhu Moose Wala',
      'Karan Aujla',
      'Shubh',
      'Guru Randhawa',
      'Yo Yo Honey Singh',
      'B Praak',
      'Amrinder Gill',
      'Harrdy Sandhu',
      'Jasleen Royal',
      'Jassi Gill',
    ],
    'gujarati': [
      'Sachin-Jigar',
      'Aditya Gadhvi',
      'Jigar Saraiya',
      'Kinjal Dave',
      'Osman Mir',
      'Geeta Rabari',
      'Parthiv Gohil',
      'Aishwarya Majmudar',
    ],
    'marathi': [
      'Ajay-Atul',
      'Swapnil Bandodkar',
      'Avadhoot Gupte',
      'Shreya Ghoshal',
      'Bela Shende',
      'Adarsh Shinde',
      'Jasraj Joshi',
    ],
    'bengali': [
      'Anupam Roy',
      'Arijit Singh',
      'Shreya Ghoshal',
      'Jeet Gannguli',
      'Iman Chakraborty',
      'Rupam Islam',
      'Somlata Acharyya',
    ],
    'tamil': [
      'A.R. Rahman',
      'Anirudh Ravichander',
      'Yuvan Shankar Raja',
      'Harris Jayaraj',
      'Sid Sriram',
      'G.V. Prakash Kumar',
      'D. Imman',
      'Santhosh Narayanan',
    ],
    'telugu': [
      'Devi Sri Prasad',
      'S. Thaman',
      'M.M. Keeravaani',
      'Sid Sriram',
      'Ram Miriyala',
      'Anurag Kulkarni',
      'Armaan Malik',
      'Karthik',
    ],
    'kannada': [
      'Arjun Janya',
      'Charan Raj',
      'B. Ajaneesh Loknath',
      'Vijay Prakash',
      'V. Harikrishna',
      'Sanjith Hegde',
      'Raghu Dixit',
    ],
    'malayalam': [
      'Sushin Shyam',
      'Hesham Abdul Wahab',
      'Gopi Sundar',
      'Vidyasagar',
      'K.S. Harisankar',
      'Job Kurian',
      'Shaan Rahman',
    ],
    'bhojpuri': [
      'Pawan Singh',
      'Khesari Lal Yadav',
      'Shilpi Raj',
      'Manoj Tiwari',
      'Kalpana Patowary',
      'Akshara Singh',
    ],
    'haryanvi': [
      'MC Square',
      'Renuka Panwar',
      'Gulzaar Chhaniwala',
      'KD Desi Rock',
      'Khasa Aala Chahar',
      'Raju Punjabi',
    ],
    'rajasthani': [
      'Mame Khan',
      'Seema Mishra',
      'Swaroop Khan',
      'Ila Arun',
      'Rapperiya Baalam',
    ],
    'odia': [
      'Humane Sagar',
      'Kuldeep Pattanaik',
      'Asima Panda',
      'Tariq Aziz',
      'Ira Mohanty',
    ],
    'assamese': [
      'Zubeen Garg',
      'Papon',
      'Shankuraj Konwar',
      'Neel Akash',
      'Kuldeep',
    ],
    'urdu': [
      'Atif Aslam',
      'Rahat Fateh Ali Khan',
      'Nusrat Fateh Ali Khan',
      'Ali Zafar',
      'Asim Azhar',
      'Young Stunners',
      'Abida Parveen',
    ],
  };

  /// Returns top artists for selected languages, prioritized by user selection.
  static List<String> topArtistsFor(List<String> languages) {
    if (languages.isEmpty) {
      return topArtistsByLanguage['english'] ?? const [];
    }
    final result = <String>[];
    final seen = <String>{};
    for (final lang in languages) {
      final key = lang.trim().toLowerCase();
      final list = topArtistsByLanguage[key] ?? const [];
      for (final artist in list) {
        if (seen.add(artist.toLowerCase())) {
          result.add(artist);
        }
      }
    }
    return result;
  }
}

