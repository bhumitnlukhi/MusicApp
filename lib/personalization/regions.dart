import 'dart:math' as math;

/// A place the listener is in and the music languages that go with it.
class Region {
  const Region({
    required this.name,
    required this.languages,
    this.country = 'IN',
  });

  final String name;
  final String country;

  /// Regional language first.
  final List<String> languages;

  Map<String, dynamic> toJson() => {
    'name': name,
    'country': country,
    'languages': languages,
  };

  factory Region.fromJson(Map<String, dynamic> json) => Region(
    name: json['name'] as String? ?? '',
    country: json['country'] as String? ?? 'IN',
    languages: [
      for (final l in (json['languages'] as List? ?? const [])) l as String,
    ],
  );
}

/// Turns a coarse position into a [Region] without any network call or
/// third-party service. Coordinates are only ever used for this lookup.
///
/// Each state has several anchor cities; the nearest anchor wins. That is
/// accurate enough to pick a regional language, and far away from any anchor
/// (outside India) it returns null instead of guessing.
class RegionResolver {
  const RegionResolver._();

  /// Beyond this distance from every anchor the position is not in India.
  static const maxDistanceKm = 450.0;

  static Region? resolve(double lat, double lng) {
    _Anchor? best;
    var bestKm = double.infinity;
    for (final anchor in _anchors) {
      final km = _haversineKm(lat, lng, anchor.lat, anchor.lng);
      if (km < bestKm) {
        bestKm = km;
        best = anchor;
      }
    }
    if (best == null || bestKm > maxDistanceKm) return null;
    return Region(
      name: best.state,
      languages: best.languages ?? _states[best.state] ?? const ['hindi'],
    );
  }

  static double _haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.min(1, math.sqrt(a)));
  }

  /// Regional language first. Hindi is added separately for anyone in India.
  static const _states = <String, List<String>>{
    'Gujarat': ['gujarati'],
    'Maharashtra': ['marathi'],
    'Goa': ['marathi'],
    'Punjab': ['punjabi'],
    'Chandigarh': ['punjabi'],
    'Haryana': ['haryanvi', 'hindi'],
    'Delhi': ['hindi'],
    'Rajasthan': ['rajasthani', 'hindi'],
    'Uttar Pradesh': ['hindi'],
    'Bihar': ['bhojpuri', 'hindi'],
    'Jharkhand': ['hindi'],
    'Madhya Pradesh': ['hindi'],
    'Chhattisgarh': ['hindi'],
    'Uttarakhand': ['hindi'],
    'Himachal Pradesh': ['hindi', 'punjabi'],
    'Jammu & Kashmir': ['hindi'],
    'West Bengal': ['bengali'],
    'Odisha': ['odia'],
    'Assam': ['assamese'],
    'North East': ['hindi'],
    'Karnataka': ['kannada'],
    'Tamil Nadu': ['tamil'],
    'Kerala': ['malayalam'],
    'Telangana': ['telugu'],
    'Andhra Pradesh': ['telugu'],
    'Puducherry': ['tamil'],
  };

  static const _anchors = <_Anchor>[
    // Gujarat
    _Anchor('Gujarat', 23.02, 72.57), // Ahmedabad
    _Anchor('Gujarat', 21.17, 72.83), // Surat
    _Anchor('Gujarat', 22.31, 73.18), // Vadodara
    _Anchor('Gujarat', 22.30, 70.80), // Rajkot
    _Anchor('Gujarat', 23.25, 69.67), // Bhuj
    _Anchor('Gujarat', 21.76, 72.15), // Bhavnagar
    _Anchor('Gujarat', 21.52, 70.46), // Junagadh
    _Anchor('Gujarat', 23.60, 72.37), // Mehsana
    _Anchor('Gujarat', 24.17, 72.43), // Palanpur
    _Anchor('Gujarat', 20.60, 72.93), // Valsad
    // Maharashtra
    _Anchor('Maharashtra', 19.08, 72.88), // Mumbai
    _Anchor('Maharashtra', 18.52, 73.86), // Pune
    _Anchor('Maharashtra', 21.15, 79.09), // Nagpur
    _Anchor('Maharashtra', 19.99, 73.79), // Nashik
    _Anchor('Maharashtra', 19.88, 75.34), // Aurangabad
    _Anchor('Maharashtra', 16.70, 74.24), // Kolhapur
    _Anchor('Maharashtra', 20.93, 77.75), // Amravati
    _Anchor('Maharashtra', 17.66, 75.91), // Solapur
    _Anchor('Goa', 15.50, 73.83), // Panaji
    // Punjab & neighbours
    _Anchor('Punjab', 30.90, 75.86), // Ludhiana
    _Anchor('Punjab', 31.63, 74.87), // Amritsar
    _Anchor('Punjab', 31.33, 75.58), // Jalandhar
    _Anchor('Punjab', 30.34, 76.39), // Patiala
    _Anchor('Punjab', 30.21, 74.95), // Bathinda
    _Anchor('Chandigarh', 30.73, 76.78),
    _Anchor('Haryana', 28.46, 77.03), // Gurugram
    _Anchor('Haryana', 28.41, 77.31), // Faridabad
    _Anchor('Haryana', 28.89, 76.61), // Rohtak
    _Anchor('Haryana', 29.15, 75.72), // Hisar
    _Anchor('Haryana', 30.38, 76.78), // Ambala
    _Anchor('Haryana', 29.69, 76.99), // Karnal
    _Anchor('Delhi', 28.61, 77.21),
    _Anchor('Himachal Pradesh', 31.10, 77.17), // Shimla
    _Anchor('Himachal Pradesh', 32.22, 76.32), // Dharamshala
    _Anchor('Jammu & Kashmir', 32.73, 74.87), // Jammu
    _Anchor('Jammu & Kashmir', 34.08, 74.80), // Srinagar
    // Rajasthan
    _Anchor('Rajasthan', 26.91, 75.79), // Jaipur
    _Anchor('Rajasthan', 26.24, 73.02), // Jodhpur
    _Anchor('Rajasthan', 24.59, 73.71), // Udaipur
    _Anchor('Rajasthan', 25.21, 75.86), // Kota
    _Anchor('Rajasthan', 28.02, 73.31), // Bikaner
    _Anchor('Rajasthan', 26.45, 74.64), // Ajmer
    _Anchor('Rajasthan', 26.92, 70.90), // Jaisalmer
    // Hindi belt
    _Anchor('Uttar Pradesh', 26.85, 80.95), // Lucknow
    _Anchor('Uttar Pradesh', 26.45, 80.35), // Kanpur
    _Anchor('Uttar Pradesh', 27.18, 78.01), // Agra
    _Anchor('Uttar Pradesh', 28.54, 77.39), // Noida
    _Anchor('Uttar Pradesh', 28.98, 77.71), // Meerut
    _Anchor('Uttar Pradesh', 28.84, 78.77), // Moradabad
    _Anchor('Uttar Pradesh', 25.32, 82.97, ['bhojpuri', 'hindi']), // Varanasi
    _Anchor('Uttar Pradesh', 26.76, 83.37, ['bhojpuri', 'hindi']), // Gorakhpur
    _Anchor('Uttar Pradesh', 25.44, 81.85), // Prayagraj
    _Anchor('Bihar', 25.59, 85.14), // Patna
    _Anchor('Bihar', 24.80, 85.00), // Gaya
    _Anchor('Bihar', 26.12, 85.39), // Muzaffarpur
    _Anchor('Bihar', 25.24, 86.97), // Bhagalpur
    _Anchor('Bihar', 25.56, 84.67), // Arrah
    _Anchor('Jharkhand', 23.34, 85.31), // Ranchi
    _Anchor('Jharkhand', 22.80, 86.20), // Jamshedpur
    _Anchor('Jharkhand', 23.80, 86.43), // Dhanbad
    _Anchor('Madhya Pradesh', 23.26, 77.41), // Bhopal
    _Anchor('Madhya Pradesh', 22.72, 75.86), // Indore
    _Anchor('Madhya Pradesh', 23.18, 79.94), // Jabalpur
    _Anchor('Madhya Pradesh', 26.22, 78.18), // Gwalior
    _Anchor('Madhya Pradesh', 23.18, 75.78), // Ujjain
    _Anchor('Chhattisgarh', 21.25, 81.63), // Raipur
    _Anchor('Chhattisgarh', 22.08, 82.14), // Bilaspur
    _Anchor('Uttarakhand', 30.32, 78.03), // Dehradun
    _Anchor('Uttarakhand', 29.95, 78.16), // Haridwar
    // East
    _Anchor('West Bengal', 22.57, 88.36), // Kolkata
    _Anchor('West Bengal', 26.72, 88.43), // Siliguri
    _Anchor('West Bengal', 23.55, 87.32), // Durgapur
    _Anchor('West Bengal', 23.68, 86.98), // Asansol
    _Anchor('Odisha', 20.30, 85.82), // Bhubaneswar
    _Anchor('Odisha', 20.46, 85.88), // Cuttack
    _Anchor('Odisha', 22.26, 84.85), // Rourkela
    _Anchor('Odisha', 19.31, 84.79), // Berhampur
    _Anchor('Assam', 26.14, 91.74), // Guwahati
    _Anchor('Assam', 27.47, 94.91), // Dibrugarh
    _Anchor('Assam', 26.76, 94.20), // Jorhat
    _Anchor('Assam', 24.83, 92.78, ['bengali', 'hindi']), // Silchar
    _Anchor('North East', 24.82, 93.94), // Imphal
    _Anchor('North East', 25.58, 91.89), // Shillong
    _Anchor('North East', 23.73, 92.72), // Aizawl
    _Anchor('North East', 23.83, 91.28, ['bengali', 'hindi']), // Agartala
    _Anchor('North East', 25.67, 94.11), // Kohima
    _Anchor('North East', 27.08, 93.61), // Itanagar
    _Anchor('North East', 27.33, 88.61), // Gangtok
    // South
    _Anchor('Karnataka', 12.97, 77.59), // Bengaluru
    _Anchor('Karnataka', 12.30, 76.64), // Mysuru
    _Anchor('Karnataka', 15.36, 75.12), // Hubballi
    _Anchor('Karnataka', 12.91, 74.86), // Mangaluru
    _Anchor('Karnataka', 15.85, 74.50), // Belagavi
    _Anchor('Karnataka', 17.33, 76.83), // Kalaburagi
    _Anchor('Tamil Nadu', 13.08, 80.27), // Chennai
    _Anchor('Tamil Nadu', 11.02, 76.96), // Coimbatore
    _Anchor('Tamil Nadu', 9.93, 78.12), // Madurai
    _Anchor('Tamil Nadu', 10.79, 78.70), // Tiruchirappalli
    _Anchor('Tamil Nadu', 11.66, 78.15), // Salem
    _Anchor('Tamil Nadu', 8.71, 77.76), // Tirunelveli
    _Anchor('Puducherry', 11.93, 79.83),
    _Anchor('Kerala', 8.52, 76.94), // Thiruvananthapuram
    _Anchor('Kerala', 9.93, 76.27), // Kochi
    _Anchor('Kerala', 11.26, 75.78), // Kozhikode
    _Anchor('Kerala', 10.53, 76.21), // Thrissur
    _Anchor('Kerala', 11.87, 75.37), // Kannur
    _Anchor('Telangana', 17.39, 78.49), // Hyderabad
    _Anchor('Telangana', 17.97, 79.60), // Warangal
    _Anchor('Telangana', 18.67, 78.09), // Nizamabad
    _Anchor('Telangana', 18.44, 79.13), // Karimnagar
    _Anchor('Andhra Pradesh', 17.69, 83.22), // Visakhapatnam
    _Anchor('Andhra Pradesh', 16.51, 80.65), // Vijayawada
    _Anchor('Andhra Pradesh', 16.31, 80.44), // Guntur
    _Anchor('Andhra Pradesh', 13.63, 79.42), // Tirupati
    _Anchor('Andhra Pradesh', 15.83, 78.04), // Kurnool
    _Anchor('Andhra Pradesh', 14.44, 79.99), // Nellore
  ];
}

class _Anchor {
  const _Anchor(this.state, this.lat, this.lng, [this.languages]);

  final String state;
  final double lat;
  final double lng;

  /// Overrides the state's languages for border cities.
  final List<String>? languages;
}
