import 'rules.dart';

/// One game out of a PGN file: the format every chess site exports.
class PgnGame {
  PgnGame(this.tags, this.sans);
  final Map<String, String> tags;
  final List<String> sans;

  String get white => tags['White'] ?? '';
  String get black => tags['Black'] ?? '';
  String get result => tags['Result'] ?? '*';
  int? elo({required bool white}) => int.tryParse(tags[white ? 'WhiteElo' : 'BlackElo'] ?? '');

  /// Played by the usual rules from the usual start, to an end.
  bool get usual {
    final v = (tags['Variant'] ?? 'standard').toLowerCase();
    return (v == 'standard' || v == 'from position') && (tags['FEN'] ?? Pos.start().fen) == Pos.start().fen && const {'1-0', '0-1', '1/2-1/2'}.contains(result);
  }

  /// How fast it was, counted as Chess.com does: a game of 40 moves.
  String? get pace {
    if (tags['TimeClass'] case final t?) return t;
    final c = RegExp(r'^(\d+)(?:\+(\d+))?$').firstMatch(tags['TimeControl'] ?? '');
    if (c == null) return null;
    final s = int.parse(c[1]!) + 40 * int.parse(c[2] ?? '0');
    return s < 180 ? 'bullet' : s < 600 ? 'blitz' : 'rapid';
  }

  bool get onTime => RegExp('on time|time forfeit', caseSensitive: false).hasMatch(tags['Termination'] ?? '');

  DateTime? get at {
    final d = RegExp(r'^(\d{4})\.(\d\d)\.(\d\d)$').firstMatch(tags['UTCDate'] ?? tags['Date'] ?? '');
    if (d == null) return null;
    final t = RegExp(r'^(\d\d):(\d\d):(\d\d)$').firstMatch(tags['UTCTime'] ?? '');
    int n(RegExpMatch m, int i) => int.parse(m[i]!);
    return DateTime.utc(n(d, 1), n(d, 2), n(d, 3), t == null ? 12 : n(t, 1), t == null ? 0 : n(t, 2), t == null ? 0 : n(t, 3)).toLocal();
  }

  /// The moves as the engine names them; null when one can't be played.
  List<String>? get moves {
    var p = Pos.start();
    final out = <String>[];
    for (final s in sans) {
      final u = p.uciOfSan(s);
      if (u == null) return null;
      out.add(u);
      p = p.play(u);
    }
    return out;
  }
}

final _tag = RegExp(r'\[\s*(\w+)\s+"((?:[^"\\]|\\.)*)"\s*\]');
const _ends = {'1-0', '0-1', '1/2-1/2', '*'};

/// Every game in [text]. Comments, side lines, clocks and marks are left out.
Iterable<PgnGame> readPgn(String text) sync* {
  var tags = <String, String>{}, sans = <String>[], i = 0;
  final n = text.length;
  bool lineStart() => i == 0 || text[i - 1] == '\n' || text[i - 1] == '\r';
  while (i < n) {
    final c = text[i];
    if (c == '{') {
      final e = text.indexOf('}', i);
      i = e < 0 ? n : e + 1;
    } else if (c == ';' || (c == '%' && lineStart())) {
      final e = text.indexOf('\n', i);
      i = e < 0 ? n : e + 1;
    } else if (c == '(') {
      // A side line, with others and comments inside it.
      var deep = 0;
      for (; i < n; i++) {
        if (text[i] == '{') {
          final e = text.indexOf('}', i);
          i = e < 0 ? n - 1 : e;
        } else if (text[i] == '(') {
          deep++;
        } else if (text[i] == ')' && --deep == 0) {
          i++;
          break;
        }
      }
    } else if (c == '[') {
      final m = _tag.matchAsPrefix(text, i);
      if (m == null) {
        i++;
        continue;
      }
      if (sans.isNotEmpty) {
        yield PgnGame(tags, sans);
        tags = {};
        sans = [];
      }
      tags[m[1]!] = m[2]!.replaceAll(r'\"', '"').replaceAll(r'\\', r'\');
      i = m.end;
    } else if (c.trim().isEmpty || c == ')') {
      i++;
    } else {
      var e = i + 1;
      while (e < n && !' \t\r\n{(;)['.contains(text[e])) {
        e++;
      }
      final w = text.substring(i, e);
      i = e;
      if (_ends.contains(w)) {
        tags.putIfAbsent('Result', () => w);
        if (sans.isNotEmpty) yield PgnGame(tags, sans);
        tags = {};
        sans = [];
        continue;
      }
      final move = w.replaceFirst(RegExp(r'^\d+(\.+|$)'), '');
      if (move.isNotEmpty && !move.startsWith(r'$') && RegExp('[a-hNBRQKO0]').matchAsPrefix(move) != null) sans.add(move);
    }
  }
  if (sans.isNotEmpty) yield PgnGame(tags, sans);
}
