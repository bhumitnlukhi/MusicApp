import '../models.dart';

/// Pure LRC / enhanced-LRC parser. No I/O — fully unit-testable.
class LrcParser {
  LrcParser._();

  /// Standard line: `[mm:ss.xx]text` or `[mm:ss.xxx]text`
  static final _lineTs = RegExp(r'^\[(\d{1,2}):(\d{1,2}(?:\.\d{1,3})?)\](.*)$');

  /// Enhanced word: `<mm:ss.xx>word`
  static final _wordTs = RegExp(r'<(\d{1,2}):(\d{1,2}(?:\.\d{1,3})?)>([^<]*)');

  /// Metadata tags like `[ti:...]`, `[ar:...]`, `[offset:±ms]` — skipped for
  /// display lines; offset is returned separately via [parseOffsetMs].
  static final _meta = RegExp(r'^\[([a-zA-Z]+):(.*)\]$');

  static Duration? parseTimestamp(String minutes, String seconds) {
    final m = int.tryParse(minutes);
    final s = double.tryParse(seconds);
    if (m == null || s == null) return null;
    return Duration(milliseconds: ((m * 60 + s) * 1000).round());
  }

  /// Reads an `[offset:±N]` tag (milliseconds). Positive = lyrics early.
  static int parseOffsetMs(String lrc) {
    for (final raw in lrc.split('\n')) {
      final match = _meta.firstMatch(raw.trim());
      if (match == null) continue;
      if (match.group(1)!.toLowerCase() != 'offset') continue;
      return int.tryParse(match.group(2)!.trim()) ?? 0;
    }
    return 0;
  }

  static List<LyricLine> parse(
    String lrc, {
    List<String>? translationLines,
  }) {
    final fileOffset = Duration(milliseconds: parseOffsetMs(lrc));
    final lines = <LyricLine>[];
    var plainIndex = 0;

    for (final raw in lrc.split('\n')) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (_meta.hasMatch(trimmed) && !_lineTs.hasMatch(trimmed)) continue;

      final match = _lineTs.firstMatch(trimmed);
      if (match == null) continue;

      final time = parseTimestamp(match.group(1)!, match.group(2)!);
      if (time == null) continue;

      final rest = match.group(3) ?? '';
      final words = _parseWords(rest, time + fileOffset);
      final text = words.isNotEmpty
          ? words.map((w) => w.text).join(' ').trim()
          : rest.trim();

      String? translation;
      if (translationLines != null && plainIndex < translationLines.length) {
        final t = translationLines[plainIndex].trim();
        if (t.isNotEmpty) translation = t;
      }
      plainIndex++;

      lines.add(
        LyricLine(
          time + fileOffset,
          text.isEmpty ? '♪' : text,
          words: words,
          translation: translation,
        ),
      );
    }
    return lines;
  }

  static List<LyricWord> _parseWords(String rest, Duration lineTime) {
    if (!rest.contains('<')) return const [];
    final words = <LyricWord>[];
    for (final match in _wordTs.allMatches(rest)) {
      final time = parseTimestamp(match.group(1)!, match.group(2)!);
      final text = match.group(3)?.trim() ?? '';
      if (time == null || text.isEmpty) continue;
      words.add(LyricWord(time: time, text: text));
    }
    if (words.isEmpty) return const [];
    // If the first word has no usable relative time, anchor to line.
    if (words.first.time < lineTime && words.every((w) => w.time < lineTime)) {
      return [
        for (var i = 0; i < words.length; i++)
          LyricWord(
            time: lineTime + Duration(milliseconds: i * 80),
            text: words[i].text,
          ),
      ];
    }
    return words;
  }

  /// Unsynced plain text → one [LyricLine] per non-empty row.
  static List<LyricLine> parsePlain(String plain) => [
        for (final line in plain.split('\n'))
          if (line.trim().isNotEmpty) LyricLine(null, line.trim()),
      ];

  /// Pair synced primary lines with a plain translation of equal length.
  static List<LyricLine> attachTranslation(
    List<LyricLine> primary,
    String plainTranslation,
  ) {
    final alts = parsePlain(plainTranslation);
    if (alts.isEmpty) return primary;
    return [
      for (var i = 0; i < primary.length; i++)
        LyricLine(
          primary[i].time,
          primary[i].text,
          words: primary[i].words,
          translation: i < alts.length ? alts[i].text : primary[i].translation,
        ),
    ];
  }

  /// Best 1–2 lines around the first query match for search UI snippets.
  static ({String snippet, String matchLine}) snippetFor(
    String body,
    String query, {
    int contextLines = 1,
  }) {
    final q = query.trim().toLowerCase();
    final rows = body
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'^\[[^\]]+\]'), '').replaceAll(
              RegExp(r'<\d+:\d+(?:\.\d+)?>'),
              '',
            ).trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (rows.isEmpty) return (snippet: '', matchLine: '');

    var hit = 0;
    if (q.isNotEmpty) {
      final found = rows.indexWhere((l) => l.toLowerCase().contains(q));
      if (found >= 0) hit = found;
    }

    final start = (hit - contextLines).clamp(0, rows.length - 1);
    final end = (hit + contextLines).clamp(0, rows.length - 1);
    final slice = rows.sublist(start, end + 1);
    return (snippet: slice.join('\n'), matchLine: rows[hit]);
  }
}
