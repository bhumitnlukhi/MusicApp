import 'languages.dart';

/// Everything known about which languages a listener wants. Each signal is
/// optional; a missing one simply contributes nothing.
class LanguageSignals {
  const LanguageSignals({
    this.manual = const [],
    this.history = const {},
    this.region = const [],
    this.deviceLanguages = const [],
    this.inIndia = false,
  });

  /// Languages the user picked themselves. These always win.
  final List<String> manual;

  /// Listening weight per language, from what was actually played and liked.
  final Map<String, double> history;

  /// Languages of the user's region, regional one first. Empty when the user
  /// has not shared a region.
  final List<String> region;

  /// Languages from the device's language list, most preferred first.
  final List<String> deviceLanguages;

  /// True when the device or region says the listener is in India.
  final bool inIndia;
}

/// Combines [LanguageSignals] into an ordered shortlist (at most [max]).
///
/// Weights, highest first: the user's own choice, what they listen to, their
/// region, then the device settings. Hindi is added for listeners in India
/// just under the regional language, so someone in Gujarat gets Gujarati and
/// Hindi, and someone in Delhi gets Hindi.
List<String> resolveLanguages(LanguageSignals signals, {int max = 3}) {
  final scores = <String, double>{};
  void add(String? language, double amount) {
    final key = language?.trim().toLowerCase() ?? '';
    if (key.isEmpty || !MusicLanguages.isSupported(key)) return;
    scores[key] = (scores[key] ?? 0) + amount;
  }

  final manual = [
    for (final l in signals.manual)
      if (MusicLanguages.isSupported(l)) l.toLowerCase(),
  ];
  for (var i = 0; i < manual.length; i++) {
    add(manual[i], 4.0 - 0.3 * i);
  }

  // Listening history counts in proportion to how much of it there is, so a
  // handful of plays cannot override the region and device signals.
  final total = signals.history.values.fold(0.0, (a, b) => a + (b > 0 ? b : 0));
  if (total > 0) {
    final confidence = (total / 12).clamp(0.0, 1.0);
    signals.history.forEach((language, weight) {
      if (weight > 0) add(language, 2.6 * confidence * (weight / total));
    });
  }

  for (var i = 0; i < signals.region.length; i++) {
    add(signals.region[i], 1.6 - 0.3 * i);
  }
  for (var i = 0; i < signals.deviceLanguages.length; i++) {
    add(signals.deviceLanguages[i], (1.2 - 0.25 * i).clamp(0.3, 1.2));
  }
  if (signals.inIndia) add('hindi', 1.5);
  if (scores.isEmpty) add('english', 1.0);

  final ranked = scores.entries.toList()
    ..sort((a, b) {
      final byScore = b.value.compareTo(a.value);
      return byScore != 0 ? byScore : a.key.compareTo(b.key);
    });
  final picked = [for (final e in ranked) e.key];

  final result = <String>[];
  void keep(String language) {
    if (result.length < max && !result.contains(language)) {
      result.add(language);
    }
  }

  // Never drop what the user chose or the regional language.
  for (final l in manual) {
    keep(l);
  }
  if (signals.region.isNotEmpty) {
    final regional = signals.region.first.toLowerCase();
    if (scores.containsKey(regional)) keep(regional);
  }
  for (final l in picked) {
    keep(l);
  }
  // Keep best-scoring first even though the guaranteed ones were added early.
  result.sort((a, b) {
    final byScore = (scores[b] ?? 0).compareTo(scores[a] ?? 0);
    return byScore != 0 ? byScore : a.compareTo(b);
  });
  return result;
}
